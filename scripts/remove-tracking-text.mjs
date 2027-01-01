#!/usr/bin/env node
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const APP = fileURLToPath(new URL('../ios/App/App/', import.meta.url));
const KEY = 'NSUserTrackingUsageDescription';

function removeOnce(text, pattern, what) {
  if ([...text.matchAll(new RegExp(pattern, 'gm'))].length !== 1) throw new Error(`${what} is not there exactly once`);
  return text.replace(new RegExp(pattern, 'm'), '');
}

export function plistWithoutTrackingText(infoPlist) {
  return removeOnce(infoPlist, `^[ \\t]*<key>${KEY}</key>\\s*<string>[^<]*</string>[ \\t]*\\n`, `${KEY} in the Info.plist`);
}

export function stringsWithoutTrackingText(strings) {
  return removeOnce(strings, `^"${KEY}"[ \\t]*=[ \\t]*"(?:[^"\\\\]|\\\\.)*";[ \\t]*(?:\\n|$(?![\\s\\S]))`, `${KEY} in the strings file`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const edits = [
    ['Info.plist', plistWithoutTrackingText],
    ...readdirSync(APP)
      .filter((name) => name.endsWith('.lproj'))
      .filter((name) => readdirSync(APP + name).includes('InfoPlist.strings'))
      .map((name) => [`${name}/InfoPlist.strings`, stringsWithoutTrackingText]),
  ].map(([file, edit]) => [APP + file, edit(readFileSync(APP + file, 'utf8'))]);
  for (const [file, text] of edits) writeFileSync(file, text);
  console.log(`Removed the tracking permission text from ${edits.length} files: this build never asks to track.`);
}
