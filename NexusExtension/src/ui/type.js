// The typefaces Nexus brings (src/media/type, SIL Open Font License). Each is read from the extension itself the first time a look needs it.
(function (root) {
  'use strict';
  const FILES = { 'Nexus Bricolage': 'bricolage-grotesque', 'Nexus Pixelify': 'pixelify-sans', 'Nexus Grotesk': 'space-grotesk', 'Nexus Nunito': 'nunito', 'Nexus Fraunces': 'fraunces' };
  // Pixelify's C closes into an O when it is heavier than 500, so it stops there (styles.js has browsers draw no false bold).
  const asked = new WeakMap();
  const base = () => (root.chrome && root.chrome.runtime && root.chrome.runtime.getURL ? root.chrome.runtime.getURL('src/media/type/') : '../src/media/type/');
  /** Only the extension's own files. If one cannot be read, the next font in the list is used. */
  function need(doc, family) {
    const W = doc.defaultView; if (!W || !W.FontFace || !doc.fonts) return;
    if (!asked.has(doc)) asked.set(doc, new Set());
    const had = asked.get(doc);
    for (const [name, file] of Object.entries(FILES)) if (String(family).includes(name) && !had.has(name)) {
      had.add(name);
      // It joins the page before it is read: with the theme that asks for it, in one pass. Joining afterwards had a long page styled a second time (100 ms on a slow computer).
      const f = new W.FontFace(name, `url("${base()}${file}.woff2")`, { weight: name === 'Nexus Pixelify' ? '400 500' : '200 1000', display: 'swap' });
      doc.fonts.add(f); f.load().catch(() => { doc.fonts.delete(f); had.delete(name); });
    }
  }
  root.NexusType = { need, FILES };
})(globalThis);
