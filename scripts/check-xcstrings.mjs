#!/usr/bin/env node
// check-xcstrings.mjs — localization gate for Wise Flyer.
//
// For every key in Shared/Localizable.xcstrings that should be translated:
//   • each of the 8 shipped store locales has a translation (state
//     "translated", non-empty) — including every plural/device variation;
//   • format specifiers match the source BY POSITION (type per argument
//     index, honouring %1$@-style positional specifiers). A multiset compare
//     misses swapped types, which crash String(format:) at runtime.
// Exit 0 = clean, 1 = problems (listed), 2 = catalog missing/unreadable.
//
// Usage: node scripts/check-xcstrings.mjs [path/to/Localizable.xcstrings]

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const LOCALES = ['de', 'es', 'fr', 'it', 'ja', 'ko', 'pt-BR', 'zh-Hans'];
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const positional = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const file = positional[0] || join(root, 'Shared', 'Localizable.xcstrings');

let catalog;
try {
  catalog = JSON.parse(readFileSync(file, 'utf8'));
} catch (err) {
  console.error(`check-xcstrings: cannot read ${file}: ${err.message}`);
  process.exit(2);
}

const SPEC = /%(?:(\d+)\$)?[-+ 0#']*(?:\d+|\*)?(?:\.(?:\d+|\*))?(hh|h|ll|l|q|z|t|j|L)?([@dDiuUxXoOfFeEgGaAcCsSp%])/g;

/** Map argument position → normalized type, e.g. {1: 'lld', 2: '@'}. */
export function specifiers(text) {
  const out = {};
  let next = 1;
  for (const m of text.matchAll(SPEC)) {
    if (m[3] === '%') continue;
    const pos = m[1] ? Number(m[1]) : next++;
    let type = (m[2] || '') + m[3];
    if (/^(l|ll|q|z|t|j)?[dDiuU]$/.test(type)) type = 'int' + (m[2] === 'll' || m[2] === 'q' ? '64' : (m[2] === 'l' ? 'l' : ''));
    out[pos] = type;
  }
  return out;
}

/** Every leaf string of a localization entry: [label, stringUnit]. */
function leaves(entry, label = '') {
  const found = [];
  if (!entry || typeof entry !== 'object') return found;
  if (entry.stringUnit) found.push([label || 'value', entry.stringUnit]);
  for (const [kind, cases] of Object.entries(entry.variations || {})) {
    for (const [name, sub] of Object.entries(cases)) found.push(...leaves(sub, `${kind}.${name}`));
  }
  if (entry.substitutions) {
    for (const [name, sub] of Object.entries(entry.substitutions)) found.push(...leaves(sub, `sub.${name}`));
  }
  return found;
}

const problems = [];
const strings = catalog.strings || {};
const source = catalog.sourceLanguage || 'en';
let checked = 0;

for (const [key, entry] of Object.entries(strings)) {
  if (entry.shouldTranslate === false) continue;
  if (entry.extractionState === 'stale') {
    problems.push(`${JSON.stringify(key)}: stale (no longer referenced in code) — remove it or re-extract`);
    continue;
  }
  checked++;
  const locs = entry.localizations || {};
  const sourceText = locs[source]?.stringUnit?.value ?? key;
  const expected = JSON.stringify(specifiers(sourceText));
  for (const lang of LOCALES) {
    const loc = locs[lang];
    if (!loc) { problems.push(`${JSON.stringify(key)}: missing ${lang}`); continue; }
    const all = leaves(loc);
    if (all.length === 0) problems.push(`${JSON.stringify(key)}: ${lang} has no string`);
    for (const [label, unit] of all) {
      if (unit.state !== 'translated') problems.push(`${JSON.stringify(key)}: ${lang} ${label} state=${unit.state}`);
      if (!unit.value || !unit.value.trim()) problems.push(`${JSON.stringify(key)}: ${lang} ${label} is empty`);
      else if (!entry.substitutions && JSON.stringify(specifiers(unit.value)) !== expected) {
        problems.push(`${JSON.stringify(key)}: ${lang} ${label} placeholders ${JSON.stringify(specifiers(unit.value))} ≠ source ${expected}`);
      }
    }
  }
}

if (process.argv.includes('--self-test')) {
  const eq = (a, b, msg) => { if (JSON.stringify(a) !== JSON.stringify(b)) { console.error(`self-test failed: ${msg}`); process.exit(1); } };
  eq(specifiers('%@ got %lld'), { 1: '@', 2: 'int64' }, 'sequential');
  eq(specifiers('%2$lld von %1$@'), { 1: '@', 2: 'int64' }, 'positional');
  eq(specifiers('100%% sure %d'), { 1: 'int' }, 'escaped percent');
  console.log('self-test ok');
}

console.log(`check-xcstrings: ${checked} keys × ${LOCALES.length} locales checked in ${file}`);
if (problems.length) {
  for (const p of problems) console.log(`  ✗ ${p}`);
  console.log(`FAIL: ${problems.length} problem(s)`);
  process.exit(1);
}
console.log('OK: every key translated with matching placeholders');
