// Runs before the first paint: marks that scripts work, picks the language, and starts loading it.
(() => {
  const root = document.documentElement, wanted = {}, own = ['tr', 'de', 'fr', 'es', 'it', 'pt-BR', 'ja', 'ko', 'zh-Hans'];
  const known = tag => {
    const base = String(tag).toLowerCase().split('-')[0];
    return base === 'en' ? 'en' : own.find(l => l.toLowerCase().split('-')[0] === base);
  };
  const K = window.KARECIK = {
    // The language pages live one folder down, so files are found from this script.
    base: new URL('.', document.currentScript.src).href,
    // Resolves once the lines of a language are there. English is already in the page.
    load: lang => wanted[lang] ??= lang === 'en' ? Promise.resolve() : new Promise((done, fail) => {
      const s = document.createElement('script');
      s.src = `${K.base}lang/${lang}.js`; s.onload = done;
      s.onerror = () => { delete wanted[lang]; s.remove(); fail(); };
      document.head.append(s);
    })
  };
  // A page made for one language keeps it. Otherwise an earlier choice wins, then the first language the visitor's system prefers that we speak.
  let lang = root.dataset.page;
  if (!lang) try { lang = localStorage.getItem('lang'); } catch {}
  if (lang !== 'en' && !own.includes(lang)) lang = (navigator.languages?.length ? navigator.languages : [navigator.language]).map(known).find(Boolean) ?? 'en';
  K.first = lang;
  root.classList.add('js');
  if (lang === 'en') return;
  // Keeps the English text from flashing by. Never for long, even when the file does not come.
  if (!root.dataset.page) {
    root.classList.add('waiting');
    setTimeout(() => root.classList.remove('waiting'), 1500);
  }
  K.load(lang).catch(() => {});
})();
