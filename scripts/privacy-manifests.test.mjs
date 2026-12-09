// The privacy manifests (the final audit's F15): one per target, copied into
// its own bundle by the project file. Every target uses UserDefaults, a
// required-reason API, so App Store Connect asks each bundle for its reasons
// (ITMS-91053) with the first TestFlight upload. These tests hold what each
// manifest declares and that the project file ships each one with its target.
import { describe, it, expect } from 'vitest';
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const read = (path) => readFileSync(ROOT + path, 'utf8');

/** Parses the subset of an XML property list the manifests use: dict, array, string, true and false. */
function parsePlist(text) {
  const tags = [...text.matchAll(/<(\/?)([a-z]+)\s*(\/?)>/g)].map((m) => ({ closing: m[1] === '/', selfClosing: m[3] === '/', name: m[2], end: m.index + m[0].length }));
  let index = 0;
  const at = (name) => tags[index].name === name && tags[index].closing;
  function value() {
    const tag = tags[index++];
    if (tag.closing) throw new Error(`unexpected </${tag.name}>`);
    if (tag.name === 'true') return true;
    if (tag.name === 'false') return false;
    if (tag.selfClosing) return tag.name === 'array' ? [] : {};
    if (tag.name === 'string') {
      const close = text.indexOf('</string>', tag.end);
      index += 1;
      return text.slice(tag.end, close);
    }
    if (tag.name === 'array') {
      const items = [];
      while (!at('array')) items.push(value());
      index += 1;
      return items;
    }
    if (tag.name === 'dict') {
      const out = {};
      while (!at('dict')) {
        const keyTag = tags[index++];
        if (keyTag.name !== 'key') throw new Error('a dict holds key and value in turn');
        const close = text.indexOf('</key>', keyTag.end);
        index += 1;
        out[text.slice(keyTag.end, close)] = value();
      }
      index += 1;
      return out;
    }
    throw new Error(`unknown element <${tag.name}>`);
  }
  return value();
}

const TARGETS = {
  App: {
    // The app's own standard defaults (its persisted `tl_*` keys, telemetry's identity) and the App Group's suite.
    reasons: ['CA92.1', '1C8F.1'],
    // What "App Privacy" in docs/telemetry.md says the owner declares in App Store Connect.
    collected: [
      { type: 'NSPrivacyCollectedDataTypeUserID', purposes: ['NSPrivacyCollectedDataTypePurposeAnalytics', 'NSPrivacyCollectedDataTypePurposeAppFunctionality'] },
      { type: 'NSPrivacyCollectedDataTypeProductInteraction', purposes: ['NSPrivacyCollectedDataTypePurposeAnalytics'] },
      { type: 'NSPrivacyCollectedDataTypePurchaseHistory', purposes: ['NSPrivacyCollectedDataTypePurposeAppFunctionality', 'NSPrivacyCollectedDataTypePurposeAnalytics'] },
    ],
  },
  // The extensions read and write the App Group's suite alone, and collect nothing.
  ShieldConfig: { reasons: ['1C8F.1'], collected: [] },
  TaskMonitor: { reasons: ['1C8F.1'], collected: [] },
  TaskLockWidget: { reasons: ['1C8F.1'], collected: [] },
};

const manifests = Object.fromEntries(
  Object.keys(TARGETS).map((target) => [target, parsePlist(read(`ios/App/${target}/PrivacyInfo.xcprivacy`))])
);

const sorted = (list) => [...list].sort();

describe('privacy manifests', () => {
  it('exist for the four shipping targets', () => {
    for (const target of Object.keys(TARGETS)) {
      expect(existsSync(ROOT + `ios/App/${target}/PrivacyInfo.xcprivacy`), target).toBe(true);
    }
  });

  it('use the four documented keys and nothing else', () => {
    for (const [target, manifest] of Object.entries(manifests)) {
      expect(Object.keys(manifest).sort(), target).toEqual([
        'NSPrivacyAccessedAPITypes',
        'NSPrivacyCollectedDataTypes',
        'NSPrivacyTracking',
        'NSPrivacyTrackingDomains',
      ]);
    }
  });

  it('track nothing', () => {
    for (const [target, manifest] of Object.entries(manifests)) {
      expect(manifest.NSPrivacyTracking, target).toBe(false);
      expect(manifest.NSPrivacyTrackingDomains, target).toEqual([]);
    }
  });

  it('declare UserDefaults, the only required-reason API the app code uses, with each target\'s reasons', () => {
    for (const [target, manifest] of Object.entries(manifests)) {
      expect(manifest.NSPrivacyAccessedAPITypes.length, target).toBe(1);
      expect(manifest.NSPrivacyAccessedAPITypes[0].NSPrivacyAccessedAPIType, target).toBe('NSPrivacyAccessedAPICategoryUserDefaults');
      expect(sorted(manifest.NSPrivacyAccessedAPITypes[0].NSPrivacyAccessedAPITypeReasons), target).toEqual(sorted(TARGETS[target].reasons));
    }
  });

  it('declare what is collected, linked to the user and never for tracking', () => {
    for (const [target, manifest] of Object.entries(manifests)) {
      const declared = manifest.NSPrivacyCollectedDataTypes.map((d) => ({ type: d.NSPrivacyCollectedDataType, purposes: sorted(d.NSPrivacyCollectedDataTypePurposes) }));
      expect(declared.sort((a, b) => a.type.localeCompare(b.type)), target).toEqual(
        TARGETS[target].collected.map((d) => ({ type: d.type, purposes: sorted(d.purposes) })).sort((a, b) => a.type.localeCompare(b.type))
      );
      for (const data of manifest.NSPrivacyCollectedDataTypes) {
        expect(data.NSPrivacyCollectedDataTypeLinked, `${target}: ${data.NSPrivacyCollectedDataType}`).toBe(true);
        expect(data.NSPrivacyCollectedDataTypeTracking, `${target}: ${data.NSPrivacyCollectedDataType}`).toBe(false);
      }
    }
  });
});

describe('the project file ships each manifest with its own target', () => {
  const project = read('ios/App/App.xcodeproj/project.pbxproj');

  /** An object's text: from the line that defines it (its id, a comment, then an equals sign and an opening brace) to the line that closes it. */
  function block(id) {
    const open = new RegExp(`\\n\\t\\t${id} /\\* [^*\\n]+ \\*/ = \\{`).exec(project);
    if (!open) throw new Error(`no object ${id}`);
    const start = open.index;
    return project.slice(start, project.indexOf('\n\t\t};', start));
  }

  /** The id of the object whose comment reads `name` inside `text` (a line shaped like "ID, a comment, a name"). */
  function idOf(text, name) {
    const match = text.match(new RegExp(`(\\w+) /\\* ${name} \\*/`));
    if (!match) throw new Error(`no "${name}" in: ${text.slice(0, 120)}`);
    return match[1];
  }

  const targetIds = Object.fromEntries(
    [...project.matchAll(/\t\t(\w+) \/\* (\w+) \*\/ = \{\n\t\t\tisa = PBXNativeTarget;/g)].map((m) => [m[2], m[1]])
  );

  for (const target of Object.keys(TARGETS)) {
    it(`${target}: PrivacyInfo.xcprivacy is in its group and in its Copy Bundle Resources`, () => {
      const native = block(targetIds[target]);
      const phasesStart = native.indexOf('buildPhases = (');
      const phasesEnd = native.indexOf(');', phasesStart);
      const resourcesId = idOf(native.slice(phasesStart, phasesEnd), 'Resources');
      const resources = block(resourcesId);
      expect(resources).toContain('isa = PBXResourcesBuildPhase;');
      const filesStart = resources.indexOf('files = (');
      const filesEnd = resources.indexOf(');', filesStart);
      const fileLines = resources.slice(filesStart, filesEnd).split('\n').filter((line) => line.includes('/*'));
      const manifestsHere = fileLines.filter((line) => line.includes('PrivacyInfo.xcprivacy in Resources'));
      expect(manifestsHere.length).toBe(1);
      const buildFile = block(idOf(manifestsHere[0], 'PrivacyInfo.xcprivacy in Resources'));
      const fileRefId = buildFile.match(/fileRef = (\w+) /)[1];
      const fileRef = block(fileRefId);
      expect(fileRef).toContain('path = PrivacyInfo.xcprivacy;');
      // The reference sits in the target's own group, whose path is the target's folder.
      const group = [...project.matchAll(/\t\t(\w+) \/\* (\w+) \*\/ = \{\n\t\t\tisa = PBXGroup;\n[\s\S]*?\n\t\t\};/g)].find((m) => m[0].includes(`path = ${target};`));
      expect(group, `no group for ${target}`).toBeDefined();
      expect(group[0]).toContain(fileRefId);
    });
  }

  it('names no other target\'s resources in TaskMonitor\'s new phase', () => {
    const monitor = block(targetIds.TaskMonitor);
    const start = monitor.indexOf('buildPhases = (');
    expect(monitor.slice(start, monitor.indexOf(');', start)).match(/\w+ \/\* Resources \*\//g).length).toBe(1);
  });
});
