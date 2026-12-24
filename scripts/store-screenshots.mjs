// Puts the store screenshots on an App Store version through the App Store Connect API (the app asset library, API
// 4.5 and later), and can send the version back to App Review. Run by .github/workflows/app-store-screenshots.yml.
//
//   node scripts/store-screenshots.mjs <preview|upload|upload-and-submit> <version> <images folder>
//
//   preview            reads only: what is there now, what would change.
//   upload             replaces the screenshots; the version must be editable (not waiting for review).
//   upload-and-submit  takes the waiting submission back if there is one, replaces the screenshots, then submits the
//                      same items again (the version, in-app purchases, custom product pages).
//
// Images: <folder>/<locale>/<size>/<01..>.jpg. Everything that can fail early (the image sizes, the uploads) happens
// before the version leaves the review queue. A run that stops halfway can simply be started again.
import { createHash, createPrivateKey, sign } from 'node:crypto';
import { appendFileSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const HOST = 'https://api.appstoreconnect.apple.com';
const EDITABLE = ['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'];
const DROPPED = ['PRODUCT_PAGE_HEADER_ASSET', 'APP_STORE_SEARCH_RESULTS_ASSET'];
const pause = (ms) => new Promise((r) => setTimeout(r, ms));

/** The width and height in a JPEG's frame header. */
export function jpegSize(buffer) {
  if (buffer.readUInt16BE(0) !== 0xffd8) throw new Error('not a JPEG');
  for (let at = 2; at < buffer.length;) {
    const marker = buffer.readUInt16BE(at);
    if (marker >= 0xffc0 && marker <= 0xffcf && ![0xffc4, 0xffc8, 0xffcc].includes(marker)) {
      return { height: buffer.readUInt16BE(at + 5), width: buffer.readUInt16BE(at + 7) };
    }
    at += 2 + buffer.readUInt16BE(at + 2);
  }
  throw new Error('no size in the JPEG');
}

/** The images on disk: [{ locale, size, files: [{ name, path, data, width, height, reference }] }]. */
export function readSet(root) {
  const folders = (dir) => readdirSync(dir).filter((n) => statSync(join(dir, n)).isDirectory()).sort();
  const set = folders(root).flatMap((locale) => folders(join(root, locale)).map((size) => ({
    locale, size,
    files: readdirSync(join(root, locale, size)).filter((n) => n.endsWith('.jpg')).sort().map((name) => {
      const data = readFileSync(join(root, locale, size, name));
      const hash = createHash('sha256').update(data).digest('hex').slice(0, 12);
      return { name, data, ...jpegSize(data), reference: `${locale} ${size} ${name.replace('.jpg', '')} ${hash}` };
    }),
  })));
  if (!set.length) throw new Error(`No images in ${root}`);
  for (const { locale, size, files } of set) {
    if (!files.length || files.length > 10) throw new Error(`${locale}/${size} has ${files.length} images; the store takes 1 to 10`);
    if (files.some((f) => f.width !== files[0].width || f.height !== files[0].height)) throw new Error(`${locale}/${size}: the images differ in size`);
  }
  return set;
}

/** The one placement group of an App Store version that takes a screenshot of this size, from Apple's reference data. */
export function groupFor(ref, width, height) {
  const fits = (s) => width >= s.dimensions.minWidth && width <= s.dimensions.maxWidth && height >= s.dimensions.minHeight && height <= s.dimensions.maxHeight;
  const specs = ref.imageSpecs.filter((s) => fits(s) && s.compatiblePlacementTypes.includes('APP_SCREENSHOT')).map((s) => s.specId);
  const allowed = ref.features.find((f) => f.featureId === 'APP_STORE_VERSIONS').placementPolicies
    .filter((p) => p.placementType === 'APP_SCREENSHOT').flatMap((p) => p.groupLimits.flatMap((g) => g.groupIds));
  const groups = ref.placementTypes.find((t) => t.placementTypeId === 'APP_SCREENSHOT').specMappings
    .filter((m) => allowed.includes(m.placementGroupId) && m.specs.some((s) => specs.includes(s))).map((m) => m.placementGroupId);
  if (groups.length !== 1) throw new Error(`${width} x ${height} fits ${groups.length ? groups.join(' and ') : 'no screenshot group'}; expected exactly one`);
  return groups[0];
}

/** A small client: signs its own token, retries what is worth retrying, follows pages. Read-only unless told otherwise. */
export function client({ keyId, issuerId, privateKey, write = false, fetch = globalThis.fetch, wait = pause }) {
  const key = createPrivateKey(privateKey);
  let token, expires = 0;
  const bearer = () => {
    const now = Math.floor(Date.now() / 1000);
    if (now > expires - 60) {
      expires = now + 600;
      const part = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
      const body = `${part({ alg: 'ES256', kid: keyId, typ: 'JWT' })}.${part({ iss: issuerId, iat: now, exp: expires, aud: 'appstoreconnect-v1' })}`;
      token = `${body}.${sign('sha256', Buffer.from(body), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url')}`;
    }
    return token;
  };
  const call = async (method, path, body) => {
    if (method !== 'GET' && !write) throw new Error(`${method} ${path} in a read-only run`);
    for (let attempt = 1; ; attempt++) {
      const res = await fetch(path.startsWith('http') ? path : HOST + path, {
        method, headers: { Authorization: `Bearer ${bearer()}`, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body),
      });
      if (res.ok) return res.status === 204 ? null : res.json();
      const text = await res.text();
      // A create that failed on the server may still have happened, so only reads and deletes are sent again after a 5xx.
      if (attempt < 5 && (res.status === 429 || (res.status >= 500 && method !== 'POST'))) { await wait(attempt * 5000); continue; }
      if (method === 'DELETE' && res.status === 404) return null;
      throw new Error(`${method} ${path.replace(HOST, '')}: ${res.status} ${text.slice(0, 1500)}`);
    }
  };
  const all = async (path) => {
    const data = [], included = [];
    for (let next = path; next;) { const page = await call('GET', next); data.push(...page.data); included.push(...(page.included ?? [])); next = page.links?.next; }
    return { data, included };
  };
  const send = async (operations, data) => {
    for (const o of operations) {
      const headers = Object.fromEntries(o.requestHeaders.map((h) => [h.name, h.value]));
      for (let attempt = 1; ; attempt++) {
        const res = await fetch(o.url, { method: o.method, headers, body: data.subarray(o.offset, o.offset + o.length) });
        if (res.ok) break;
        if (attempt === 4) throw new Error(`Upload failed: ${res.status}`);
        await wait(attempt * 3000);
      }
    }
  };
  return { get: (p) => call('GET', p), post: (p, data) => call('POST', p, { data }), patch: (p, data) => call('PATCH', p, { data }), del: (p) => call('DELETE', p), all, send, wait };
}

/** What a review submission holds, as [{ relation, type, id }]. */
async function itemsOf(api, submissionId) {
  const relations = ['appStoreVersion', 'appCustomProductPageVersion', 'appStoreVersionExperimentV2', 'appEvent', 'appAssetLibraryImage', 'appAssetLibraryVideo', 'inAppPurchaseVersion', 'subscriptionVersion', 'subscriptionGroupVersion'];
  const { data } = await api.all(`/v1/reviewSubmissions/${submissionId}/items?limit=200&include=${relations.join(',')}`);
  return data.map((item) => {
    const found = Object.entries(item.relationships ?? {}).find(([, r]) => r.data && !Array.isArray(r.data));
    if (!found) throw new Error(`A submitted item of a kind this script does not know (${item.id}); submit by hand in App Store Connect`);
    return { relation: found[0], ...found[1].data };
  });
}

export async function run({ api, mode, version: name, set, bundleId, log = console.log }) {
  const app = (await api.get(`/v1/apps?filter[bundleId]=${bundleId}`)).data.find((a) => a.attributes.bundleId === bundleId);
  if (!app) throw new Error(`No app ${bundleId}`);
  const readVersion = async () => (await api.get(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&filter[versionString]=${name}`)).data[0];
  const version = await readVersion();
  if (!version) throw new Error(`No iOS version ${name} in App Store Connect`);
  let state = version.attributes.appVersionState;
  log(`Version ${name}: ${state}`);

  // Where each picture goes.
  const ref = (await api.get('/v1/appAssetLibraryRefData')).data[0].attributes;
  const locales = (await api.all(`/v1/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=200`)).data;
  const targets = set.map((s) => {
    const localization = locales.find((l) => l.attributes.locale === s.locale);
    if (!localization) throw new Error(`Version ${name} has no ${s.locale} page`);
    return { ...s, localization, group: groupFor(ref, s.files[0].width, s.files[0].height) };
  });
  const now = new Map();
  for (const l of locales) {
    const { data, included } = await api.all(`/v1/appStoreVersionLocalizations/${l.id}/placements?limit=200&sort=placementGroupPosition&include=image`);
    const names = new Map(included.map((i) => [i.id, i.attributes?.referenceName ?? i.attributes?.fileName]));
    now.set(l.id, data.map((p) => ({ id: p.id, type: p.attributes.placementType, group: p.attributes.placementGroup, image: names.get(p.relationships?.image?.data?.id) })));
  }
  const shots = (localization, group) => now.get(localization.id).filter((p) => p.type === 'APP_SCREENSHOT' && (!group || p.group === group));
  const same = (t) => { const have = shots(t.localization, t.group); return have.length === t.files.length && have.every((p, i) => p.image === t.files[i].reference); };
  for (const t of targets) log(`${t.locale} ${t.size} (${t.group}): ${same(t) ? 'already in place' : `${shots(t.localization, t.group).length} now, ${t.files.length} new`}`);
  const extras = locales.flatMap((l) => now.get(l.id).filter((p) => DROPPED.includes(p.type)).map((p) => ({ ...p, locale: l.attributes.locale })));
  for (const e of extras) log(`${e.locale}: ${e.type} will be removed`);
  for (const l of locales) {
    const kept = [...new Set(shots(l).map((p) => p.group))].filter((g) => !targets.some((t) => t.localization === l && t.group === g));
    if (kept.length) log(`Left alone: ${l.attributes.locale} has other screenshots in ${kept.join(', ')}`);
  }

  // The review queue.
  const submissions = (await api.all(`/v1/reviewSubmissions?filter[app]=${app.id}&filter[platform]=IOS&limit=200`)).data;
  const active = submissions.find((s) => ['WAITING_FOR_REVIEW', 'IN_REVIEW', 'UNRESOLVED_ISSUES', 'CANCELING', 'COMPLETING'].includes(s.attributes.state));
  let items = active ? await itemsOf(api, active.id) : [];
  if (active) log(`Submission ${active.attributes.state}: ${items.map((i) => i.type).join(', ')}`);
  const holds = (list) => list.some((i) => i.relation === 'appStoreVersion' && i.id === version.id);
  if (!active) {
    // A run that stopped after taking the submission back: the last one with this version says what to send again.
    const past = submissions.filter((s) => s.attributes.state === 'COMPLETE' && s.attributes.submittedDate)
      .sort((a, b) => Date.parse(b.attributes.submittedDate) - Date.parse(a.attributes.submittedDate));
    if (past[0]) { const last = await itemsOf(api, past[0].id).catch(() => []); if (holds(last)) items = last; }
    if (!items.length) items = [{ relation: 'appStoreVersion', type: 'appStoreVersions', id: version.id }];
    if (mode !== 'upload') log(`To submit: ${items.map((i) => i.type).join(', ')}`);
  }

  const mustLeave = !EDITABLE.includes(state);
  if (mustLeave && mode === 'upload') throw new Error(`Version ${name} is ${state}; its screenshots cannot change. Use upload-and-submit to take it back from review first.`);
  if (mustLeave && (state !== 'WAITING_FOR_REVIEW' || active?.attributes.state !== 'WAITING_FOR_REVIEW' || !holds(items))) {
    const why = `Version ${name} is ${state} and its submission ${active?.attributes.state ?? 'missing'}; only a version that waits for review is taken back.`;
    if (mode !== 'preview') throw new Error(why);
    log(why);
  }
  if (!mustLeave && active && mode === 'upload-and-submit') throw new Error('Another submission is open; finish it in App Store Connect first.');
  if (mode === 'preview') { log('Preview only: nothing was changed.'); return { changed: false }; }

  // Upload into the library first: it does not need the version to be editable.
  const library = (await api.get(`/v1/apps/${app.id}/assetLibrary`)).data;
  const usable = ['PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW', 'WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'APPROVED', 'COMPLETE'];
  const known = new Map((await api.all(`/v1/appAssetLibraries/${library.id}/images?limit=200`)).data
    .filter((i) => usable.includes(i.attributes.state)).map((i) => [i.attributes.referenceName, i.id]));
  for (const t of targets.filter((x) => !same(x))) {
    const waiting = [];
    for (const f of t.files) {
      if (known.has(f.reference)) continue;
      const image = (await api.post('/v1/appAssetLibraryImages', {
        type: 'appAssetLibraryImages',
        attributes: { fileName: `${t.locale}-${t.size}-${f.name}`, fileSize: f.data.length, category: 'APP_SCREENSHOTS_AND_PREVIEWS', referenceName: f.reference },
        relationships: { assetLibrary: { data: { type: 'appAssetLibraries', id: library.id } } },
      })).data;
      await api.send(image.attributes.uploadOperations, f.data);
      await api.patch(`/v1/appAssetLibraryImages/${image.id}`, { type: 'appAssetLibraryImages', id: image.id, attributes: { uploaded: true } });
      waiting.push([f, image.id]);
    }
    for (const [f, id] of waiting) {
      for (let tries = 0; ; tries++) {
        const a = (await api.get(`/v1/appAssetLibraryImages/${id}`)).data.attributes;
        if (usable.includes(a.state)) break;
        if (a.state === 'FAILED' || tries > 60) throw new Error(`${t.locale} ${t.size} ${f.name}: ${a.state} ${JSON.stringify(a.stateDetails ?? '')}`);
        await api.wait(5000);
      }
      known.set(f.reference, id);
    }
    log(`Uploaded ${t.locale} ${t.size}: ${waiting.length} new`);
  }

  if (mustLeave) {
    await api.patch(`/v1/reviewSubmissions/${active.id}`, { type: 'reviewSubmissions', id: active.id, attributes: { canceled: true } });
    log('Took the submission back from review');
    for (let tries = 0; !EDITABLE.includes(state); tries++) {
      if (tries > 60) throw new Error(`Version ${name} is still ${state} after taking it back; run this again in a while`);
      await api.wait(5000);
      state = (await readVersion()).attributes.appVersionState;
    }
  }

  for (const t of targets.filter((x) => !same(x))) {
    for (const p of shots(t.localization, t.group)) await api.del(`/v1/appAssetLibraryPlacements/${p.id}`);
    const localization = { data: { type: 'appStoreVersionLocalizations', id: t.localization.id } };
    const placed = [];
    for (const f of t.files) placed.push((await api.post('/v1/appAssetLibraryPlacements', {
      type: 'appAssetLibraryPlacements', attributes: { placementType: 'APP_SCREENSHOT', placementGroup: t.group },
      relationships: { image: { data: { type: 'appAssetLibraryImages', id: known.get(f.reference) } }, appStoreVersionLocalization: localization },
    })).data.id);
    await api.post('/v1/appAssetLibraryPlacementOrderingRequests', {
      type: 'appAssetLibraryPlacementOrderingRequests', attributes: { placementGroup: t.group },
      relationships: { orderedPlacements: { data: placed.map((id) => ({ type: 'appAssetLibraryPlacements', id })) }, appStoreVersionLocalization: localization },
    });
    const query = `filter[placementType]=APP_SCREENSHOT&filter[placementGroup]=${t.group}&sort=placementGroupPosition&limit=200`;
    const after = (await api.all(`/v1/appStoreVersionLocalizations/${t.localization.id}/placements?${query}`)).data.map((p) => p.id);
    if (after.join() !== placed.join()) throw new Error(`${t.locale} ${t.size}: the store does not show the new images in order`);
    log(`Placed ${t.locale} ${t.size}: ${placed.length}`);
  }
  for (const e of extras) { await api.del(`/v1/appAssetLibraryPlacements/${e.id}`); log(`Removed ${e.locale} ${e.type}`); }

  if (mode === 'upload') { log('Uploaded. Not submitted for review.'); return { changed: true }; }

  // Submit what was submitted before. An unsent draft, from a run that stopped here, is filled up and used.
  let draft = submissions.find((s) => s.attributes.state === 'READY_FOR_REVIEW');
  const inDraft = draft ? await itemsOf(api, draft.id) : [];
  const stranger = inDraft.find((i) => !items.some((x) => x.id === i.id));
  if (stranger) throw new Error(`A draft submission holds something else (${stranger.type}); finish it in App Store Connect. The images are in place.`);
  draft ??= (await api.post('/v1/reviewSubmissions', { type: 'reviewSubmissions', attributes: { platform: 'IOS' }, relationships: { app: { data: { type: 'apps', id: app.id } } } })).data;
  for (const i of items.filter((x) => !inDraft.some((d) => d.id === x.id))) {
    await api.post('/v1/reviewSubmissionItems', {
      type: 'reviewSubmissionItems',
      relationships: { reviewSubmission: { data: { type: 'reviewSubmissions', id: draft.id } }, [i.relation]: { data: { type: i.type, id: i.id } } },
    });
  }
  const ready = await itemsOf(api, draft.id);
  if (ready.length !== items.length) throw new Error(`The new submission holds ${ready.length} of ${items.length} items; not sent. Finish it in App Store Connect.`);
  await api.patch(`/v1/reviewSubmissions/${draft.id}`, { type: 'reviewSubmissions', id: draft.id, attributes: { submitted: true } });
  const sent = (await api.get(`/v1/reviewSubmissions/${draft.id}`)).data.attributes.state;
  log(`Submitted ${items.length} item(s) for review: ${sent}`);
  return { changed: true, submitted: true };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [mode, version, folder] = process.argv.slice(2);
  const log = (line) => {
    console.log(line);
    if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `- ${line}\n`);
  };
  try {
    if (!['preview', 'upload', 'upload-and-submit'].includes(mode) || !/^\d+(\.\d+){1,2}$/.test(version ?? '') || !folder) throw new Error('Usage: store-screenshots.mjs <preview|upload|upload-and-submit> <version> <images folder>');
    const { KEY_ID: keyId, ISSUER_ID: issuerId, PRIVATE_KEY: privateKey, APP_IDENTIFIER: bundleId } = process.env;
    if (!keyId || !issuerId || !privateKey || !bundleId) throw new Error('KEY_ID, ISSUER_ID, PRIVATE_KEY and APP_IDENTIFIER must be set');
    await run({ api: client({ keyId, issuerId, privateKey, write: mode !== 'preview' }), mode, version, set: readSet(folder), bundleId, log });
  } catch (e) {
    log(`Stopped: ${e.message}`);
    process.exit(1);
  }
}
