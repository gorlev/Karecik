#!/usr/bin/env node
// Fails when a language of the website misses a line, keeps an unused one, or lost a link in it.
// Pass language codes to check only those: tools/check-site.mjs de fr
import fs from 'node:fs';
import vm from 'node:vm';

const site = new URL('../site/', import.meta.url), read = name => fs.readFileSync(new URL(name, site), 'utf8');
const html = read('index.html'), page = vm.createContext({ KARECIK: {} });
vm.runInContext(read('strings.js'), page);

const english = { words: { title: '', description: '' }, labels: {}, live: page.KARECIK.en.live };
for (const [, , key, text] of html.matchAll(/<(\w+)[^>]*?\sdata-i="(\w+)"[^>]*>(.*?)<\/\1>/gs)) english.words[key] = text;
for (const [, key] of html.matchAll(/\sdata-(?:a|alt)="(\w+)"/g)) english.labels[key] = '';

const offered = [...html.match(/<select[\s\S]*?<\/select>/)?.[0].matchAll(/<option value="([\w-]+)"/g) ?? []].map(m => m[1]);
const files = fs.readdirSync(new URL('lang/', site)).map(f => f.replace('.js', ''));
const problems = [];
if (process.argv.length < 3 && offered.filter(l => l !== 'en').sort().join() !== files.sort().join()) problems.push(`the menu offers ${offered}, lang/ holds ${files}`);

const tags = text => (text.match(/<[^>]+>/g) ?? []).sort().join(' ');
for (const lang of process.argv.length > 2 ? process.argv.slice(2) : files) {
  vm.runInContext(read(`lang/${lang}.js`), page);
  const own = page.KARECIK[lang];
  for (const part of ['words', 'labels', 'live']) {
    const want = Object.keys(english[part]), have = Object.keys(own[part]);
    for (const k of want) if (!have.includes(k)) problems.push(`${lang} ${part}: missing: ${k}`);
    for (const k of have) if (!want.includes(k)) problems.push(`${lang} ${part}: unused: ${k}`);
  }
  for (const [k, text] of Object.entries(own.words)) if (tags(text) !== tags(english.words[k] ?? '')) problems.push(`${lang} words: tags differ: ${k}`);
  for (const k of ['found', 'count', 'net']) for (const n of [1, 2, 5]) if (!String(own.live[k]?.(n, 0)).includes(n)) problems.push(`${lang} live: no number: ${k}`);
  if (Object.keys(own.live.did ?? {}).length !== 7) problems.push(`${lang} live: did needs 7 lines`);
  // The two example searches have to find something in the cards.
  const fold = t => t.toLocaleLowerCase(lang).normalize('NFD').replace(/\p{M}/gu, '');
  const cards = Object.entries(own.words).filter(([k]) => /^t\d/.test(k)).map(([, t]) => fold(t));
  for (const q of ['q1', 'q2']) if (!cards.some(t => t.includes(fold(own.words[q])))) problems.push(`${lang} words: ${q} finds nothing`);
}
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
console.log(`site: ${Object.keys(english.words).length} lines in ${files.join(', ')}`);
