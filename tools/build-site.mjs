#!/usr/bin/env node
// Builds what gets published: site/ plus one address per language (tr/, de/, ...), so search
// engines find each of them, and sitemap.xml. Usage: tools/build-site.mjs [folder]
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const top = fileURLToPath(new URL('..', import.meta.url)), site = path.join(top, 'site'), out = path.resolve(process.argv[2] ?? path.join(top, 'dist/site'));
const home = 'https://gorlev.github.io/Karecik/', repo = 'https://github.com/gorlev/Karecik';
const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
const locales = { en: 'en_US', tr: 'tr_TR', de: 'de_DE', fr: 'fr_FR', es: 'es_ES', it: 'it_IT', 'pt-BR': 'pt_BR', ja: 'ja_JP', ko: 'ko_KR', 'zh-Hans': 'zh_CN' };
const langs = ['en', ...fs.readdirSync(path.join(site, 'lang')).map(f => f.replace('.js', '')).sort()];
const url = lang => home + (lang === 'en' ? '' : `${lang}/`);
const attr = text => text.replace(/&(?!\w+;|#)/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
const plain = text => text.replace(/&nbsp;/g, '\u00a0').replace(/&amp;/g, '&');

function once(text, from, to) {
  if (text.split(from).length !== 2) throw new Error(`expected once in index.html: ${from}`);
  return text.replace(from, () => to);
}
const meta = (text, name, value) => {
  const tag = new RegExp(`(<meta (?:name|property)="${name}" content=")[^"]*`);
  if (!tag.test(text)) throw new Error(`no ${name} in index.html`);
  return text.replace(tag, (_, start) => start + attr(value));
};
const setAttr = (tag, name, value) => tag.replace(new RegExp(`(\\s${name}=")[^"]*`), (_, start) => start + attr(value));

function translate(page, lang) {
  const box = vm.createContext({ KARECIK: {} });
  vm.runInContext(fs.readFileSync(path.join(site, `lang/${lang}.js`), 'utf8'), box);
  const { words, labels } = box.KARECIK[lang];
  page = page.replace(/(<(\w+)[^>]*?\sdata-i="(\w+)"[^>]*>)(.*?)(<\/\2>)/gs, (_, open, tag, key, text, close) => open + words[key] + close);
  page = page.replace(/<[^>]+\sdata-(?:a|alt)="\w+"[^>]*>/g, tag => {
    const a = tag.match(/\sdata-a="(\w+)"/)?.[1], alt = tag.match(/\sdata-alt="(\w+)"/)?.[1];
    if (a) { tag = setAttr(setAttr(tag, 'aria-label', labels[a]), 'title', labels[a]); if (/\sdata-p\b/.test(tag)) tag = setAttr(tag, 'placeholder', labels[a]); }
    return alt ? setAttr(tag, 'alt', labels[alt]) : tag;
  });
  page = once(page, '<html lang="en">', `<html lang="${lang}" data-page="${lang}">`);
  page = page.replace(/<title>.*?<\/title>/, () => `<title>${words.title}</title>`);
  page = meta(page, 'description', plain(words.description));
  page = meta(page, 'og:title', plain(words.title));
  page = meta(page, 'og:description', plain(words.description));
  page = meta(page, 'og:url', url(lang));
  page = once(page, `<link rel="canonical" href="${home}">`, `<link rel="canonical" href="${url(lang)}">`);
  page = once(page, `<meta property="og:locale:alternate" content="${locales[lang]}">`, '<meta property="og:locale:alternate" content="en_US">');
  page = meta(page, 'og:locale', locales[lang]);
  page = page.replaceAll('img/editor-en-', `img/editor-${lang}-`);
  // One folder down
  return page.replace(/\s(?:src|href|srcset)="(?!https?:|#)/g, start => start + '../');
}

function describe(page, lang) {
  const alternates = [...langs.map(l => [l, url(l)]), ['x-default', home]].map(([l, u]) => `<link rel="alternate" hreflang="${l}" href="${u}">`).join('\n');
  const data = {
    '@context': 'https://schema.org', '@type': 'SoftwareApplication', name: 'Karecik', url: url(lang), inLanguage: lang,
    description: page.match(/<meta name="description" content="([^"]*)"/)[1].replace(/&quot;/g, '"').replace(/&amp;/g, '&'),
    applicationCategory: 'UtilitiesApplication', operatingSystem: 'macOS 14 or later', isAccessibleForFree: true, offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
    license: 'https://www.gnu.org/licenses/gpl-3.0.html', downloadUrl: `${repo}/releases/latest`, releaseNotes: `${repo}/blob/main/CHANGELOG.md`,
    image: `${home}img/og.png`, screenshot: `${home}img/editor-${lang}-light.webp`, sameAs: repo, author: { '@type': 'Person', name: 'Gorlev', url: 'https://github.com/gorlev' }
  };
  return once(page, '</head>', `${alternates}\n<script type="application/ld+json">${JSON.stringify(data).replace(/</g, '\\u003c')}</script>\n</head>`);
}

fs.rmSync(path.join(out, 'index.html'), { force: true });
fs.cpSync(site, out, { recursive: true });
for (const lang of langs) {
  const file = path.join(out, lang === 'en' ? '' : lang, 'index.html');
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, describe(lang === 'en' ? html : translate(html, lang), lang));
}
const links = langs.map(l => `    <xhtml:link rel="alternate" hreflang="${l}" href="${url(l)}"/>`).join('\n');
fs.writeFileSync(path.join(out, 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${langs.map(l => `  <url>\n    <loc>${url(l)}</loc>\n${links}\n  </url>`).join('\n')}
</urlset>
`);
console.log(`site: ${langs.length} pages and a sitemap in ${path.relative(process.cwd(), out)}`);
