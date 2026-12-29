// Tells the shell what the page shows (floating buttons, composer, open drawer) so it can draw them natively, and
// passes taps, typing and the device's settings back. Anything it does not recognise keeps the page's own look.
// A web deploy ships this file to installed apps, older ones too: check `SHELL` before relying on anything newer than 1.
globalThis.shell = (() => {
  // The page's sliding layers and the buttons on each. Each gets a marker, which WebKit backs with a real scroll view: the
  // shell puts its glass in there, so the page's own swipes, slides and scrolling carry it.
  const LAYERS = { side: ['.srow .sq'], chat: ['.chd .back', '.chd .dmtr', '.dend'], thr: ['.chd .back', '.chd .rth', '.chd .dmtr', '.dend'] };
  // Bigger surfaces the page keeps drawing itself, with the shell's glass behind them: a drawer it cannot rebuild, the
  // profile bar and the select bar. The number is the corner radius. Needs shell 2.
  const PLATES = globalThis.SHELL >= 2 ? { panel: 18, me: 14, selbar: 0 } : {};
  // Before that, only the select bar's own two buttons can be glass.
  if (!(globalThis.SHELL >= 2)) LAYERS.chat.push('.selh .ib', '.selall');
  // How the shell tells the markers apart. The same numbers are in Page.swift.
  const WIDE = { side: 20011, chat: 20012, thr: 20013, panel: 20021, me: 20022, selbar: 20023 };
  // Buttons not named here show the page's own icon.
  const SYMBOL = { back: 'chevron.left', thback: 'chevron.left', threads: 'bubble.left.and.bubble.right.fill', chmore: 'ellipsis', dmend: 'arrow.down', pins: 'pin.fill', sortmenu: 'arrow.up.arrow.down', compose: 'plus', seltoggle: 'checkmark.circle', ctag: 'number', dmplus: 'plus', cmore: 'chevron.right' };
  const LOOSE = 'input:not([data-native]),textarea:not([data-native]),select,canvas,video,pre,table,.art,.artp,.jnh,[contenteditable]';
  const root = document.documentElement, $ = id => document.getElementById(id);
  const ids = new WeakMap(), els = new Map(), pics = new Map(), last = new WeakMap();
  const markers = {}, hosted = new Set(), seqs = {};
  let live = new Set(), comps = {}, front = '', drawer = null, dirty = true, refused = false, ready = 0;
  let next = 1, drawn = 0, sent = '', until = 0, running = false, hushed = false, onGlass = false, tapped = -1e3, clicked = -1e3;

  const css = document.createElement('style');
  css.textContent = `
    #side{position:relative}
    .sh-l{position:absolute;inset:0;z-index:5;overflow:scroll;pointer-events:none}
    .sh-l>i{display:block;height:1px}
    .sh-n{background:none!important;border-color:transparent!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important;-webkit-text-fill-color:transparent!important}
    .sh-n *,.sh-n::after{opacity:0!important}
    #selbar{position:relative;z-index:1}
    .selh .selall{height:36px;padding:0 14px}
    .sh-p{position:absolute;inset:0;z-index:-1;overflow:scroll;pointer-events:none}
    .sh-p>i{display:block;height:1px}
    .sh-g{background:transparent!important;border-color:transparent!important}
    #panel.sh-g::after{content:none}
    .crow.sh-c{opacity:0!important;height:var(--sh-ch,46px)}
    .cbx:has(>.tray.on) .crow.sh-c{margin-top:8px}
    .cbx:has(>.sh-c)::before,.cbx:has(>.sh-c)::after{bottom:calc(var(--sh-ch,46px) + 8px)!important}
    .sh-s #sheet,.sh-s #sheet *{opacity:0!important;pointer-events:none!important}
    :root.sh-k #app{height:100%}
    :root.sh-k #app>:is(#chat,#thr){padding-bottom:var(--kb)}
    :root.sh-k #app .dt .cmp{bottom:var(--kb)}
    :root:not(.sh-hc) #app>:is(#chat,#thr){top:0;--st:env(safe-area-inset-top,0px)}
    :root:not(.sh-flat) #app .dt .chd::before{background:linear-gradient(#0d0d0df5 calc(env(safe-area-inset-top,0px) - 16px),#0d0d0d80 calc(env(safe-area-inset-top,0px) + 20px),transparent)}
    :root:not(.sh-flat) #app .dt .cmp:has(.sh-c)::before{background:linear-gradient(transparent,#0d0d0d59)}
    .sh-flat #app .dt .chd :is(.back,.dmtr,.clav,.rth,.dth),.sh-flat .dend,.sh-flat .vwg{background:#1c1c1c;backdrop-filter:none;-webkit-backdrop-filter:none}
    :root.sh-hc{--mu:#d9d7cf;--fa:#b8b5ac;--dmr:1px solid #ffffff80}`;
  root.append(css);
  // The page leaves the keyboard under its drawers to `under`, and asks this app for Google and Apple sign-in.
  root.dataset.shell = 'auth';

  const post = m => webkit.messageHandlers.shell.postMessage(JSON.stringify(m));
  const ref = el => {
    if (!ids.has(el)) { ids.set(el, next); els.set(next++, new WeakRef(el)); }
    return ids.get(el);
  };
  // Setting a class again counts as a change, which would wake the observer for ever.
  const flag = (el, c, on) => { if (el.classList.contains(c) !== on) el.classList.toggle(c, on); };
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
      drawn++;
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

  // A button whose drawer is only a short list carries its rows in data-menu, for the shell to show as a menu growing out
  // of the button. They are kept in the page, unseen, so that picking one taps a real row.
  const menus = {};
  const menu = b => {
    const html = b.dataset.menu, act = b.dataset.act;
    if (!html) return null;
    let m = menus[act];
    if (m?.html !== html) {
      m?.box.remove();
      const box = document.createElement('div');
      box.style.cssText = 'position:fixed;left:-9999px;top:0;width:360px;visibility:hidden';
      box.innerHTML = html;
      root.append(box);
      m = menus[act] = { html, box };
    }
    // Read again once more of its icons are drawn.
    if (m.drawn !== drawn) { m.drawn = drawn; m.blocks = read(m.box); }
    return m.blocks;
  };

  const item = b => {
    const act = b.dataset.act || b.id, symbol = act === 'seltoggle' && b.closest('.selh') ? 'xmark' : SYMBOL[act] || '';
    const app = act === 'target', faces = app ? [b] : [...b.querySelectorAll('.av,.mini')], icon = faces.length ? faces : [...b.querySelectorAll('svg')].slice(0, 1);
    const text = app ? '' : [...b.childNodes].filter(n => n.nodeType === 3 || n.matches?.('span:not(.av,.mini)')).map(words).join(' ').trim();
    const shown = symbol ? [] : icon.map(pic);
    if (!symbol && !(text && !icon.length) && !(shown.length && shown.every(Boolean))) return null;
    return { id: ref(b), symbol, text, pics: shown, badge: b.querySelector('.badge')?.textContent || b.dataset.n || '', on: b.ariaPressed === 'true' || b.classList.contains('on'), menu: menu(b) };
  };

  // The marker of a layer. The list's covers only its button, with room around it for the glass to swell, and scrolls along.
  const marker = (id, on) => {
    const plus = id === 'side' && on.querySelector(LAYERS.side[0]);
    let m = markers[id];
    if (!m?.isConnected) {
      if (id === 'side' && !plus?.offsetWidth) return null;
      m = markers[id] = document.createElement('div');
      m.className = 'sh-l';
      m.ariaHidden = 'true';
      m.append(document.createElement('i'));
      m.firstChild.style.width = WIDE[id] + 'px';
      on.append(m);
    }
    if (plus?.offsetWidth) {
      let x = -12, y = -12;
      for (let e = plus; e && e !== on; e = e.offsetParent) { x += e.offsetLeft; y += e.offsetTop; }
      const at = `inset:${y}px auto auto ${x}px;width:${plus.offsetWidth + 24}px;height:${plus.offsetHeight + 24}px`;
      if (m.dataset.at !== at) { m.dataset.at = at; m.style.cssText = at; }
    }
    return m;
  };

  // True when the glass can be touched. False when another layer or a sheet covers it, or it is off the screen: it stays
  // glass there. Null when its own layer needs the spot, and the page gets it back.
  const shown = (el, on) => {
    const r = el.getBoundingClientRect();
    if (!r.width || getComputedStyle(el).pointerEvents === 'none') return null;
    const top = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2);
    return !!top && on.contains(top) && (el.contains(top) || null);
  };
  // Measured from the marker, so a layer on the move reads the same as one at rest.
  const near = v => Math.round(v * 10) / 10;

  const readBars = (id, on, o, seen) => {
    const out = [];
    for (const s of LAYERS[id]) {
      const el = on.querySelector(s), live = el ? shown(el, on) : null;
      if (live === null) continue;
      const items = (el.matches('button') ? [el] : [...el.querySelectorAll('button')].filter(b => b.offsetWidth)).map(item);
      if (!items.length || !items.every(Boolean)) continue;
      const r = el.getBoundingClientRect(), w = el.offsetWidth, h = el.offsetHeight;
      out.push({ id: s, x: near(r.x + (r.width - w) / 2 - o.x), y: near(r.y + (r.height - h) / 2 - o.y), w, h, live, items });
      if (!hosted.has(id)) continue;
      seen.add(el);
      flag(el, 'sh-n', true);
    }
    return out;
  };

  const readComp = (id, on, o) => {
    const f = on.matches('.dt') && on.querySelector('.cmp'), crow = f && f.querySelector('.crow');
    const ta = crow?.querySelector('textarea'), send = crow?.querySelector('.send'), shut = f && f.classList.contains('col');
    const list = s => [...crow.querySelectorAll(s)].filter(b => b.offsetParent && getComputedStyle(b).visibility !== 'hidden').map(item).filter(Boolean);
    const live = ta && send ? shown(f, on) : null, go = live !== null && item(send);
    if (crow) flag(crow, 'sh-c', !!go && hosted.has(id));
    if (!go) return null;
    if (hosted.has(id)) {
      comps[id] = ta;
      if (document.activeElement === ta) hand(id);
    }
    const r = crow.getBoundingClientRect();
    return {
      x: near(r.x - o.x), w: crow.offsetWidth, live, seq: seqs[id] || 0, text: ta.value, hint: ta.placeholder,
      lead: list(shut ? '.more,#dtabs button' : '.tools button,#dtabs button'), inner: list('.dmp'), trail: list('.ci'),
      send: go, go: send.classList.contains('go') && send.ariaDisabled !== 'true',
    };
  };

  const readLayers = () => {
    const out = [], seen = new Set();
    comps = {};
    for (const id in LAYERS) {
      const on = $(id), m = on && marker(id, on);
      if (!m) continue;
      const o = m.getBoundingClientRect();
      out.push({ id, bars: readBars(id, on, o, seen), comp: id === 'side' ? null : readComp(id, on, o) });
    }
    for (const el of live) if (!seen.has(el)) flag(el, 'sh-n', false);
    live = seen;
    readPlates(out);
    return out;
  };

  // A marker behind the content of a surface, which has to be its own stacking context. The page's own background goes
  // once the shell's glass is there.
  const readPlates = out => {
    for (const id in PLATES) {
      const el = $(id), on = !!el?.offsetWidth && (id !== 'panel' || $('sheet').classList.contains('on') && !root.classList.contains('sh-s'));
      if (!on) { if (el) flag(el, 'sh-g', false); continue; }
      let m = markers[id];
      if (!m || m.parentNode !== el) {
        m?.remove();
        m = markers[id] = document.createElement('div');
        m.className = 'sh-p';
        m.ariaHidden = 'true';
        m.append(document.createElement('i'));
        m.firstChild.style.width = WIDE[id] + 'px';
        el.append(m);
        hosted.delete(id);
      }
      const r = PLATES[id];
      // A drawer runs on past the bottom, so only its top corners are round.
      out.push({ id, bars: [{ id: 'plate', x: 0, y: 0, w: el.offsetWidth, h: el.offsetHeight + (id === 'panel' ? r : 0), r, live: false, items: [] }], comp: null });
      flag(el, 'sh-g', hosted.has(id));
    }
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
      } else if (n.matches('[data-native]')) add('field', { id: ref(n), text: n.value, sub: n.placeholder, max: n.maxLength, line: n.matches('input') });
      else if (n.id === 'qbox') quests(n, add);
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
      // A drawer's footer keeps its disabled button, faded: Save waits for typing, which must not swap the whole drawer.
      else if (n.matches('.btns,.sgb') && kids.every(k => k.matches('button') && (!k.disabled || n.closest('.agft')))) add('buttons', { chips: btns.map(b => {
        const tint = b.matches('.pri') || b.style.background ? rgba(getComputedStyle(b).backgroundColor) : null;
        if (tint && b.disabled) tint[3] *= .45;
        return { ...chip(b), text: words(b), tint };
      }) });
      else if (!n.matches('.holdm,.kp,.sgz,#sgp,.agft') || !read(n, out)) return null;
    }
    return out;
  };
  // Daily quests: the chest, its title, then a row for each quest with its drawing and count.
  const quests = (box, add) => {
    const chest = box.querySelector('.g-chest svg'), open = box.querySelector('.g-chest button'), claim = box.querySelector(':scope>.btn');
    if (chest) add('sugg', { id: open ? ref(open) : null, pics: [art(chest)] });
    add('head', { text: words(box.querySelector('h2')) });
    add('rows', { rows: [...box.querySelectorAll('.g-toks button')].map(b => ({
      id: ref(b), tap: !b.disabled, text: words(b.querySelector('b')), sub: '', pics: [art(b.querySelector('svg.art'))], value: words(b.querySelector('small')),
      end: b.disabled ? 'check' : '', bad: false, off: false, seg: [], tint: null,
    })) });
    if (claim) add('buttons', { chips: [{ ...chip(claim), text: words(claim), tint: rgba(getComputedStyle(claim).backgroundColor) }] });
    add('note', { text: words(box.querySelector('.note')) });
  };
  const readDrawer = () => {
    const s = $('sheet'), body = $('pbody'), on = !!body && s.classList.contains('on') && !s.classList.contains('at');
    if (!on) refused = false;
    // A drawer that only asks for a name is typed into natively too.
    if (on) for (const e of body.querySelectorAll('input.field:not([type]):not([readonly]):not([data-native])')) e.dataset.native = '';
    // The drawings of Suggestions and Daily quests go across as pictures, so art does not send them back to the page.
    if (dirty) drawer = on && !refused && ![...body.querySelectorAll(LOOSE)].some(e => !e.closest('#sgp,#qbox')) ? read(body) : null;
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
  const scan = () => {
    const app = $('app')?.classList, now = app?.contains('thr') ? 'thr' : app?.contains('chat') ? 'chat' : '';
    // The keyboard goes with the chat it was typing in.
    if (now !== front) { if (comps[front]) post({ focus: { id: front, on: false } }); front = now; }
    const s = { state: { sheet: readDrawer(), layers: readLayers(), ready: ready === 2, place: place() } };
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
    if (performance.now() < until) requestAnimationFrame(loop); else running = false;
  };
  const wake = () => {
    until = performance.now() + 600;
    if (!running) { running = true; requestAnimationFrame(loop); }
  };

  // The page focuses its own field for replies, tags and the like. The native one takes over before the page reacts.
  const hand = id => {
    hushed = true;
    comps[id].blur();
    hushed = false;
    post({ focus: { id, on: true } });
  };
  addEventListener('focusin', e => {
    const id = Object.keys(comps).find(id => comps[id] === e.target);
    if (id) { e.stopImmediatePropagation(); hand(id); }
  }, true);
  for (const t of ['blur', 'focusout']) addEventListener(t, e => { if (hushed) e.stopImmediatePropagation(); }, true);
  addEventListener('pointerup', e => { if (comps[front] && !e.target.closest?.('.cmp,[data-keep]')) post({ focus: { id: front, on: false } }); }, true);

  // The page can feel a tap on the glass as well as the shell, and only the first of the two counts.
  addEventListener('pointerdown', e => { onGlass = !!e.target.closest?.('.sh-n,.sh-c'); }, true);
  addEventListener('mousedown', e => { if (e.isTrusted && e.target.closest?.('.sh-c')) e.preventDefault(); }, true);
  addEventListener('click', e => {
    if (!e.isTrusted || !onGlass) return;
    // A button with a menu must not open its drawer as well.
    if (performance.now() - tapped < 400 || e.target.closest('[data-menu]:not([data-menu=""])')) { e.preventDefault(); e.stopImmediatePropagation(); } else clicked = performance.now();
  }, true);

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
    if (e.touches.length > 1) for (const id of ['chat', 'thr']) if (slides($(id))) $(id).dispatchEvent(new Event('touchcancel'));
  }, { capture: true, passive: true });

  // The page's taps are played by the phone, so it skips its browser tricks. detail is the strength in ms.
  addEventListener('buzz', e => { e.preventDefault(); post({ buzz: e.detail || 10 }); });
  // Google and Apple sign-in run in the phone's own sheets. Taking the event tells the page to wait for `signedin`.
  addEventListener('signin', e => { e.preventDefault(); post({ ask: JSON.parse(e.detail) }); });

  // The page makes room for the keyboard, and its messages slide with it.
  const lift = k => {
    const l = document.querySelector($('app')?.classList.contains('thr') ? '#tmsgs' : '#msgs');
    if (!l || k === (parseFloat(root.style.getPropertyValue('--kb')) || 0)) return;
    const h = l.clientHeight, t = l.scrollTop;
    root.style.setProperty('--kb', k + 'px');
    root.classList.toggle('kb', k > 0);
    // The chat reaches down behind the keyboard, or it would cut the glass off while both are still rising.
    root.classList.toggle('sh-k', k > 0);
    l.scrollTop = t + h - l.clientHeight;
    if (!matchMedia('(prefers-reduced-motion:reduce)').matches) l.animate([{ transform: `translateY(${l.scrollTop - t}px)` }, { transform: 'none' }], { duration: 300, easing: 'cubic-bezier(.2,.8,.2,1)' });
  };

  addEventListener('DOMContentLoaded', () => {
    // Runs before the next paint, so a drawer never flashes in the page's own look first.
    new MutationObserver(() => { dirty = true; scan(); wake(); }).observe(document.body, { subtree: true, childList: true, characterData: true, attributeFilter: ['class', 'style', 'hidden', 'disabled', 'aria-disabled', 'aria-pressed', 'placeholder', 'data-n', 'data-menu'] });
    addEventListener('transitionend', () => { dirty = true; }, { capture: true, passive: true });
    for (const t of ['transitionrun', 'transitionend', 'animationend', 'pointerdown', 'pointerup', 'resize']) addEventListener(t, wake, { capture: true, passive: true });
    wake();
  });

  return {
    signed: r => dispatchEvent(new CustomEvent('signedin', { detail: JSON.stringify(r) })),
    go: p => {
      const find = (list, f) => [...document.querySelectorAll(list)].find(b => f(b.dataset)), app = find('#rail [data-act="app"]', d => d.a === p.app);
      if (app && !app.matches('.sel')) app.click();
      if (p.act) requestAnimationFrame(() => find('#side .ch', d => d.act === p.act && (d.c || '') === p.ch)?.click());
    },
    // The shell's glass is in the layer, or has been lost and the page shows its own buttons again.
    hosted: (id, on) => { on ? hosted.add(id) : hosted.delete(id); wake(); },
    tap: id => {
      const el = els.get(id)?.deref();
      if (el?.isConnected && performance.now() - clicked > 400) { tapped = performance.now(); el.click(); }
      wake();
    },
    type: (id, n, text) => {
      const ta = comps[id];
      seqs[id] = n;
      if (!ta) return;
      ta.value = text;
      ta.setSelectionRange(text.length, text.length);
      ta.dispatchEvent(new Event('input', { bubbles: true }));
      wake();
    },
    write: (id, text) => {
      const el = els.get(id)?.deref();
      if (!el?.isConnected) return;
      el.value = text;
      el.dispatchEvent(new Event('input', { bubbles: true }));
      wake();
    },
    blur: id => comps[id]?.dispatchEvent(new FocusEvent('blur')),
    lift,
    // A drawer with its own field rides above the keyboard. The composer is native and lifts itself.
    under: h => {
      const s = $('sheet'), on = h > 0 && s.classList.contains('on') && !root.classList.contains('sh-s');
      s.style.paddingBottom = on ? h + 'px' : '';
      if (on) scrollTo(0, 0);
    },
    height: (id, h) => $(id)?.style.setProperty('--sh-ch', h + 'px'),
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
