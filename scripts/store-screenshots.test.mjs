import { describe, it, expect } from 'vitest';
import { generateKeyPairSync } from 'node:crypto';
import { client, groupFor, jpegSize, run } from './store-screenshots.mjs';

const spec = (id, w, h) => ({ specId: id, dimensions: { minWidth: w, maxWidth: w, minHeight: h, maxHeight: h }, compatiblePlacementTypes: ['APP_SCREENSHOT'] });
const REF = {
  imageSpecs: [spec('big', 1320, 2868), spec('duo', 2007, 2853)],
  features: [{ featureId: 'APP_STORE_VERSIONS', placementPolicies: [{ placementType: 'APP_SCREENSHOT', groupLimits: [{ groupIds: ['LARGE', 'DUO'], maxCount: 10 }] }] }],
  placementTypes: [{ placementTypeId: 'APP_SCREENSHOT', specMappings: [{ placementGroupId: 'LARGE', specs: ['big'] }, { placementGroupId: 'DUO', specs: ['duo'] }, { placementGroupId: 'ELSEWHERE', specs: ['big'] }] }],
};
const SET = [{ locale: 'en-US', size: 'iphone-6.9', files: ['01', '02'].map((n) => ({ name: `${n}.jpg`, data: Buffer.from(n), width: 1320, height: 2868, reference: `en-US ${n} new` })) }];

// App Store Connect in memory: one app, one version, its page, the library and the review queue.
function store({ state = 'WAITING_FOR_REVIEW', submissionState = 'WAITING_FOR_REVIEW', fail = '' } = {}) {
  const db = {
    state, writes: [], images: [{ id: 'old', ref: 'old' }, { id: 'head', ref: 'head' }],
    placements: [{ id: 'p1', type: 'APP_SCREENSHOT', group: 'LARGE', image: 'old' }, { id: 'p2', type: 'PRODUCT_PAGE_HEADER_ASSET', group: 'ANY', image: 'head' }],
    submissions: [{ id: 's1', state: submissionState, date: '2026-12-22T12:00:00Z', items: [['appStoreVersion', 'appStoreVersions', 'v'], ['inAppPurchaseVersion', 'inAppPurchaseVersions', 'iap'], ['appCustomProductPageVersion', 'appCustomProductPageVersions', 'page']] }],
    fail,
  };
  const sub = (s) => ({ id: s.id, attributes: { state: s.state, submittedDate: s.date } });
  const lists = {
    '/v1/apps/app/appStoreVersions': () => [{ id: 'v', attributes: { appVersionState: db.state } }],
    '/v1/appAssetLibraryRefData': () => [{ attributes: REF }],
    '/v1/appStoreVersions/v/appStoreVersionLocalizations': () => [{ id: 'en', attributes: { locale: 'en-US' } }],
    '/v1/apps': () => [{ id: 'app', attributes: { bundleId: 'b' } }],
    '/v1/reviewSubmissions': () => db.submissions.map(sub),
    '/v1/appAssetLibraries/lib/images': () => db.images.map((i) => ({ id: i.id, attributes: { referenceName: i.ref, state: 'APPROVED' } })),
  };
  const get = async (path) => {
    const [p, query = ''] = path.split('?');
    if (lists[p]) return { data: lists[p](), included: [] };
    if (p === '/v1/apps/app/assetLibrary') return { data: { id: 'lib' } };
    if (p.startsWith('/v1/appAssetLibraryImages/')) return { data: { attributes: { state: 'PREPARE_FOR_SUBMISSION' } } };
    if (p.endsWith('/placements')) {
      const data = db.placements.filter((x) => !query.includes('filter[placementGroup]') || (x.type === 'APP_SCREENSHOT' && query.includes(`=${x.group}&`)));
      return { data: data.map((x) => ({ id: x.id, attributes: { placementType: x.type, placementGroup: x.group }, relationships: { image: { data: { id: x.image } } } })), included: db.images.map((i) => ({ id: i.id, attributes: { referenceName: i.ref } })) };
    }
    const s = db.submissions.find((x) => p.startsWith(`/v1/reviewSubmissions/${x.id}`));
    if (p.endsWith('/items')) return { data: s.items.map(([r, type, id], i) => ({ id: `${s.id}-${i}`, relationships: { [r]: { data: { type, id } } } })) };
    return { data: sub(s) };
  };
  let n = 0;
  const api = {
    db, get, wait: async () => {}, send: async () => {},
    all: async (p) => { const r = await get(p); return { data: r.data, included: r.included ?? [] }; },
    del: async (p) => { db.writes.push(`DELETE ${p}`); 
      if (p.includes('/reviewSubmissionItems/')) {
        const [, id, at] = p.match(/\/([^/]+)-(\d+)$/);
        if (db.submissions.find((s) => s.id === id).items.splice(Number(at), 1)[0][0] === 'appStoreVersion') db.state = 'DEVELOPER_REJECTED';
      } else {
        if (db.state !== 'DEVELOPER_REJECTED' && db.state !== 'PREPARE_FOR_SUBMISSION') throw new Error('locked');
        db.placements = db.placements.filter((x) => !p.endsWith(`/${x.id}`));
      }
    },
    post: async (p, d) => {
      const kind = Object.keys(d.relationships).find((k) => k !== 'reviewSubmission');
      if (db.fail && `${p} ${kind}`.includes(db.fail)) throw new Error('refused');
      if (kind === 'inAppPurchaseVersion' && db.state !== 'READY_FOR_REVIEW') throw new Error('a first purchase needs a version');
      db.writes.push(`POST ${p}`);
      const id = `n${++n}`, r = d.relationships;
      if (p.endsWith('Images')) db.images.push({ id, ref: d.attributes.referenceName });
      if (p.endsWith('Placements')) { db.placements.push({ id, type: 'APP_SCREENSHOT', group: d.attributes.placementGroup, image: r.image.data.id }); }
      if (p.endsWith('reviewSubmissions')) db.submissions.push({ id, state: 'READY_FOR_REVIEW', items: [] });
      if (p.endsWith('reviewSubmissionItems')) { const [k, v] = Object.entries(r).find(([key]) => key !== 'reviewSubmission'); db.submissions.find((s) => s.id === r.reviewSubmission.data.id).items.push([k, v.data.type, v.data.id]); if (k === 'appStoreVersion') db.state = 'READY_FOR_REVIEW'; }
      return { data: { id, attributes: { uploadOperations: [] } } };
    },
    patch: async (p, d) => {
      db.writes.push(`PATCH ${p}`);
      const s = db.submissions.find((x) => x.id === d.id);
      if (d.attributes.submitted && db.fail === 'submit') throw new Error('refused');
      if (d.attributes.canceled) { s.state = 'COMPLETE'; db.state = 'DEVELOPER_REJECTED'; }
      if (d.attributes.submitted) { s.state = 'WAITING_FOR_REVIEW'; db.state = 'WAITING_FOR_REVIEW'; }
    },
  };
  return api;
}
const go = (api, mode) => run({ api, mode, version: '1.2.0', set: SET, bundleId: 'b', log: () => {} });
const shown = (db) => db.placements.map((p) => db.images.find((i) => i.id === p.image).ref);

describe('store-screenshots', () => {
  it('reads the size of a JPEG', () => {
    const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 4, 1, 2, 0xff, 0xc0, 0, 11, 8, 0x0b, 0x34, 0x05, 0x28, 3, 0, 0]);
    expect(jpegSize(jpeg)).toEqual({ width: 1320, height: 2868 });
  });

  it('finds the one placement group of a size, and stops at an unknown size', () => {
    expect(groupFor(REF, 2007, 2853)).toBe('DUO');
    expect(() => groupFor(REF, 100, 200)).toThrow(/no screenshot group/);
  });

  it('writes nothing in a preview', async () => {
    const api = store();
    await go(api, 'preview');
    expect(api.db.writes).toEqual([]);
  });

  it('refuses to write through a read-only client', async () => {
    const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const api = client({ keyId: 'k', issuerId: 'i', privateKey: privateKey.export({ type: 'pkcs8', format: 'pem' }), fetch: async () => { throw new Error('called'); } });
    await expect(api.del('/v1/x')).rejects.toThrow(/read-only/);
  });

  it('takes the version back, replaces the images and submits the same items', async () => {
    const api = store();
    await go(api, 'upload-and-submit');
    expect(shown(api.db)).toEqual(['en-US 01 new', 'en-US 02 new']);
    const [old, sent] = api.db.submissions;
    expect(sent.state).toBe('WAITING_FOR_REVIEW');
    expect([...sent.items].sort()).toEqual([...old.items].sort());
    // The uploads come before the version leaves the queue.
    expect(api.db.writes.findIndex((w) => w === 'PATCH /v1/reviewSubmissions/s1')).toBeGreaterThan(api.db.writes.lastIndexOf('POST /v1/appAssetLibraryImages'));
  });

  it.each(['appAssetLibraryPlacements', 'inAppPurchaseVersion', 'appCustomProductPageVersion', 'reviewSubmissionItems appStoreVersion', 'submit'])('carries on after a run that stopped at %s', async (fail) => {
    const api = store({ fail });
    await expect(go(api, 'upload-and-submit')).rejects.toThrow('refused');
    api.db.fail = '';
    await go(api, 'upload-and-submit');
    expect(shown(api.db)).toEqual(['en-US 01 new', 'en-US 02 new']);
    const sent = api.db.submissions.at(-1);
    expect(sent.state).toBe('WAITING_FOR_REVIEW');
    expect([...sent.items].sort()).toEqual([...api.db.submissions[0].items].sort());
  });

  it('takes the version out of a draft when its images still have to change', async () => {
    const api = store({ fail: 'submit' });
    await expect(go(api, 'upload-and-submit')).rejects.toThrow('refused');
    api.db.fail = '';
    api.db.placements[0].image = 'old';
    await go(api, 'upload-and-submit');
    expect(shown(api.db)).toEqual(['en-US 01 new', 'en-US 02 new']);
    expect(api.db.submissions.at(-1).items).toHaveLength(3);
  });

  it('stops when it cannot tell what was submitted before', async () => {
    const api = store({ state: 'DEVELOPER_REJECTED', submissionState: 'COMPLETE' });
    api.db.submissions[0].items = [];
    await expect(go(api, 'upload-and-submit')).rejects.toThrow(/could be lost/);
    expect(api.db.writes).toEqual([]);
  });

  it('never falls back to the version alone when it was taken back', async () => {
    const api = store({ state: 'DEVELOPER_REJECTED', submissionState: 'COMPLETE' });
    api.db.submissions[0].items = [['appStoreVersion', 'appStoreVersions', 'older']];
    await expect(go(api, 'upload-and-submit')).rejects.toThrow(/could be lost/);
  });

  it('finds the submission it took back even without a date', async () => {
    const api = store({ state: 'DEVELOPER_REJECTED', submissionState: 'COMPLETE' });
    delete api.db.submissions[0].date;
    api.db.submissions.unshift({ id: 'z', state: 'COMPLETE', date: '2026-12-12T12:00:00Z', items: [['appStoreVersion', 'appStoreVersions', 'older']] });
    await go(api, 'upload-and-submit');
    expect(api.db.submissions.at(-1).items).toHaveLength(3);
  });

  it('notices a draft of something else before it takes the version back', async () => {
    const api = store();
    api.db.submissions.push({ id: 'd', state: 'READY_FOR_REVIEW', items: [['appEvent', 'appEvents', 'e']] });
    await expect(go(api, 'upload-and-submit')).rejects.toThrow(/something else/);
    expect(api.db.writes).toEqual([]);
  });

  it('leaves the queue alone when nothing would change', async () => {
    const api = store();
    await go(api, 'upload-and-submit');
    api.db.writes = [];
    await go(api, 'upload-and-submit');
    expect(api.db.writes).toEqual([]);
  });

  it('retries a read after a lost connection', async () => {
    const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    let calls = 0;
    const fetch = async () => { if (++calls === 1) throw new TypeError('fetch failed'); return { ok: true, status: 200, json: async () => ({ data: 1 }) }; };
    const api = client({ keyId: 'k', issuerId: 'i', privateKey: privateKey.export({ type: 'pkcs8', format: 'pem' }), fetch, wait: async () => {} });
    expect(await api.get('/v1/x')).toEqual({ data: 1 });
  });

  it('never takes back a version that Apple is reviewing', async () => {
    const api = store({ state: 'IN_REVIEW', submissionState: 'IN_REVIEW' });
    await expect(go(api, 'upload-and-submit')).rejects.toThrow(/only a version that waits/);
    expect(api.db.writes).toEqual([]);
  });

  it('does not submit with upload, and needs an editable version', async () => {
    await expect(go(store(), 'upload')).rejects.toThrow(/cannot change/);
    const api = store({ state: 'PREPARE_FOR_SUBMISSION', submissionState: 'COMPLETE' });
    await go(api, 'upload');
    expect(api.db.submissions).toHaveLength(1);
    expect(shown(api.db)).toEqual(['en-US 01 new', 'en-US 02 new']);
  });
});
