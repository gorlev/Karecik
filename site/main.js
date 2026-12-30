(() => {
  const root = document.documentElement;
  const $ = (q, el = document) => el.querySelector(q), $$ = (q, el = document) => [...el.querySelectorAll(q)];
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const calm = matchMedia('(prefers-reduced-motion: reduce)'), dark = matchMedia('(prefers-color-scheme: dark)');
  const touch = matchMedia('(hover: none)');
  const put = (el, r) => { el.style.left = r.x + 'px'; el.style.top = r.y + 'px'; el.style.width = r.w + 'px'; el.style.height = r.h + 'px'; };
  const blink = el => calm.matches || el.animate([{ opacity: .75 }, { opacity: 0 }], { duration: 380, easing: 'ease-out' });

  // ---------- Language ----------
  const K = window.KARECIK;
  const english = {}, englishLabels = {};
  $$('[data-i]').forEach(el => english[el.dataset.i] ??= el.innerHTML);
  $$('[data-a]').forEach(el => englishLabels[el.dataset.a] = el.getAttribute('aria-label'));
  $$('[data-alt]').forEach(el => englishLabels[el.dataset.alt] = el.alt);
  english.title = document.title;
  english.description = $('meta[name=description]').content;
  let lang = 'en', live = K.en.live;
  const onLang = [], picker = $('.lang'), now = $('.now'), choices = $$('.menu button');

  function speak(next) {
    lang = root.lang = K[next] ? next : 'en';
    live = K[lang].live;
    const words = K[lang].words ?? english, labels = K[lang].labels ?? englishLabels;
    document.title = words.title;
    $('meta[name=description]').content = words.description;
    $$('[data-i]').forEach(el => { const w = words[el.dataset.i]; if (w != null) el.innerHTML = w; });
    $$('[data-a]').forEach(el => {
      const w = labels[el.dataset.a];
      el.setAttribute('aria-label', w);
      if (el.title) el.title = w;
      if (el.dataset.p) el.placeholder = w;
    });
    $$('[data-alt]').forEach(el => el.alt = labels[el.dataset.alt]);
    $('.real source').srcset = `${K.base}img/editor-${lang}-dark.webp`;
    $('.real img').src = `${K.base}img/editor-${lang}-light.webp`;
    choices.forEach(b => b.setAttribute('aria-checked', b.lang === lang));
    const name = choices.find(b => b.lang === lang).textContent;
    $('b', now).textContent = name.replace(/ \(.*/, '');
    now.setAttribute('aria-label', `${labels.lang}: ${name}`);
    onLang.forEach(f => f());
  }
  let asked = null;
  function choose(next) {
    asked = next;
    // A slow file must not undo a later choice, and a missing one keeps the current language.
    K.load(next).then(() => {
      if (asked !== next) return;
      try { localStorage.setItem('lang', next); } catch {}
      if (root.dataset.page && next !== lang) location.href = K.base + (next === 'en' ? '' : `${next}/`);
      else speak(next);
    }, () => {});
  }
  const isOpen = () => picker.classList.contains('open');
  function menu(open, back = true) {
    if (open === isOpen()) return;
    picker.classList.toggle('open', open);
    now.setAttribute('aria-expanded', open);
    if (open) choices.find(b => b.lang === lang).focus({ preventScroll: true });
    else if (back) now.focus({ preventScroll: true });
  }
  now.addEventListener('click', () => menu(!isOpen()));
  choices.forEach(b => {
    b.addEventListener('click', () => { menu(false); choose(b.lang); });
    b.addEventListener('pointermove', e => { if (e.pointerType === 'mouse' && isOpen()) b.focus({ preventScroll: true }); });
  });
  picker.addEventListener('keydown', e => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    if (!isOpen()) { if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); menu(true); } return; }
    const at = choices.indexOf(document.activeElement), n = choices.length;
    const to = { ArrowDown: (at + 1) % n, ArrowUp: (at - 1 + n) % n, Home: 0, End: n - 1 }[e.key];
    if (to !== undefined) { e.preventDefault(); choices[to].focus(); }
    else if (e.key === 'Escape') { e.stopPropagation(); menu(false); }
    else if (e.key === 'Tab') menu(false);
    else if (e.key.length === 1 && e.key !== ' ') {
      const hit = [...choices.slice(at + 1), ...choices].find(b => b.textContent.toLowerCase().startsWith(e.key.toLowerCase()));
      if (hit) hit.focus();
    }
  });
  document.addEventListener('pointerdown', e => { if (!picker.contains(e.target)) menu(false, false); }, true);
  addEventListener('blur', () => menu(false, false));

  const tick = () => $('.clock').textContent = new Date().toLocaleTimeString(lang, { hour: 'numeric', minute: '2-digit' });
  onLang.push(tick);
  setInterval(tick, 20000);

  // ---------- The frame that travels ----------
  // Same geometry as the logo: any rectangle can wear its corners, and a square rectangle is the logo.
  const frame = (() => {
    const el = $('.frame'), parts = [...el.children], stops = $$('[data-frame]');
    const pull = [165, 135, 120, 95, 80], drag = [19, 17, 16, 14.5, 15];
    const body = parts.map(() => ({ x: 0, y: 0, s: .4, vx: 0, vy: 0, vs: 0, wait: 0 }));
    let stop = null, seen = null, running = false, last = 0, goal = [];

    function box(node) {
      const top = scrollY, r = node.getBoundingClientRect();
      if (node.dataset.frame === 'logo') {
        const s = r.width / 240, i = 20 * s;
        return { x0: r.left + i, y0: r.top + top + i, x1: r.right - i, y1: r.bottom + top - i, s };
      }
      const range = document.createRange();
      range.selectNodeContents(node);
      const lines = [...range.getClientRects()].filter(q => q.width > 1);
      if (!lines.length) return null;
      const em = parseFloat(getComputedStyle(node).fontSize), s = em / 150, wide = root.clientWidth;
      const left = Math.min(...lines.map(q => q.left)), right = Math.max(...lines.map(q => q.right));
      const head = lines[0].top, foot = lines[lines.length - 1].bottom, end = Math.max(...lines.filter(q => q.bottom > foot - em / 2).map(q => q.right));
      const side = Math.min(em * .42, left - 7);
      let x1 = Math.min(right + em * .42, wide - 7), y1 = foot + em * .26;
      // The little square needs its corner free of letters.
      const need = end + 119 * s + em * .1;
      if (need > x1) { if (need <= wide - 7) x1 = need; else y1 += 84 * s; }
      return { x0: left - side, y0: head + top - em * .26, x1, y1: y1 + top, s };
    }
    function aim() {
      const mid = innerHeight * .44;
      let best = stops[0], near = Infinity;
      for (const s of stops) {
        const r = s.getBoundingClientRect(), d = Math.abs(r.top + r.height / 2 - mid);
        if (d < near) { near = d; best = s; }
      }
      const b = box(best);
      if (!b) return;
      stop = best;
      el.classList.toggle('white', !!best.closest('.end'));
      root.classList.toggle('ending', $('.end').getBoundingClientRect().top < 40 && $('.end').getBoundingClientRect().bottom > 40);
      const q = 119 * b.s;
      goal = [[b.x0, b.y0, b.s], [b.x1, b.y0, b.s], [b.x0, b.y1, b.s], [b.x1, b.y1, b.s], [b.x1 - q, b.y1 - q, b.s]];
      if (seen === best && !running || calm.matches) settle();
      else run();
      seen = best;
    }
    function settle() { body.forEach((p, i) => { [p.x, p.y, p.s] = goal[i]; p.vx = p.vy = p.vs = 0; }); draw(); }
    function draw() {
      body.forEach((p, i) => {
        const sx = i < 4 && i % 2 ? -p.s : p.s, sy = i < 4 && i > 1 ? -p.s : p.s;
        parts[i].style.transform = `translate(${p.x.toFixed(2)}px,${p.y.toFixed(2)}px) scale(${sx.toFixed(4)},${sy.toFixed(4)})`;
      });
    }
    function run() { if (!running) { running = true; last = performance.now(); requestAnimationFrame(step); } }
    function step(now) {
      const dt = Math.min(.12, (now - last) / 1000), steps = Math.max(1, Math.ceil(dt / .008)), h = dt / steps;
      let moving = false;
      last = now;
      for (let n = 0; n < steps; n++) body.forEach((p, i) => {
        if (p.wait > 0) { p.wait -= h; moving = true; return; }
        const [x, y, s] = goal[i], k = pull[i], c = drag[i];
        p.vx += ((x - p.x) * k - p.vx * c) * h; p.vy += ((y - p.y) * k - p.vy * c) * h; p.vs += ((s - p.s) * k - p.vs * c) * h;
        p.x += p.vx * h; p.y += p.vy * h; p.s = Math.max(.001, p.s + p.vs * h);
        if (Math.abs(p.vx) + Math.abs(p.vy) > 2 || Math.abs(x - p.x) + Math.abs(y - p.y) > .4 || Math.abs(s - p.s) > .002) moving = true;
      });
      draw();
      if (moving) requestAnimationFrame(step); else { running = false; settle(); }
    }
    function enter() {
      const b = box(stops[0]);
      if (calm.matches || scrollY > 80 || !b) return aim();
      const far = 420;
      [[b.x0 - far, b.y0 - far], [b.x1 + far, b.y0 - far], [b.x0 - far, b.y1 + far], [b.x1 + far, b.y1 + far]].forEach(([x, y], i) => Object.assign(body[i], { x, y, s: b.s, wait: .1 + i * .08 }));
      // The square appears in the opposite corner and slides home.
      Object.assign(body[4], { x: b.x0 + 39 * b.s, y: b.y0 + 39 * b.s, s: .001, wait: .55 });
      draw(); aim();
    }
    let queued = false;
    const later = () => { if (!queued) { queued = true; requestAnimationFrame(() => { queued = false; aim(); }); } };
    addEventListener('scroll', later, { passive: true });
    addEventListener('resize', later);
    new ResizeObserver(later).observe($('main'));
    onLang.push(later);
    return { enter, parts: () => body.map(p => ({ x: p.x, y: p.y - scrollY, s: p.s })) };
  })();

  // ---------- Taking pictures of the harbor ----------
  const hero = $('.hero'), scene = $('.scene'), veil = $('.veil'), size = $('.size'), loupe = $('.loupe'), cross = $('.cross'), help = $('.help');
  const lens = $('canvas', loupe).getContext('2d');
  const tokens = ['--sky1', '--sky2', '--sky3', '--sea1', '--sea2', '--sun', '--far', '--near', '--glint', '--gull', '--boat', '--ink-hull', '--lit', '--stars', '--ember'];
  const bracket = new Path2D($('#bracket').getAttribute('d'));

  function picture(svg, w, h, scale) {
    const copy = svg.cloneNode(true), css = getComputedStyle(root);
    const from = [svg, ...svg.querySelectorAll('*')], to = [copy, ...copy.querySelectorAll('*')];
    from.forEach((node, i) => {
      if (node.matches('.ferry, .flip, .gulls, .gulls use, .sun')) to[i].setAttribute('transform', getComputedStyle(node).transform.replace('none', ''));
    });
    copy.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    copy.setAttribute('width', w * scale); copy.setAttribute('height', h * scale);
    const style = `<style>svg{${tokens.map(t => `${t}:${css.getPropertyValue(t)}`).join(';')};color:${getComputedStyle(svg).color}}.stars{opacity:var(--stars)}.lc{fill:currentColor}.ls{fill:var(--ember)}svg.i{fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}</style>`;
    copy.insertAdjacentHTML('afterbegin', style + (svg === scene ? $('.defs').innerHTML : ''));
    const url = URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(copy)], { type: 'image/svg+xml' }));
    const img = new Image();
    return new Promise((ok, no) => { img.onload = () => ok(img); img.onerror = no; img.src = url; }).finally(() => URL.revokeObjectURL(url));
  }

  /** Draws the hero as it looks right now, and notes every word and where it is. */
  async function freeze() {
    const area = hero.getBoundingClientRect(), W = area.width, H = area.height, scale = Math.min(devicePixelRatio || 1, 2);
    const canvas = document.createElement('canvas'), words = [];
    canvas.width = Math.round(W * scale); canvas.height = Math.round(H * scale);
    const c = canvas.getContext('2d', { willReadFrequently: true });
    c.scale(scale, scale);
    const at = r => ({ x: r.left - area.left, y: r.top - area.top, w: r.width, h: r.height });
    const corners = frame.parts(), ink = getComputedStyle($('.frame')).color;
    const svgs = [scene, ...$$('.files svg, .pitch .cta svg')].filter(s => s.getClientRects().length);
    const texts = [], boxes = $$('[data-box]', hero).map(b => [at(b.getBoundingClientRect()), getComputedStyle(b)]);
    const walk = document.createTreeWalker(hero, NodeFilter.SHOW_TEXT);
    for (let node; node = walk.nextNode();) {
      const p = node.parentElement;
      if (!p.closest('.pitch, .files') || !p.getClientRects().length) continue;
      const css = getComputedStyle(p);
      for (const m of node.data.matchAll(/\S+/g)) {
        const range = document.createRange();
        range.setStart(node, m.index); range.setEnd(node, m.index + m[0].length);
        const r = range.getClientRects()[0];
        if (r) texts.push([m[0], at(r), css]);
      }
    }
    const images = await Promise.all(svgs.map(s => { const r = at(s.getBoundingClientRect()); return picture(s, r.w, r.h, scale).then(i => [i, r]); }));
    const paint = ([img, r]) => c.drawImage(img, r.x, r.y, r.w, r.h);
    paint(images[0]);
    for (const [r, css] of boxes) { c.fillStyle = css.backgroundColor; c.beginPath(); c.roundRect ? c.roundRect(r.x, r.y, r.w, r.h, Math.min(r.h / 2, parseFloat(css.borderRadius))) : c.rect(r.x, r.y, r.w, r.h); c.fill(); }
    images.slice(1).forEach(paint);
    for (const [word, r, css] of texts) {
      c.font = `${css.fontWeight} ${css.fontSize} ${css.fontFamily}`;
      if ('letterSpacing' in c) c.letterSpacing = css.letterSpacing === 'normal' ? '0px' : css.letterSpacing;
      c.fillStyle = css.color;
      const m = c.measureText(word), up = m.fontBoundingBoxAscent, down = m.fontBoundingBoxDescent;
      c.fillText(word, r.x, r.y + (r.h - up - down) / 2 + up);
      words.push({ word, ...r });
    }
    corners.forEach((p, i) => {
      c.save(); c.translate(p.x - area.left, p.y - area.top);
      c.scale(i < 4 && i % 2 ? -p.s : p.s, i < 4 && i > 1 ? -p.s : p.s);
      c.fillStyle = i < 4 ? ink : '#FF4F1F';
      if (i < 4) c.fill(bracket); else { c.beginPath(); c.roundRect ? c.roundRect(0, 0, 80, 80, 11) : c.rect(0, 0, 80, 80); c.fill(); }
      c.restore();
    });
    return { canvas, c, scale, words };
  }

  let shot = null, frozen = null, rect = null, aiming = false, tried = false, helpTimer;
  const say = (text, ms) => { clearTimeout(helpTimer); help.textContent = text; help.classList.toggle('on', !!text); if (ms) helpTimer = setTimeout(() => say(''), ms); };

  function hold() {
    tried = true;
    root.classList.add('busy');
    frozen = null;
    shot = freeze().then(f => frozen = f).catch(() => null);
  }
  function release() {
    root.classList.remove('busy', 'aim');
    aiming = false; rect = null;
    veil.hidden = loupe.hidden = cross.hidden = true;
  }
  function select(r) {
    rect = r;
    veil.hidden = false;
    put(veil, r);
    size.textContent = `${Math.round(r.w)} × ${Math.round(r.h)}`;
    size.classList.toggle('up', r.y + r.h + 52 > hero.clientHeight);
  }
  function look(x, y) {
    const W = hero.clientWidth, H = hero.clientHeight;
    cross.hidden = false;
    cross.children[0].style.transform = `translateY(${y}px)`; cross.children[1].style.transform = `translateX(${x}px)`;
    if (!frozen) return;
    const n = 15, cell = 224 / n, s = frozen.scale, px = clamp(Math.round(x * s), 0, frozen.canvas.width - 1), py = clamp(Math.round(y * s), 0, frozen.canvas.height - 1), half = n >> 1;
    lens.imageSmoothingEnabled = false;
    lens.fillStyle = '#121317'; lens.fillRect(0, 0, 224, 224);
    lens.drawImage(frozen.canvas, px - half, py - half, n, n, 0, 0, 224, 224);
    lens.fillStyle = 'rgba(255,79,31,.35)';
    lens.fillRect(half * cell, 0, cell, 224); lens.fillRect(0, half * cell, 224, cell);
    lens.drawImage(frozen.canvas, px, py, 1, 1, half * cell, half * cell, cell, cell);
    lens.strokeStyle = 'rgba(0,0,0,.1)'; lens.lineWidth = 1; lens.beginPath();
    for (let i = 1; i < n; i++) { lens.moveTo(i * cell, 0); lens.lineTo(i * cell, 224); lens.moveTo(0, i * cell); lens.lineTo(224, i * cell); }
    lens.stroke();
    lens.strokeStyle = '#fff'; lens.lineWidth = 3; lens.strokeRect(half * cell, half * cell, cell, cell);
    const d = frozen.c.getImageData(px, py, 1, 1).data, hex = '#' + [d[0], d[1], d[2]].map(v => v.toString(16).padStart(2, '0')).join('').toUpperCase();
    $('b', loupe).textContent = hex; $('span i', loupe).style.background = hex;
    const lx = x + 24 + 112 > W ? x - 136 : x + 24, up = touch.matches || y + 24 + 142 > H;
    loupe.hidden = false;
    loupe.style.transform = `translate(${clamp(lx, 6, W - 118)}px,${up ? Math.max(50, y - 166) : y + 24}px)`;
  }

  async function take() {
    const r = rect, f = await shot;
    if (!r || !f) return release();
    const s = f.scale, out = document.createElement('canvas');
    out.width = Math.max(1, Math.round(r.w * s)); out.height = Math.max(1, Math.round(r.h * s));
    out.getContext('2d').drawImage(f.canvas, Math.round(r.x * s), Math.round(r.y * s), out.width, out.height, 0, 0, out.width, out.height);
    const inside = f.words.filter(w => w.x >= r.x - 2 && w.y + w.h * .25 >= r.y && w.x + w.w <= r.x + r.w + 2 && w.y + w.h * .8 <= r.y + r.h).map(w => w.word).join(' ');
    const blob = await new Promise(ok => out.toBlob(ok, 'image/png'));
    release();
    blink($('.flash', hero));
    if (!blob) return;
    keep({ url: URL.createObjectURL(blob), w: r.w, h: r.h, words: inside, from: r });
    say(live.taken, 4200);
  }

  let start = null;
  const point = e => { const b = hero.getBoundingClientRect(); return { x: clamp(e.clientX - b.left, 0, b.width), y: clamp(e.clientY - b.top, 0, b.height) }; };
  const between = (a, b) => ({ x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), w: Math.abs(a.x - b.x), h: Math.abs(a.y - b.y) });
  hero.addEventListener('pointerdown', e => {
    if (e.button || !e.isPrimary || e.target.closest('.try')) return;
    start = { ...point(e), id: e.pointerId, on: false };
    tried = true;
  });
  addEventListener('pointermove', e => {
    if (start && e.pointerId === start.id) {
      const p = point(e);
      if (!start.on) {
        if (Math.hypot(p.x - start.x, p.y - start.y) < 5) return;
        start.on = true;
        say('');
        if (!aiming) hold();
        try { hero.setPointerCapture(start.id); } catch {}
      }
      select(between(start, p));
      look(p.x, p.y);
    } else if (aiming && !start && e.pointerType === 'mouse') { const p = point(e); look(p.x, p.y); }
  }, { passive: true });
  addEventListener('pointerup', e => {
    if (!start || e.pointerId !== start.id) return;
    const was = start;
    start = null;
    if (!was.on) { if (aiming) finish(); return; }
    // The drag may have started on the download button: that is a capture, not a click.
    const swallow = ev => { ev.preventDefault(); ev.stopPropagation(); };
    addEventListener('click', swallow, true);
    setTimeout(() => removeEventListener('click', swallow, true), 0);
    if (rect && rect.w >= 16 && rect.h >= 16) take(); else release();
  });
  addEventListener('pointercancel', () => { if (start) { start = null; release(); } });
  hero.addEventListener('dragstart', e => e.preventDefault());

  const boat = () => { const b = $('.ferry').getBoundingClientRect(), h = hero.getBoundingClientRect(); return { x: b.left - h.left, y: b.top - h.top, w: b.width, h: b.height }; };
  function mode() {
    if (aiming) return finish();
    hold();
    aiming = true;
    root.classList.add('aim');
    const b = boat(), w = Math.min(280, hero.clientWidth - 40), h = 190;
    select({ x: clamp(b.x + b.w / 2 - w / 2, 8, hero.clientWidth - w - 8), y: clamp(b.y + b.h / 2 - h * .62, 50, hero.clientHeight - h - 8), w, h });
    say(touch.matches ? live.aimTouch : live.aimKeys);
  }
  const finish = () => { say(''); take(); };
  const giveUp = () => { say(''); start = null; release(); };
  $('#shoot').addEventListener('click', mode);
  document.addEventListener('pointerdown', e => { if (aiming && !e.target.closest('.hero')) giveUp(); });
  new IntersectionObserver(([i]) => hero.classList.toggle('asleep', !i.isIntersecting)).observe(hero);
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && (aiming || start)) return giveUp();
    if (!aiming || !rect) return;
    if (e.key === 'Enter') { e.preventDefault(); return finish(); }
    if (e.key === 'Tab') return giveUp();
    const d = { ArrowLeft: [-10, 0], ArrowRight: [10, 0], ArrowUp: [0, -10], ArrowDown: [0, 10] }[e.key];
    if (!d) return;
    e.preventDefault();
    const W = hero.clientWidth, H = hero.clientHeight, r = { ...rect };
    if (e.shiftKey) { r.w = clamp(r.w + d[0], 24, W - r.x); r.h = clamp(r.h + d[1], 24, H - r.y); }
    else { r.x = clamp(r.x + d[0], 0, W - r.w); r.y = clamp(r.y + d[1], 0, H - r.h); }
    select(r);
    look(r.x + r.w, r.y + r.h);
  });

  // A ghost pointer shows the gesture a few times, until somebody tries it.
  async function hint() {
    const ghost = $('.ghost'), hand = $('.pointer');
    const wait = ms => new Promise(ok => setTimeout(ok, ms));
    await wait(2300);
    for (let n = 0; n < 3 && !tried && !calm.matches; n++) {
      if (scrollY < 200) {
        const b = boat(), r = { x: b.x - 26, y: b.y - 40, w: b.w + 52, h: b.h + 70 };
        const t0 = performance.now();
        ghost.hidden = false; ghost.style.opacity = hand.style.opacity = 1;
        await new Promise(done => requestAnimationFrame(function go(now) {
          if (tried) return done();
          const t = clamp((now - t0 - 350) / 1100, 0, 1), k = t * t * (3 - 2 * t);
          put(ghost, { x: r.x, y: r.y, w: Math.max(2, r.w * k), h: Math.max(2, r.h * k) });
          hand.style.transform = `translate(${r.x + r.w * k}px,${r.y + r.h * k}px)`;
          now - t0 < 2100 ? requestAnimationFrame(go) : done();
        }));
        ghost.style.opacity = hand.style.opacity = 0;
      }
      await wait(tried ? 0 : 5200);
    }
    ghost.hidden = true; hand.style.opacity = 0;
  }

  // ---------- Kept captures ----------
  const shelf = $('.cards'), kept = [];
  function keep(cap) {
    $$('.card:not(.pinned)', shelf).forEach(c => c.remove());
    const pinned = $$('.card', shelf);
    if (pinned.length > 2) pinned[0].remove();
    const phone = innerWidth < 700, k = Math.min((phone ? 170 : 270) / cap.w, (phone ? 120 : 190) / cap.h, 1.25);
    const card = document.createElement('div');
    card.className = 'card'; card.tabIndex = 0; card.setAttribute('role', 'group');
    card.innerHTML = `<img alt="" draggable="false"><p><button type="button" class="pinb" aria-pressed="false"></button><a></a><button type="button" class="closeb"></button></p>`;
    const img = $('img', card), pin = $('.pinb', card), save = $('a', card), close = $('.closeb', card);
    img.src = cap.url; img.style.width = Math.max(56, cap.w * k) + 'px'; img.style.height = Math.max(40, cap.h * k) + 'px'; img.style.objectFit = 'cover';
    const label = () => {
      card.setAttribute('aria-label', live.card); img.alt = live.yours;
      pin.textContent = card.classList.contains('pinned') ? live.unpin : live.pin;
      save.textContent = live.save; close.textContent = live.close;
      save.download = live.file + '.png';
    };
    card.label = label; label();
    save.href = cap.url;
    shelf.append(card);
    const stay = on => { card.classList.toggle('pinned', on); pin.setAttribute('aria-pressed', on); label(); drift(); };
    pin.addEventListener('click', () => stay(!card.classList.contains('pinned')));
    close.addEventListener('click', () => { card.remove(); $('#shoot').focus({ preventScroll: true }); });

    let x = 0, y = 0, grab = null;
    const move = () => card.style.transform = `translate(${x}px,${y}px)`;
    const nudge = (dx, dy) => {
      const r = card.getBoundingClientRect();
      x += clamp(dx, 8 - r.left, innerWidth - 8 - r.right); y += clamp(dy, 52 - r.top, innerHeight - 20 - r.bottom); move();
    };
    card.addEventListener('pointerdown', e => { if (!e.button && !e.target.closest('p')) { grab = [e.clientX, e.clientY]; card.setPointerCapture(e.pointerId); } });
    card.addEventListener('pointermove', e => {
      if (!grab) return;
      const dx = e.clientX - grab[0], dy = e.clientY - grab[1];
      if (Math.hypot(dx, dy) > 3 && !card.classList.contains('pinned')) stay(true);
      grab = [e.clientX, e.clientY]; nudge(dx, dy);
    });
    card.addEventListener('lostpointercapture', () => grab = null);
    card.addEventListener('keydown', e => {
      const d = { ArrowLeft: [-16, 0], ArrowRight: [16, 0], ArrowUp: [0, -16], ArrowDown: [0, 16] }[e.key];
      if (e.target === card && d) { e.preventDefault(); stay(true); nudge(...d); }
    });

    // Lifts off exactly where it was cut out, tilts, then goes to its corner.
    if (!calm.matches) {
      const home = img.getBoundingClientRect(), top = hero.getBoundingClientRect().top;
      const w = img.offsetWidth, h = img.offsetHeight, hx = home.left + home.width / 2, hy = home.top + home.height / 2;
      const cx = cap.from.x + cap.w / 2 - hx, cy = cap.from.y + top + cap.h / 2 - hy, sx = cap.w / w, sy = cap.h / h;
      const lift = Math.min(1.08, innerWidth * .8 / cap.w, innerHeight * .7 / cap.h), tilt = cap.from.x + cap.w / 2 < innerWidth / 2 ? 4 : -4;
      img.animate([
        { transform: `translate(${cx}px,${cy}px) scale(${sx},${sy})`, easing: 'cubic-bezier(.3,1.5,.5,1)' },
        { transform: `translate(${cx}px,${cy - 12}px) scale(${sx * lift},${sy * lift}) rotate(${tilt}deg)`, offset: .42, easing: 'cubic-bezier(.6,0,.2,1)' },
        { transform: 'rotate(-3deg)' }], { duration: 1250 });
      $('p', card).animate([{ opacity: 0 }, { opacity: 0, offset: .85 }, { opacity: 1 }], { duration: 1450 });
    }
    kept.unshift(cap);
    if (kept.length > 6) kept.pop();
    addToLibrary();
    openInEditor(cap);
  }
  // A capture that is not pinned stays with the harbor.
  const drift = () => { const away = scrollY > hero.offsetHeight * .6; $$('.card', shelf).forEach(c => c.classList.toggle('away', away && !c.classList.contains('pinned'))); };
  addEventListener('scroll', drift, { passive: true });
  onLang.push(() => $$('.card', shelf).forEach(c => c.label()));

  // ---------- Hide sensitive info ----------
  const secrets = $$('.secret'), hideAll = $('#hideall'), found = $('.found');
  const secretText = new Map(secrets.map(s => [s, s.textContent]));
  function mosaic(el, block) {
    const cv = $('canvas', el) || el.appendChild(document.createElement('canvas')), css = getComputedStyle(el), d = Math.min(devicePixelRatio || 1, 2);
    const w = el.offsetWidth, h = el.offsetHeight, ink = getComputedStyle(root).getPropertyValue('--ink');
    const src = document.createElement('canvas');
    src.width = Math.ceil(w * d); src.height = Math.ceil(h * d);
    const a = src.getContext('2d');
    a.scale(d, d); a.fillStyle = getComputedStyle(root).getPropertyValue('--panel'); a.fillRect(0, 0, w, h);
    a.fillStyle = ink; a.font = `600 ${css.fontSize} ${css.fontFamily}`; a.textBaseline = 'middle';
    a.fillText(secretText.get(el), 5, h / 2, w - 10);
    const small = document.createElement('canvas');
    small.width = Math.max(1, Math.round(w / block)); small.height = Math.max(1, Math.round(h / block));
    small.getContext('2d').drawImage(src, 0, 0, small.width, small.height);
    cv.width = src.width; cv.height = src.height;
    const b = cv.getContext('2d');
    b.imageSmoothingEnabled = false;
    b.drawImage(small, 0, 0, cv.width, cv.height);
  }
  function cover(el, on) {
    if ((el.getAttribute('aria-pressed') === 'true') === on) return;
    el.setAttribute('aria-pressed', on);
    clearTimeout(el.timer);
    if (on) {
      el.setAttribute('aria-label', live.hidden);
      const sizes = calm.matches ? [7] : [2, 3.5, 5, 7];
      const next = () => { mosaic(el, sizes.shift()); if (sizes.length) el.timer = setTimeout(next, 65); };
      next();
    } else { el.removeAttribute('aria-label'); $('canvas', el)?.remove(); }
  }
  function tally() {
    const n = secrets.filter(s => s.getAttribute('aria-pressed') === 'true').length, all = n === secrets.length;
    hideAll.setAttribute('aria-pressed', all);
    hideAll.textContent = all ? live.show : live.hide;
    found.textContent = all ? live.found(n) : live.one;
  }
  secrets.forEach(s => { s.setAttribute('aria-pressed', false); s.addEventListener('click', () => { cover(s, s.getAttribute('aria-pressed') !== 'true'); tally(); }); });
  hideAll.addEventListener('click', () => {
    const on = hideAll.getAttribute('aria-pressed') !== 'true';
    secrets.forEach((s, i) => setTimeout(() => { cover(s, on); if (i === secrets.length - 1) tally(); }, calm.matches ? 0 : i * 80));
  });
  const recover = () => secrets.forEach(s => { if (s.getAttribute('aria-pressed') === 'true') { mosaic(s, 7); s.setAttribute('aria-label', live.hidden); } });
  dark.addEventListener('change', recover); addEventListener('resize', recover);
  onLang.push(tally, recover);

  // ---------- Drawing on a picture ----------
  const desk = $('.desk'), pic = $('.shot'), ink = $('.ink'), spot = $('.spot');
  const NS = 'http://www.w3.org/2000/svg';
  let tool = 'arrow', tall = 625, marks = [...ink.children], cursor = { x: 500, y: 312 };

  /** Tapered arrow that bends toward its tip. `p` runs from 0 to 1 while it draws itself. */
  function arrow(x0, y0, x1, y1, p) {
    const L = Math.hypot(x1 - x0, y1 - y0) || 1, cx = (x0 + x1) / 2 + (y1 - y0) * .22, cy = (y0 + y1) / 2 - (x1 - x0) * .22;
    const P = t => { const u = 1 - t; return [u * u * x0 + 2 * u * t * cx + t * t * x1, u * u * y0 + 2 * u * t * cy + t * t * y1]; };
    const N = t => { const a = (1 - t) * (cx - x0) + t * (x1 - cx), b = (1 - t) * (cy - y0) + t * (y1 - cy), l = Math.hypot(a, b) || 1; return [-b / l, a / l]; };
    const h = clamp(L * .24, 26, 64), w = h * .27, last = Math.max(.04, p), neck = Math.max(0, last - h / L * .85), left = [], right = [];
    for (let i = 0; i <= 14; i++) {
      const t = i / 14 * neck, [x, y] = P(t), [a, b] = N(t), k = w * (.35 + .65 * t);
      left.push([x + a * k, y + b * k]); right.unshift([x - a * k, y - b * k]);
    }
    const [bx, by] = P(neck), [a, b] = N(neck), k = h * .55;
    return 'M' + [...left, [bx + a * k, by + b * k], P(last), [bx - a * k, by - b * k], ...right].map(q => q.map(v => v.toFixed(1)).join(' ')).join('L') + 'Z';
  }
  const make = (name, cls) => { const el = document.createElementNS(NS, name); el.setAttribute('class', cls); ink.append(el); marks.push(el); return el; };
  function drawArrow(el, a, ms = 480) {
    if (calm.matches) return el.setAttribute('d', arrow(...a, 1));
    const t0 = performance.now();
    requestAnimationFrame(function go(now) { const t = clamp((now - t0) / ms, 0, 1); el.setAttribute('d', arrow(...a, 1 - (1 - t) ** 3)); if (t < 1) requestAnimationFrame(go); });
  }
  function step(x, y, wait = 0) {
    const n = marks.filter(m => m.classList.contains('st')).length + 1, g = make('g', 'st new');
    g.setAttribute('transform', `translate(${x.toFixed(1)} ${y.toFixed(1)})`);
    g.innerHTML = `<g><circle r="24"/><text y="9">${n}</text></g>`;
    setTimeout(() => g.classList.remove('new'), 30 + wait);
  }
  const wipe = () => { marks.forEach(m => m.remove()); marks = []; };
  function openInEditor(cap) {
    let img = $('img.pic', pic);
    if (!img) { img = new Image(); img.className = 'pic'; $('.pic', pic).replaceWith(img); }
    img.src = cap.url; img.alt = ''; img.draggable = false;
    const r = clamp(cap.w / cap.h, .5, 3.4);
    pic.style.setProperty('--r', r.toFixed(3));
    tall = 1000 / r;
    ink.setAttribute('viewBox', `0 0 1000 ${tall.toFixed(1)}`);
    wipe(); introDone = true;
  }
  const inPic = e => { const b = pic.getBoundingClientRect(); return { x: clamp((e.clientX - b.left) / b.width, 0, 1) * 1000, y: clamp((e.clientY - b.top) / b.height, 0, 1) * tall }; };
  let line = null;
  pic.addEventListener('pointerdown', e => { if (!e.button && e.isPrimary) { line = { ...inPic(e), el: null }; try { pic.setPointerCapture(e.pointerId); } catch {} } });
  pic.addEventListener('pointermove', e => {
    if (!line) return;
    const p = inPic(e);
    if (!line.el && Math.hypot(p.x - line.x, p.y - line.y) < 14) return;
    if (tool === 'step') { line.moved = p; return; }
    line.el ??= make('path', tool === 'pen' ? 'hl' : 'ar');
    line.el.setAttribute('d', tool === 'pen' ? `M${line.x} ${line.y}L${p.x} ${Math.abs(p.y - line.y) < 26 ? line.y : p.y}` : arrow(line.x, line.y, p.x, p.y, 1));
  });
  pic.addEventListener('pointerup', () => { if (line && !line.el) { const p = line.moved || line; step(p.x, p.y); } line = null; });
  pic.addEventListener('pointercancel', () => { line?.el?.remove(); line = null; });
  const undo = () => marks.pop()?.remove();
  const showSpot = () => { spot.style.left = cursor.x / 10 + '%'; spot.style.top = cursor.y / tall * 100 + '%'; };
  const setTool = t => { tool = t; $$('[data-tool]').forEach(b => b.setAttribute('aria-pressed', b.dataset.tool === t)); };
  pic.addEventListener('focus', () => { cursor.y = Math.min(cursor.y, tall); showSpot(); });
  $('#editor').addEventListener('keydown', e => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') { e.preventDefault(); return undo(); }
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    const t = { a: 'arrow', n: 'step', h: 'pen' }[e.key.toLowerCase()];
    if (t) return setTool(t);
    if (e.target !== pic) return;
    const d = { ArrowLeft: [-25, 0], ArrowRight: [25, 0], ArrowUp: [0, -25], ArrowDown: [0, 25] }[e.key];
    if (d) { e.preventDefault(); cursor.x = clamp(cursor.x + d[0], 0, 1000); cursor.y = clamp(cursor.y + d[1], 0, tall); showSpot(); }
    if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault();
      const { x, y } = cursor, sx = x > 500 ? -1 : 1, sy = y > tall / 2 ? -1 : 1;
      if (tool === 'step') step(x, y);
      else if (tool === 'pen') make('path', 'hl').setAttribute('d', `M${x - 110} ${y}H${x + 110}`);
      else drawArrow(make('path', 'ar'), [x + sx * 210, y + sy * 130, x, y]);
    }
  });
  $$('[data-tool]').forEach(b => b.addEventListener('click', () => setTool(b.dataset.tool)));
  $('#undo').addEventListener('click', undo);
  $$('.sw button').forEach(b => b.addEventListener('click', () => {
    $$('.sw button').forEach(o => o.setAttribute('aria-pressed', o === b));
    $$('.bd').forEach(o => o.classList.toggle('on', o.classList.contains(b.dataset.bd)));
    desk.classList.toggle('bare', b.dataset.bd === 'none');
  }));
  let introDone = calm.matches;
  function introEditor() {
    if (introDone) return;
    introDone = true;
    drawArrow(make('path', 'ar'), [850, 96, 600, 250], 620);
    step(222, 352, 650); step(470, 500, 900);
  }

  // ---------- Scrolling capture ----------
  const view = $('.view'), paper = $('.paper'), sheet = $('.paper svg'), px = $('.px b'), roll = { got: 0, raf: 0 };
  function unroll() {
    const all = view.scrollHeight, seen = Math.min(1, (view.scrollTop + view.clientHeight) / all);
    roll.got = Math.max(roll.got, seen);
    const w = paper.clientWidth, h = w * 1800 / 420, k = Math.min(1, paper.clientHeight / (h * roll.got));
    sheet.style.transform = `scale(${k.toFixed(4)})`;
    sheet.style.clipPath = `inset(0 0 ${((1 - roll.got) * 100).toFixed(2)}% 0 round 12px)`;
    px.textContent = Math.round(roll.got * 1800).toLocaleString(lang);
  }
  function stopRoll() { cancelAnimationFrame(roll.raf); roll.raf = 0; }
  function autoScroll() {
    stopRoll();
    roll.got = 0; view.scrollTop = 0;
    const end = view.scrollHeight - view.clientHeight, t0 = performance.now(), ms = calm.matches ? 1 : 5200;
    roll.raf = requestAnimationFrame(function go(now) {
      const t = clamp((now - t0) / ms, 0, 1);
      view.scrollTop = end * (t < .5 ? 2 * t * t : 1 - 2 * (1 - t) ** 2); unroll();
      roll.raf = t < 1 ? requestAnimationFrame(go) : 0;
    });
  }
  view.addEventListener('scroll', () => { if (!roll.raf) unroll(); }, { passive: true });
  ['wheel', 'pointerdown', 'keydown'].forEach(n => view.addEventListener(n, stopRoll, { passive: true }));
  $('#auto').addEventListener('click', autoScroll);
  addEventListener('resize', unroll);
  onLang.push(unroll);

  // ---------- Library ----------
  const q = $('#q'), grid = $('.grid'), none = $('.none');
  // Dotted and dotless i count as the same letter, and lengths never change.
  const fold = s => s.replace(/[İIı]/g, 'i').toLowerCase();
  function addToLibrary() {
    $$('.mine', grid).forEach(f => f.remove());
    kept.slice(0, 3).reverse().forEach(cap => {
      const f = document.createElement('figure');
      f.className = 'mine';
      f.innerHTML = '<div class="th"><img></div><figcaption></figcaption><small class="words"></small>';
      const img = $('img', f);
      img.src = cap.url; img.alt = live.yours;
      $('figcaption', f).textContent = live.yours; $('small', f).textContent = cap.words || live.noWords;
      if (!cap.words) f.dataset.blank = '';
      grid.prepend(f);
    });
    search();
  }
  function search() {
    const word = fold(q.value.trim());
    $$('mark', grid).forEach(m => { const p = m.parentNode; m.replaceWith(...m.childNodes); p.normalize(); });
    const cards = $$('figure', grid), before = new Map(cards.filter(c => !c.hidden).map(c => [c, c.getBoundingClientRect()]));
    let n = 0;
    for (const card of cards) {
      let hit = !word;
      if (word && !('blank' in card.dataset)) {
        const walk = document.createTreeWalker(card, NodeFilter.SHOW_TEXT), nodes = [];
        while (walk.nextNode()) nodes.push(walk.currentNode);
        for (const node of nodes) {
          if (node.parentElement.closest('figcaption')) continue;
          const at = fold(node.data).indexOf(word);
          if (at < 0) continue;
          hit = true;
          const range = document.createRange(), m = document.createElement('mark');
          range.setStart(node, at); range.setEnd(node, Math.min(node.length, at + word.length));
          range.surroundContents(m);
        }
      }
      card.hidden = !hit;
      n += hit;
    }
    none.hidden = n > 0;
    $('.count').textContent = live.count(n);
    if (!calm.matches) cards.forEach(c => {
      if (c.hidden) return;
      const a = before.get(c), b = c.getBoundingClientRect();
      if (!a) c.animate([{ opacity: 0, transform: 'scale(.94)' }, { opacity: 1, transform: 'none' }], { duration: 220, easing: 'ease-out' });
      else if (a.left !== b.left || a.top !== b.top) c.animate([{ transform: `translate(${a.left - b.left}px,${a.top - b.top}px)` }, { transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.2,.8,.2,1)' });
    });
  }
  q.addEventListener('input', search);
  $$('.chips button').forEach(b => b.addEventListener('click', () => { q.value = fold(q.value) === fold(b.textContent) ? '' : b.textContent; search(); }));
  onLang.push(() => { q.value = ''; addToLibrary(); });

  // ---------- Shortcuts ----------
  const mini = $('.mini'), pick = $('.pick'), told = $('#keysay');
  const areas = { 2: [1204, 240, 94, 110], 3: [570, 206, 780, 468], 4: [884, 526, 236, 128], 5: [602, 248, 258, 218], 6: [614, 288, 234, 164], 7: [880, 340, 330, 318] };
  let lastArea = 4, playing = '';
  const caps = Object.fromEntries($$('[data-key]').map(b => [b.dataset.key, b]));
  function play(k) {
    const [x, y, w, h] = areas[k === '1' ? lastArea : k];
    if ('4567'.includes(k)) lastArea = k;
    mini.classList.remove('recording', 'scrolling');
    Object.assign(pick.style, { left: (x - 560) / 8 + '%', top: (y - 200) / 4.8 + '%', width: w / 8 + '%', height: h / 4.8 + '%' });
    if (k === '7') mini.classList.add('recording');
    if (k === '6') { void mini.offsetWidth; mini.classList.add('scrolling'); }
    else if (k !== '7' && k !== '2') setTimeout(() => blink($('.flash', mini)), calm.matches ? 0 : 400);
    playing = k;
    told.textContent = live.did[k];
  }
  onLang.push(() => { if (playing) told.textContent = live.did[playing]; });
  const mods = $$('[data-mod]');
  Object.values(caps).forEach(b => b.addEventListener('click', () => {
    [...mods, b].forEach(m => m.classList.add('down'));
    setTimeout(() => [...mods, b].forEach(m => m.classList.remove('down')), 240);
    play(b.dataset.key);
  }));
  const inSight = el => { const r = el.getBoundingClientRect(); return r.bottom > innerHeight * .25 && r.top < innerHeight * .75; };
  const typing = () => document.activeElement === q;
  addEventListener('keydown', e => {
    mods.forEach(m => m.dataset.mod === e.key && m.classList.add('down'));
    const k = /^(?:Digit|Numpad)([1-7])$/.exec(e.code)?.[1];
    if (!k || typing() || e.metaKey || e.ctrlKey) return;
    caps[k].classList.add('down');
    if (!e.altKey || !e.shiftKey || e.repeat) return;
    if (k === '4' && inSight(hero) && scrollY < innerHeight * .4) { e.preventDefault(); mode(); }
    else if (inSight($('#keys'))) { e.preventDefault(); play(k); }
  });
  addEventListener('keyup', e => {
    mods.forEach(m => m.dataset.mod === e.key && m.classList.remove('down'));
    const k = /^(?:Digit|Numpad)([1-7])$/.exec(e.code)?.[1];
    if (k) caps[k].classList.remove('down');
  });
  addEventListener('blur', () => $$('.down').forEach(b => b.classList.remove('down')));

  // ---------- What this page has loaded ----------
  function net() {
    const urls = [location.href, ...performance.getEntriesByType('resource').map(r => r.name)].filter(u => /^https?:/.test(u));
    $('.count2').textContent = live.net(urls.length, urls.filter(u => new URL(u).host !== location.host).length);
  }
  onLang.push(net);

  // ---------- Go ----------
  const once = (el, f, amount) => new IntersectionObserver((list, o) => { if (list.some(i => i.isIntersecting)) { o.disconnect(); f(); } }, { threshold: amount }).observe(el);
  if (!calm.matches) { wipe(); once(desk, introEditor, .5); once($('.reel'), () => { if (view.scrollTop === 0) autoScroll(); }, .6); }
  once($('#privacy'), net, .1);
  speak('en');
  if (K.first !== 'en') K.load(K.first).then(() => speak(K.first), () => {}).then(() => root.classList.remove('waiting'));
  frame.enter();
  hint();
})();
