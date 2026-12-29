// A copy of a course's library or web cover as an ordinary picture, so Nexus Desk can show the same artwork without ever
// fetching anything itself. Only an extension page can draw, so this runs there. Nothing is downloaded: library pictures are
// packaged with the extension (and a packaged GIF is copied by the background), and a web cover is drawn only if the student already allows pictures from the internet and the
// site lets it be read (a site that does not leaves the cover to Desk's drawn fallback). A packaged GIF keeps its animation;
// a drawn library scene and a web picture are copied as still pictures.
(function (root) {
  'use strict';
  const I = root.NexusImages, M = root.NexusMedia;

    const load = (src, cors) => new Promise((ok, no) => {
    const img = new Image();
    if (cors) { img.crossOrigin = 'anonymous'; img.referrerPolicy = 'no-referrer'; }
    const t = setTimeout(() => no(new Error('slow')), 8000);
    img.onload = () => { clearTimeout(t); ok(img); };
    img.onerror = () => { clearTimeout(t); no(new Error('failed')); };
    img.src = src;
  });

  /** Draws a picture to fit 640 wide and keeps it small enough to share (a still must stay under the still-picture limit). */
  function still(img) {
    const w0 = img.naturalWidth || 400, h0 = img.naturalHeight || 160;
    for (const side of [640, 480, 360]) {
      const k = Math.min(1, side / Math.max(w0, h0));
      const c = root.document.createElement('canvas'); c.width = Math.max(1, Math.round(w0 * k)); c.height = Math.max(1, Math.round(h0 * k));
      const g = c.getContext('2d'); g.drawImage(img, 0, 0, c.width, c.height);
      for (const [type, q] of [['image/png'], ['image/jpeg', 0.86], ['image/jpeg', 0.7]]) {
        let u = ''; try { u = c.toDataURL(type, q); } catch (_) { return ''; }       // a picture the page may not read is not copied
        if (I.checkDataUrl(u).ok) return u;
      }
    }
    return '';
  }

  /** The cover as a checked data URL, or '' when it cannot be copied. */
  async function render(cover, opts = {}) {
    try {
      if (!root.document || !/^chrome-extension:/.test(root.location.protocol)) return '';
      if (/^lib:/.test(cover)) {
        const id = cover.slice(4);
        if (!M || !M.isId(id)) return '';
        // a packaged GIF is copied byte for byte by the background, so it keeps moving; this page only draws its still frame
        if (/^live-/.test(id)) { const u = root.NexusStage ? root.NexusStage.still(id) : ''; return u && I.checkDataUrl(u).ok ? u : u ? still(await load(u, false)) : ''; }
        if (/^art-/.test(id)) return still(await load(opts.wide ? M.wide(id, false) : M.url(id, false)));
        if (/^px-/.test(id)) return opts.still ? still(await load(M.url(id, false))) : '';
        const e = M.svg(id, false);
        return e ? still(await load('data:image/svg+xml,' + encodeURIComponent(M.svg(id, false)), false)) : '';
      }
      if (/^https:\/\//.test(cover) && opts.remote === true && I.validStoredUrl(cover)) return still(await load(cover, true));
    } catch (_) { /* not copied; Desk draws the course color instead */ }
    return '';
  }

  root.NexusCoverArt = { render };
})(globalThis);
