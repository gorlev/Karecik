// Runs before the first paint: marks that scripts work and picks the language.
(() => {
  const root = document.documentElement;
  let lang;
  try { lang = localStorage.getItem('lang'); } catch {}
  if (lang !== 'en' && lang !== 'tr') lang = /^tr\b/i.test(navigator.language || '') ? 'tr' : 'en';
  root.lang = lang;
  root.classList.add('js');
})();
