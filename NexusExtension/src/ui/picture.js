// How a course picture is drawn, still or moving. Every Schoology page needs this much; choosing one is in views-cover.js.
// Pictures are drawn as <img> elements with no referrer, and nothing here fetches anything.
(function (root) {
  'use strict';
  const I = () => root.NexusImages;

  /** First frames already painted, so that a redraw shows a held picture at once instead of loading it again. */
  const frames = new Map();
  const copyOf = (doc, cv) => { const n = doc.createElement('canvas'); n.width = cv.width; n.height = cv.height; n.getContext('2d').drawImage(cv, 0, 0); return n; };
  /** Covers move while they can be seen. 'hover': only the one pointed at. */
  const waits = (settings) => !settings || !settings.images || settings.images.animate === 'hover';
  /** May covers move? 'system' follows the operating system's reduced-motion setting. */
  function animationOn(settings, win) {
    const mode = settings && settings.images ? settings.images.animate : 'system';
    if (mode === 'always') return true;
    if (mode === 'never') return false;
    try { return !(win && win.matchMedia && win.matchMedia('(prefers-reduced-motion: reduce)').matches); } catch (_) { return true; }
  }
  /**
   * Plays what can be seen and nothing else: `show(true)` when the element is on screen in a page that is being looked at, `show(false)` when
   * it is scrolled away, its panel is closed or the tab is hidden. One observer serves every picture of a page.
   */
  const watchers = new WeakMap();
  /** Nobody looks at a hidden tab, or at the page behind another tab of the phone's app, which says so with a mark (NexusMobile, SchoolPage.swift). */
  const looked = (doc) => !doc.hidden && !doc.documentElement.hasAttribute('data-nexus-away');
  function watch(doc, el, show) {
    const W = doc.defaultView; el.__show = (on) => { el.__seen = on; show(on); };
    if (!W || !W.IntersectionObserver) { show(true); return; }
    let io = watchers.get(doc);
    if (!io) {
      const seen = new Set();
      io = new W.IntersectionObserver((entries) => { for (const e of entries) {
        const el2 = e.target; if (e.isIntersecting) seen.add(el2); else { seen.delete(el2); if (!el2.isConnected) io.unobserve(el2); }
        el2.__show(e.isIntersecting && looked(doc));
      } });
      doc.addEventListener('visibilitychange', () => { for (const x of seen) if (x.isConnected) x.__show(looked(doc)); else seen.delete(x); });
      watchers.set(doc, io);
    }
    io.observe(el);
  }
  /**
   * Chrome keeps the frames of what plays, and once they no longer fit it decodes every one again at each step: four times the work for one picture more
   * (docs/performance.md). So eight films play at once; one more waits as a still until another is out of sight.
   */
  const FILMS = 8, playing = new Set(), waiting = new Map();
  function seat(el, on, show) {
    for (const x of playing) if (!x.isConnected) playing.delete(x);
    waiting.delete(el);
    if (!on) playing.delete(el); else if (playing.has(el) || playing.size < FILMS) playing.add(el); else { waiting.set(el, show); on = false; }
    show(on);
    for (const [x, go] of waiting) { if (playing.size >= FILMS) break; waiting.delete(x); if (x.isConnected) { playing.add(x); go(true); } }
  }
  const isLive = (id) => /^live-/.test(id || '');
  /** A picture drawn here as it moves (stage.js). Without the stage (a page that has not loaded it) there is nothing to show yet. */
  const living = (ctx, id, o = {}) => (root.NexusStage && root.NexusStage.picture(ctx.doc, id, o)) || ctx.doc.createElement('span');
  /** One of our own pictures: a still that plays while it is seen. `playable` can change under it (a setting) without a new element. */
  function moving(ctx, id, cls, pointed) {      // pointed: in a gallery, where dozens would play at once, it plays under the pointer
    if (isLive(id)) return living(ctx, id, { cls, hover: pointed });
    const img = ctx.doc.createElement('img'); img.alt = ''; img.decoding = 'async'; img.loading = 'lazy'; img.draggable = false; img.className = cls || '';
    img.src = root.NexusMedia.url(id, false); img.dataset.art = id; const at = root.NexusMedia.art(id); if (at && at.y !== undefined) img.style.objectPosition = '50% ' + at.y + '%'; img.playable = !pointed && animationOn(ctx.settings, ctx.doc.defaultView); if (pointed) img.__point = (on) => { img.playable = on && ctx.settings.images.animate !== 'never' && animationOn(ctx.settings, ctx.doc.defaultView); img.__show(true); };
    watch(ctx.doc, img, (on) => { const u = root.NexusMedia.card(id, on && img.playable); if (img.getAttribute('src') !== u) img.src = u; });
    return img;
  }
  const mayMove = (src) => /^data:image\/gif/.test(src) || /^https:/.test(src) && !/\.(png|jpe?g)(\?|$)/i.test(src);

  const styled = (el, st, id) => {
    el.__at = st.x === 50 && st.y === 50 ? null : [st.x / 100, st.y / 100];      // a living picture crops itself (stage.js)
    const a = id && st.x === 50 && st.y === 50 && root.NexusMedia.art(id), y = a && a.y !== undefined ? a.y : st.y;      // where the picture itself says to look, until somebody moves it
    el.style.objectFit = st.fit; el.style.objectPosition = st.x + '% ' + y + '%';
    el.style.transformOrigin = st.x + '% ' + st.y + '%'; el.style.transform = st.zoom === 1 ? '' : 'scale(' + st.zoom + ')';
    el.style.filter = st.brightness === 1 ? '' : 'brightness(' + st.brightness + ')';
  };
  /**
   * The picture layer for a cover: [picture, shade]. Place it first inside a positioned element. When animation is
   * off, the picture is painted once onto a canvas so it stays still; a picture that is already playing cannot be
   * paused, so nothing is "paused" here, the still version is shown instead.
   */
  function art(ctx, c, opts = {}) {
    const doc = ctx.doc;
    let given = opts.src !== undefined ? opts.src : c.cover;
    if (!given && !opts.live && !/^lib:live-/.test(c.coverRef || '')) return [];
    const shaded = () => { const s = doc.createElement('div'); s.className = 'cshade'; s.setAttribute('aria-hidden', 'true'); s.style.background = 'rgba(0,0,0,' + I().sanitizeStyle(opts.style || c.coverStyle).overlay + ')'; return s; };
    const drawn = opts.live || (/^lib:live-/.test(c.coverRef || '') && opts.src === undefined ? c.coverRef.slice(4) : '');
    if (drawn) { const w = doc.createElement('div'), cv = living(ctx, drawn); w.className = 'cimg'; w.setAttribute('aria-hidden', 'true'); styled(cv, I().sanitizeStyle(opts.style || c.coverStyle)); w.append(cv); return [w, shaded()]; }
    // A card's picture is still until pointed at (opts.card). One of our own has a still version; any other is held on its first frame.
    const lib = opts.card && /^lib:/.test(c.coverRef || '') ? c.coverRef.slice(4) : '', moves = animationOn(ctx.settings, doc.defaultView), holds = !!opts.card && waits(ctx.settings) && moves;
    const always = lib && moves && !holds;      // "Always" means whenever it can be seen
    const src = (holds || always) && lib ? root.NexusMedia.url(lib, false) : given;
    if (lib && moves) given = root.NexusMedia.card(lib, true);
    const st = I().sanitizeStyle(opts.style || c.coverStyle);
    const wrap = doc.createElement('div'); wrap.className = 'cimg'; wrap.setAttribute('aria-hidden', 'true');
    const place = (el) => styled(el, st, /^lib:own-/.test(c.coverRef || '') ? c.coverRef.slice(4) : '');
    const img = doc.createElement('img');
    img.alt = ''; img.decoding = 'async'; img.draggable = false;
    if (/^lib:art-/.test(c.coverRef || '') && (root.NexusMedia.art((c.coverRef || '').slice(4)) || {}).pixel) img.dataset.px = '';
    img.setAttribute('referrerpolicy', 'no-referrer');      // an image host is never told which page asked for it
    place(img);
    let settled = false, held = null, on = false;
    if (holds) wrap.__play = (yes) => { on = yes; if (lib) { const now = wrap.querySelector('img') || img, u = yes ? given : src; if (now.getAttribute('src') !== u) now.src = u; } else if (held) root.NexusUtil.setChildren(wrap, yes ? img : held); };
    const failed = () => { if (settled) return; settled = true; wrap.classList.add('failed'); img.removeAttribute('src'); wrap.dataset.state = 'failed'; if (opts.onFail) opts.onFail(); };
    img.addEventListener('error', failed);
    img.addEventListener('load', () => {
      settled = true; wrap.dataset.state = 'loaded';
      if ((holds && !lib || !animationOn(ctx.settings, doc.defaultView)) && mayMove(src) && img.naturalWidth && !held) {
        try {
          const cv = doc.createElement('canvas'); const s = Math.min(1, 640 / Math.max(img.naturalWidth, img.naturalHeight));
          cv.width = Math.max(1, Math.round(img.naturalWidth * s)); cv.height = Math.max(1, Math.round(img.naturalHeight * s));
          cv.getContext('2d').drawImage(img, 0, 0, cv.width, cv.height);     // drawing is allowed for any picture; reading it back is not, and is never done
          place(cv); held = cv; if (holds) { frames.set(src, cv); if (frames.size > 40) frames.delete(frames.keys().next().value); } if (!on) root.NexusUtil.setChildren(wrap, cv); wrap.dataset.state = 'still';
        } catch (_) { /* keep the moving picture */ }
      }
    });
    if (holds && !lib && frames.has(src)) { held = copyOf(doc, frames.get(src)); place(held); wrap.append(held); wrap.dataset.state = 'still'; img.src = src; } else { img.src = src; wrap.append(img); }
    if (always) { img.dataset.art = lib; img.playable = true; watch(doc, img, (yes) => { const u = yes && img.playable ? given : src; if (img.getAttribute('src') !== u) img.src = u; }); }
    return [wrap, shaded()];
  }

  /** A quiet scene for the navigation, from the theme's own pictures. */
  function behind(ctx, theme) {
    const W = root.NexusWorlds, id = W.pic(W.pictures(W.familyOf(theme))[0]); if (isLive(id)) return living(ctx, id, { cls: 'behind', dpr: 1.5 });
    const img = moving(ctx, id, 'behind'); img.style.objectFit = 'cover'; return img;
  }

  root.NexusPicture = { behind, isLive, living, art, watch, seat, moving, animationOn, styled };
})(globalThis);
