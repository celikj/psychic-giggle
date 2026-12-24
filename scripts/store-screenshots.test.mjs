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
function store({ state = 'WAITING_FOR_REVIEW', submissionState = 'WAITING_FOR_REVIEW', failPlacing = false } = {}) {
  const db = {
    state, writes: [], images: [{ id: 'old', ref: 'old' }, { id: 'head', ref: 'head' }],
    placements: [{ id: 'p1', type: 'APP_SCREENSHOT', group: 'LARGE', image: 'old' }, { id: 'p2', type: 'PRODUCT_PAGE_HEADER_ASSET', group: 'ANY', image: 'head' }],
    submissions: [{ id: 's1', state: submissionState, date: '2026-12-22T12:00:00Z', items: [['appStoreVersion', 'appStoreVersions', 'v'], ['inAppPurchaseVersion', 'inAppPurchaseVersions', 'iap'], ['appCustomProductPageVersion', 'appCustomProductPageVersions', 'page']] }],
    failPlacing,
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
    del: async (p) => { db.writes.push(`DELETE ${p}`); db.placements = db.placements.filter((x) => !p.endsWith(`/${x.id}`)); },
    post: async (p, d) => {
      db.writes.push(`POST ${p}`);
      const id = `n${++n}`, r = d.relationships;
      if (p.endsWith('Images')) db.images.push({ id, ref: d.attributes.referenceName });
      if (p.endsWith('Placements')) { if (db.failPlacing) throw new Error('placing failed'); db.placements.push({ id, type: 'APP_SCREENSHOT', group: d.attributes.placementGroup, image: r.image.data.id }); }
      if (p.endsWith('reviewSubmissions')) db.submissions.push({ id, state: 'READY_FOR_REVIEW', items: [] });
      if (p.endsWith('reviewSubmissionItems')) { const [k, v] = Object.entries(r).find(([key]) => key !== 'reviewSubmission'); db.submissions.find((s) => s.id === r.reviewSubmission.data.id).items.push([k, v.data.type, v.data.id]); }
      return { data: { id, attributes: { uploadOperations: [] } } };
    },
    patch: async (p, d) => {
      db.writes.push(`PATCH ${p}`);
      const s = db.submissions.find((x) => x.id === d.id);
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
    expect(sent.items).toEqual(old.items);
    // The uploads come before the version leaves the queue.
    expect(api.db.writes.findIndex((w) => w === 'PATCH /v1/reviewSubmissions/s1')).toBeGreaterThan(api.db.writes.lastIndexOf('POST /v1/appAssetLibraryImages'));
  });

  it('carries on after a run that stopped once the version had left the queue', async () => {
    const api = store({ failPlacing: true });
    await expect(go(api, 'upload-and-submit')).rejects.toThrow('placing failed');
    api.db.failPlacing = false;
    await go(api, 'upload-and-submit');
    expect(shown(api.db)).toEqual(['en-US 01 new', 'en-US 02 new']);
    expect(api.db.submissions.at(-1)).toMatchObject({ state: 'WAITING_FOR_REVIEW', items: api.db.submissions[0].items });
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
