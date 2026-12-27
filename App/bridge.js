// Finds the page's floating buttons, reports where they are so the shell can draw real glass over them, and passes
// the device's accessibility settings to the page.
globalThis.shell = (() => {
  const BARS = '#chat .chd .back,#chat .chd .dmtr,#thr .chd .back,#thr .chd .dmtr,.dend';
  // A bar holding any button not named here keeps the page's own look.
  const SYMBOL = { back: 'chevron.left', threads: 'bubble.left.and.bubble.right.fill', chmore: 'ellipsis', dmend: 'arrow.down', pins: 'pin.fill', sortmenu: 'arrow.up.arrow.down', seltoggle: 'checkmark.circle' };
  const ids = new WeakMap(), live = new Map();
  let next = 1, sent = '', until = 0, running = false;

  const css = document.createElement('style');
  css.textContent = `
    .sh-n{background:none!important;border-color:transparent!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
    .sh-n .ib{background:none!important}.sh-n svg{opacity:0!important}
    #app .dt .chd::before{background:linear-gradient(#0d0d0dd9,#0d0d0d80 60%,transparent)}
    .sh-flat #app .dt .chd::before{background:linear-gradient(var(--dm) 62%,transparent)}
    .sh-flat #app .dt .chd :is(.back,.dmtr,.clav,.rth,.dth),.sh-flat .dend,.sh-flat .vwg{background:#1c1c1c;backdrop-filter:none;-webkit-backdrop-filter:none}
    :root.sh-hc{--mu:#d9d7cf;--fa:#b8b5ac;--dmr:1px solid #ffffff80}`;
  document.documentElement.append(css);

  const shown = b => b.getBoundingClientRect().width > 0;
  const scan = () => {
    const out = [], seen = new Set();
    for (const el of document.querySelectorAll(BARS)) {
      const r = el.getBoundingClientRect();
      const btns = el.matches('button') ? [el] : [...el.querySelectorAll('button')].filter(shown);
      // Anything drawn above the bar, such as a sheet, hands it back to the page so it is covered properly.
      const top = r.width && document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2);
      if (!top || !el.contains(top) || !btns.length || !btns.every(b => SYMBOL[b.dataset.act])) continue;
      if (!ids.has(el)) ids.set(el, next++);
      const id = ids.get(el);
      seen.add(id);
      live.set(id, { el, btns });
      out.push({ id, x: r.x, y: r.y, w: r.width, h: r.height, items: btns.map(b => ({ act: b.dataset.act, symbol: SYMBOL[b.dataset.act], label: b.ariaLabel || '' })) });
      if (!el.classList.contains('sh-n')) { el.classList.add('sh-n'); el.ariaHidden = 'true'; }
    }
    for (const [id, { el }] of live) if (!seen.has(id)) { el.classList.remove('sh-n'); el.ariaHidden = null; live.delete(id); }
    const s = JSON.stringify(out);
    if (s !== sent) webkit.messageHandlers.shell.postMessage(sent = s);
  };
  const loop = () => {
    scan();
    if (performance.now() < until) requestAnimationFrame(loop); else running = false;
  };
  const wake = () => {
    until = performance.now() + 600;
    if (!running) { running = true; requestAnimationFrame(loop); }
  };
  addEventListener('DOMContentLoaded', () => {
    new MutationObserver(wake).observe(document.body, { subtree: true, childList: true, attributeFilter: ['class', 'style', 'hidden'] });
    for (const t of ['transitionrun', 'transitionend', 'animationend', 'pointerdown', 'pointerup', 'resize']) addEventListener(t, wake, { capture: true, passive: true });
    wake();
  });

  return {
    tap: (id, i) => { live.get(id)?.btns[i]?.click(); },
    prefs: (flat, contrast) => {
      document.documentElement.classList.toggle('sh-flat', flat);
      document.documentElement.classList.toggle('sh-hc', contrast);
    },
  };
})();
