// Tells the shell what the page shows (floating buttons, composer, open drawer) so it can draw them natively, and
// passes taps, typing and the device's settings back. Anything it does not recognise keeps the page's own look.
globalThis.shell = (() => {
  const BARS = ['#chat .chd .back', '#chat .chd .dmtr', '#chat .dend', '#thr .chd .back', '#thr .chd .rth', '#thr .chd .dmtr', '#thr .dend'];
  // Buttons not named here show the page's own icon.
  const SYMBOL = { back: 'chevron.left', thback: 'chevron.left', threads: 'bubble.left.and.bubble.right.fill', chmore: 'ellipsis', dmend: 'arrow.down', pins: 'pin.fill', sortmenu: 'arrow.up.arrow.down', seltoggle: 'checkmark.circle', ctag: 'number', dmplus: 'plus', cmore: 'chevron.right' };
  const LOOSE = 'input,textarea:not([data-native]),select,canvas,video,pre,table,.art,.artp,.jnh,[contenteditable]';
  const root = document.documentElement, $ = id => document.getElementById(id);
  const ids = new WeakMap(), els = new Map(), pics = new Map(), last = new WeakMap();
  let live = new Set(), comp = null, drawer = null, dirty = true, refused = false, ready = 0;
  let next = 1, seq = 0, sent = '', until = 0, running = false, hushed = false, moving = false, seen = { bars: [], comp: null };

  const css = document.createElement('style');
  css.textContent = `
    :root:not(.sh-m) .sh-n{background:none!important;border-color:transparent!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important;-webkit-text-fill-color:transparent!important}
    :root:not(.sh-m) .sh-n *,:root:not(.sh-m) .sh-n::after{opacity:0!important}
    :root:not(.sh-m) .crow.sh-c{opacity:0!important}
    .crow.sh-c{height:var(--sh-ch,46px)}
    .cbx:has(>.tray.on) .crow.sh-c{margin-top:8px}
    .cbx:has(>.sh-c)::before,.cbx:has(>.sh-c)::after{bottom:calc(var(--sh-ch,46px) + 8px)!important}
    .sh-s #sheet,.sh-s #sheet *{opacity:0!important;pointer-events:none!important}
    :root:not(.sh-hc) #app>:is(#chat,#thr){top:0;--st:env(safe-area-inset-top,0px)}
    :root:not(.sh-flat) #app .dt .chd::before{background:linear-gradient(#0d0d0df5 calc(env(safe-area-inset-top,0px) - 16px),#0d0d0d80 calc(env(safe-area-inset-top,0px) + 20px),transparent)}
    :root:not(.sh-flat) #app .dt .cmp:has(.sh-c)::before{background:linear-gradient(transparent,#0d0d0d59)}
    .sh-flat #app .dt .chd :is(.back,.dmtr,.clav,.rth,.dth),.sh-flat .dend,.sh-flat .vwg{background:#1c1c1c;backdrop-filter:none;-webkit-backdrop-filter:none}
    :root.sh-hc{--mu:#d9d7cf;--fa:#b8b5ac;--dmr:1px solid #ffffff80}`;
  root.append(css);
  // The page leaves the keyboard under its drawers to `under`.
  root.dataset.shell = '';

  const post = m => webkit.messageHandlers.shell.postMessage(JSON.stringify(m));
  const ref = el => {
    if (!ids.has(el)) { ids.set(el, next); els.set(next++, new WeakRef(el)); }
    return ids.get(el);
  };
  // Setting a class again counts as a change, which would wake the observer for ever.
  const flag = (el, c, on) => {
    if (el.classList.contains(c) !== on) { el.classList.toggle(c, on); el.ariaHidden = on ? 'true' : null; }
  };
  const words = n => n?.textContent.replace(/\s+/g, ' ').trim() || '';
  const board = (w, h) => Object.assign(document.createElement('canvas'), { width: w, height: h }).getContext('2d', { willReadFrequently: true });
  const dot = board(1, 1);
  const rgba = c => {
    dot.clearRect(0, 0, 1, 1);
    dot.fillStyle = c;
    dot.fillRect(0, 0, 1, 1);
    return [...dot.getImageData(0, 0, 1, 1).data].map(v => v / 255);
  };

  // The page's icon or avatar as a picture, sent once and then named by its key. Empty until it is drawn.
  const pic = el => {
    const img = el.matches('img') ? el : el.querySelector('img'), svg = !img && (el.matches('svg') ? el : el.querySelector('svg'));
    const text = img || svg ? '' : words(el), box = getComputedStyle(el), color = getComputedStyle(svg || el).color;
    if (!img && !svg && !text) return '';
    // A color on its way to another would be drawn once per frame.
    if ((el.closest('button') || el).getAnimations().some(a => a instanceof CSSTransition)) return last.get(el) || '';
    const src = img ? img.src : svg ? svg.outerHTML : text, back = svg ? '' : box.backgroundColor, name = src + color + back;
    if (pics.has(name)) { last.set(el, pics.get(name)); return pics.get(name); }
    pics.set(name, '');
    const key = 'p' + pics.size, c = board(96, 96), done = () => {
      pics.set(name, key);
      post({ pics: { [key]: c.canvas.toDataURL().split(',')[1] } });
      dirty = true;
      wake();
    };
    if (back) {
      const r = parseFloat(box.borderRadius) || 0;
      c.beginPath();
      c.roundRect(0, 0, 96, 96, Math.min(48, box.borderRadius.includes('%') ? r * .96 : r * 96 / (el.offsetWidth || 96)));
      c.clip();
      c.fillStyle = back;
      c.fillRect(0, 0, 96, 96);
    }
    if (text) {
      Object.assign(c, { fillStyle: color, textAlign: 'center', textBaseline: 'middle', font: `600 ${text.length > 1 ? 38 : 46}px ${box.fontFamily}` });
      c.fillText(text, 48, 51);
      done();
      return pics.get(name);
    }
    const im = new Image();
    im.onload = () => {
      const s = 96 / Math.min(im.width, im.height), w = im.width * s, h = im.height * s;
      c.drawImage(im, 48 - w / 2, 48 - h / 2, w, h);
      done();
    };
    if (img) im.src = src;
    else {
      const copy = svg.cloneNode(true);
      copy.setAttribute('width', 96);
      copy.setAttribute('height', 96);
      copy.style.color = color;
      im.src = 'data:image/svg+xml,' + encodeURIComponent(new XMLSerializer().serializeToString(copy));
    }
    return '';
  };

  const item = b => {
    const act = b.dataset.act || b.id, symbol = SYMBOL[act] || '';
    const app = act === 'target', faces = app ? [b] : [...b.querySelectorAll('.av,.mini')], icon = faces.length ? faces : [...b.querySelectorAll('svg')].slice(0, 1);
    const text = app ? '' : [...b.childNodes].filter(n => n.nodeType === 3 || n.matches?.('span:not(.av,.mini)')).map(words).join(' ').trim();
    const shown = symbol ? [] : icon.map(pic);
    if (!symbol && !(text && !icon.length) && !(shown.length && shown.every(Boolean))) return null;
    return { id: ref(b), act, symbol, text, pics: shown, label: b.ariaLabel || text, badge: b.querySelector('.badge')?.textContent || b.dataset.n || '', on: b.ariaPressed === 'true' || b.classList.contains('on') };
  };

  // Anything drawn above an element, such as a sheet, hands it back to the page so it is covered properly.
  const open = (el, r) => {
    const clamp = (v, max) => Math.min(max - 1, Math.max(0, v));
    if (!r.width || r.right < 1 || r.x > innerWidth - 1 || r.bottom < 1) return false;
    const top = document.elementFromPoint(clamp(r.x + r.width / 2, innerWidth), clamp(r.y + r.height / 2, innerHeight));
    return !!top && el.contains(top);
  };

  const readBars = () => {
    const out = [], seen = new Set();
    for (const id of BARS) {
      const el = document.querySelector(id), r = el?.getBoundingClientRect();
      if (!r || !open(el, r)) continue;
      const items = (el.matches('button') ? [el] : [...el.querySelectorAll('button')].filter(b => b.offsetWidth)).map(item);
      if (!items.length || !items.every(Boolean)) continue;
      seen.add(el);
      out.push({ id, x: r.x, y: r.y, w: r.width, h: r.height, items });
      flag(el, 'sh-n', true);
    }
    for (const el of live) if (!seen.has(el)) flag(el, 'sh-n', false);
    live = seen;
    return out;
  };

  const readComp = () => {
    let out = null;
    comp = null;
    for (const f of document.querySelectorAll('.dt .cmp')) {
      const crow = f.querySelector('.crow'), ta = crow?.querySelector('textarea'), send = crow?.querySelector('.send'), r = crow?.getBoundingClientRect();
      const shut = f.classList.contains('col');
      const list = s => [...crow.querySelectorAll(s)].filter(b => b.offsetParent && getComputedStyle(b).visibility !== 'hidden').map(item).filter(Boolean);
      const go = ta && send && open(f, r) && item(send);
      if (crow) flag(crow, 'sh-c', !!go);
      if (!go) continue;
      comp = { f, ta };
      out = {
        id: f.id, x: r.x, w: r.width, seq, text: ta.value, hint: ta.placeholder,
        lead: list(shut ? '.more,#dtabs button' : '.tools button,#dtabs button'), inner: list('.dmp'), trail: list('.ci'),
        send: go, go: send.classList.contains('go') && send.ariaDisabled !== 'true',
      };
      if (document.activeElement === ta) hand(ta);
    }
    return out;
  };

  // A drawing takes its colours and widths from the page's stylesheet, so they are written onto the copy. The key is
  // handed out at once and the picture follows, keeping its place in the drawer.
  const art = svg => {
    const name = 'art' + svg.outerHTML;
    if (pics.has(name)) return pics.get(name);
    const key = 'p' + (pics.size + 1), copy = svg.cloneNode(true), from = svg.querySelectorAll('*'), box = svg.viewBox.baseVal;
    pics.set(name, key);
    copy.querySelectorAll('*').forEach((n, i) => {
      const s = getComputedStyle(from[i]);
      for (const p of ['fill', 'stroke', 'stroke-width', 'stroke-linecap', 'stroke-linejoin']) n.setAttribute(p, s.getPropertyValue(p));
    });
    copy.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    copy.setAttribute('width', box.width * 3);
    copy.setAttribute('height', box.height * 3);
    const im = new Image(), c = board(box.width * 3, box.height * 3);
    im.onload = () => {
      c.drawImage(im, 0, 0);
      post({ pics: { [key]: c.canvas.toDataURL().split(',')[1] } });
    };
    im.src = 'data:image/svg+xml,' + encodeURIComponent(new XMLSerializer().serializeToString(copy));
    return key;
  };

  const mark = svg => svg && (svg.innerHTML.includes('M20 6 9 17') ? 'check' : svg.innerHTML.includes('m9 18 6-6') ? 'more' : '');
  const row = b => {
    const kids = [...b.children], lab = kids.find(k => k.matches('span:not(.av,.mini,.thi,.lv)'));
    if (!lab) return null;
    const small = lab.querySelector('small'), at = kids.indexOf(lab), tail = kids.slice(at + 1), tog = b.querySelector('.tog');
    const seg = [...b.querySelectorAll('.seg button')], own = [...lab.childNodes].filter(n => n !== small).map(n => n.textContent).join('');
    const icons = [...kids.slice(0, at), ...lab.querySelectorAll(':scope>svg')];
    return {
      id: ref(b), tap: b.matches('button,a'), text: own.replace(/\s+/g, ' ').trim(), sub: words(small), pics: icons.map(pic).filter(Boolean),
      value: tail.filter(k => !k.matches('svg,.tog,.seg')).map(words).join(' ').trim(),
      end: tog ? (tog.classList.contains('on') ? 'on' : 'off') : tail.map(mark).find(Boolean) || (b.ariaPressed === 'true' ? 'check' : ''),
      bad: b.classList.contains('bad'), off: !!b.disabled,
      seg: seg.map(s => ({ id: ref(s), text: words(s), label: s.ariaLabel || words(s), on: s.classList.contains('on') })),
      tint: seg.length ? rgba(getComputedStyle(b.querySelector('svg') || b).color) : null,
    };
  };
  const chip = b => ({ id: ref(b), text: words(b.querySelector('span,small') || b), pics: [...b.querySelectorAll('svg')].slice(0, 1).map(pic).filter(Boolean), on: b.classList.contains('on') || b.ariaPressed === 'true', tint: null });
  // The drawer as a list of plain blocks, or null when any part of it is something the shell cannot show faithfully.
  const read = (box, out = []) => {
    const add = (kind, x) => out.push({ kind, text: '', sub: '', back: 0, pics: [], rows: [], chips: [], ...x });
    for (const n of box.childNodes) {
      if (n.nodeType === 3 && n.data.trim()) return null;
      if (n.nodeType !== 1 || n.hidden) continue;
      const btns = [...n.querySelectorAll('button,a')], kids = [...n.children];
      if (!words(n) && !btns.length && !n.matches('[data-native]') && !n.querySelector('svg,img')) continue;
      if (n.matches('.lbl') && !btns.length) {
        const end = n.matches('.lim') ? n.lastElementChild : null;
        add('label', { text: words(end ? n.firstChild : n), sub: words(end) });
      } else if (n.matches('[data-native]')) add('field', { id: ref(n), text: n.value, sub: n.placeholder, max: n.maxLength });
      else if (n.matches('.aih') && btns.length === 1) add('head', { text: words(n.firstChild), chips: [{ ...chip(btns[0]), on: !btns[0].disabled }] });
      else if (n.matches('.hb,.shd')) {
        const back = btns.find(b => b.ariaLabel === 'Back'), av = n.querySelector('.av');
        if (btns.length > (back ? 1 : 0)) return null;
        add('head', { text: words(n.querySelector('b') || n), sub: words(n.querySelector('small')), back: back ? ref(back) : 0, pics: av ? [pic(av)].filter(Boolean) : [] });
      } else if (n.matches('.sgt')) {
        // One suggestion of the deck: its drawing and words, then whatever answers it.
        const card = n.querySelector(':scope>.sgc');
        if (!card) { if (!read(n, out)) return null; continue; }
        const face = card.querySelector('.sgf.on>.sgw'), svg = face?.querySelector('svg'), foot = card.querySelector(':scope>.sgz');
        if (!svg || !foot) return null;
        const line = [...face.querySelector(':scope>span:last-child').children], at = line.findIndex(x => x.matches('strong'));
        // A merge that names its two ideas is three drawings: the joining one first, then a bulb for each name.
        const two = face.querySelector('.sgmg'), pics = two ? [two.querySelector('.sg-join'), ...two.querySelectorAll('.sg-one')] : [svg];
        add('sugg', {
          id: ref(face), pics: pics.map(art), pair: two ? [...two.querySelectorAll('em')].map(words) : null, top: words(line[0]), text: words(line[at]), sub: words(line[at < 0 ? 1 : at + 1]),
          count: words(card.querySelector('.sgn span')), chips: [...card.querySelectorAll('.sgn button')].map(b => ({ ...chip(b), pics: [], on: !b.disabled })),
        });
        if (!read(foot, out)) return null;
      } else if (n.matches('.sga,.sgq')) add('link', { chips: [{ ...chip(n), pics: [], text: [...n.children].map(words).filter(Boolean).join(' · ') || words(n) }] });
      else if (n.matches('.empty') && n.closest('#sgp')) {
        const btn = btns.length === 1 && btns[0], svg = n.querySelector('svg.art');
        if (!svg) return null;
        add('sugg', { pics: [art(svg)],sub: [...n.childNodes].filter(x => x.nodeType === 3).map(words).join(' ').trim() || words(n.querySelector('p')), chips: [] });
        if (btn) add('link', { chips: [{ ...chip(btn), text: words(btn) }] });
      } else if (n.matches('.grp')) {
        for (const k of kids) {
          if (k.matches('.types,.tq')) {
            if (k.matches('.types')) add('chips', { chips: [...k.querySelectorAll('button')].map(chip) });
            else if (out.at(-1)?.tiles === n) out.at(-1).chips.push(chip(k));
            else { add('chips', { chips: [chip(k)] }); Object.defineProperty(out.at(-1), 'tiles', { value: n }); }
            continue;
          }
          const r = k.matches('.row,.rr') && (k.matches('button,a') || k.matches('.rr') && !k.querySelector('button:not(.seg button),a')) && row(k);
          if (!r) return null;
          if (k === kids[0] || out.at(-1)?.kind !== 'rows') add('rows');
          out.at(-1).rows.push(r);
        }
      } else if (n.matches('.types,.seg4') && kids.every(k => k.matches('button,i'))) add('chips', { chips: btns.map(chip) });
      else if (n.matches('.quote') || n.matches('.note') && !btns.length) add(n.matches('.quote') ? 'quote' : 'note', { text: n.innerText.trim() });
      else if (n.matches('.btns,.sgb') && kids.every(k => k.matches('button') && !k.disabled)) add('buttons', { chips: btns.map(b => ({ ...chip(b), text: words(b), tint: b.matches('.pri') || b.style.background ? rgba(getComputedStyle(b).backgroundColor) : null })) });
      else if (!n.matches('.holdm,.kp,.sgz,#sgp') || !read(n, out)) return null;
    }
    return out;
  };
  const readDrawer = () => {
    const s = $('sheet'), body = $('pbody'), on = !!body && s.classList.contains('on') && !s.classList.contains('at');
    if (!on) refused = false;
    // The Suggestions sheet's drawings go across as pictures, so art does not send it back to the page.
    if (dirty) drawer = on && !refused && ![...body.querySelectorAll(LOOSE)].some(e => !e.closest('#sgp')) ? read(body) : null;
    if (!drawer?.length) drawer = null;
    dirty = false;
    // A closed drawer stays covered until the page's own has left, or that one slides out a second time.
    if (drawer || on) root.classList.toggle('sh-s', !!drawer);
    else if (getComputedStyle(s).visibility === 'hidden') root.classList.remove('sh-s');
    return drawer;
  };

  const slides = el => !!el && (!!el.style.transform || el.getAnimations().some(a => a.transitionProperty === 'transform'));
  // Where to come back to if the system throws the page away.
  const place = () => {
    const on = $('app')?.classList.contains('chat') ? document.querySelector('#side .ch.on')?.dataset : null;
    return { app: document.querySelector('#rail .sel')?.dataset.a || '', act: on?.act || '', ch: on?.c || '' };
  };
  // A page on its way in or out carries its own buttons: glass is placed from here a moment late and would trail behind.
  const scan = () => {
    const was = moving, sheet = readDrawer();
    moving = slides($('chat')) || slides($('thr'));
    if (moving) {
      if (!was) { root.classList.add('sh-m'); if (comp) post({ focus: false }); }
    } else {
      // The page's buttons stay until the glass is back.
      if (was) setTimeout(() => { if (!moving) root.classList.remove('sh-m'); }, 50);
      seen = { bars: readBars(), comp: readComp() };
    }
    const s = { state: { sheet, ...seen, moving, ready: ready === 2, place: place() } };
    if (!ready && $('side')?.childElementCount) {
      ready = 1;
      // Two frames later the page is really on the screen.
      requestAnimationFrame(() => requestAnimationFrame(() => { ready = 2; wake(); }));
    }
    const j = JSON.stringify(s);
    if (j !== sent) { sent = j; post(s); }
  };
  const loop = () => {
    scan();
    if (moving || performance.now() < until) requestAnimationFrame(loop); else running = false;
  };
  const wake = () => {
    until = performance.now() + 600;
    if (!running) { running = true; requestAnimationFrame(loop); }
  };

  // The page focuses its own field for replies, tags and the like. The native one takes over before the page reacts.
  const hand = ta => {
    hushed = true;
    ta.blur();
    hushed = false;
    post({ focus: true });
  };
  addEventListener('focusin', e => { if (comp && e.target === comp.ta) { e.stopImmediatePropagation(); hand(comp.ta); } }, true);
  for (const t of ['blur', 'focusout']) addEventListener(t, e => { if (hushed) e.stopImmediatePropagation(); }, true);
  addEventListener('pointerup', e => { if (comp && !e.target.closest?.('.cmp,[data-keep]')) post({ focus: false }); }, true);

  // A drawer's field is native too once the drawer is, so the page's own must not raise a second keyboard.
  addEventListener('focusin', e => {
    if (!e.target.matches?.('[data-native]')) return;
    dirty = true;
    if (!readDrawer()) return;
    e.stopImmediatePropagation();
    hushed = true;
    e.target.blur();
    hushed = false;
  }, true);

  // The page forgets a swipe when a second finger lands and leaves itself half way across, so the swipe is called off first.
  addEventListener('touchstart', e => {
    if (moving && e.touches.length > 1) for (const id of ['chat', 'thr']) $(id)?.dispatchEvent(new Event('touchcancel'));
  }, { capture: true, passive: true });

  // The page's taps are played by the phone, so it skips its browser tricks. detail is the strength in ms.
  addEventListener('buzz', e => { e.preventDefault(); post({ buzz: e.detail || 10 }); });

  // The page makes room for the keyboard, and its messages slide with it.
  const lift = k => {
    const l = document.querySelector($('app')?.classList.contains('thr') ? '#tmsgs' : '#msgs');
    if (!l || k === (parseFloat(root.style.getPropertyValue('--kb')) || 0)) return;
    const h = l.clientHeight, t = l.scrollTop;
    root.style.setProperty('--kb', k + 'px');
    root.classList.toggle('kb', k > 0);
    l.scrollTop = t + h - l.clientHeight;
    if (!matchMedia('(prefers-reduced-motion:reduce)').matches) l.animate([{ transform: `translateY(${l.scrollTop - t}px)` }, { transform: 'none' }], { duration: 300, easing: 'cubic-bezier(.2,.8,.2,1)' });
  };

  addEventListener('DOMContentLoaded', () => {
    // Runs before the next paint, so a drawer never flashes in the page's own look first.
    new MutationObserver(() => { dirty = true; scan(); wake(); }).observe(document.body, { subtree: true, childList: true, characterData: true, attributeFilter: ['class', 'style', 'hidden', 'disabled', 'aria-disabled', 'aria-pressed', 'placeholder', 'data-n'] });
    addEventListener('transitionend', () => { dirty = true; }, { capture: true, passive: true });
    for (const t of ['transitionrun', 'transitionend', 'animationend', 'pointerdown', 'pointerup', 'resize']) addEventListener(t, wake, { capture: true, passive: true });
    wake();
  });

  return {
    go: p => {
      const find = (list, f) => [...document.querySelectorAll(list)].find(b => f(b.dataset)), app = find('#rail [data-act="app"]', d => d.a === p.app);
      if (app && !app.matches('.sel')) app.click();
      if (p.act) requestAnimationFrame(() => find('#side .ch', d => d.act === p.act && (d.c || '') === p.ch)?.click());
    },
    tap: id => { const el = els.get(id)?.deref(); if (el?.isConnected) el.click(); wake(); },
    type: (n, text) => {
      seq = n;
      if (!comp) return;
      comp.ta.value = text;
      comp.ta.setSelectionRange(text.length, text.length);
      comp.ta.dispatchEvent(new Event('input', { bubbles: true }));
      wake();
    },
    write: (id, text) => {
      const el = els.get(id)?.deref();
      if (!el?.isConnected) return;
      el.value = text;
      el.dispatchEvent(new Event('input', { bubbles: true }));
      wake();
    },
    blur: () => comp?.ta.dispatchEvent(new FocusEvent('blur')),
    lift,
    // A drawer with its own field rides above the keyboard. The composer is native and lifts itself.
    under: h => {
      const s = $('sheet'), on = h > 0 && s.classList.contains('on') && !root.classList.contains('sh-s');
      s.style.paddingBottom = on ? h + 'px' : '';
      if (on) scrollTo(0, 0);
    },
    height: h => root.style.setProperty('--sh-ch', h + 'px'),
    close: () => {
      const s = $('sheet');
      s.click();
      // A drawer that will not close goes back to the page rather than staying hidden.
      refused = s.classList.contains('on');
      dirty = true;
      wake();
    },
    prefs: (flat, contrast) => {
      root.classList.toggle('sh-flat', flat);
      root.classList.toggle('sh-hc', contrast);
    },
  };
})();
