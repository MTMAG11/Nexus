// Pictures for course covers: what may be used, how it is checked, and how it is shown. No network access happens here.
//
// Two kinds of picture exist:
//  - local pictures: a file the student chose, dropped or pasted. They are checked, kept on this device as separate
//    assets (never inside ordinary settings) and referenced from a course as "asset:<id>".
//  - linked pictures: an https address. Only the address is stored. The browser loads it directly, and only when the
//    student has allowed pictures from the internet (see settings.images.remote).
(function (root) {
  'use strict';

  const LIMITS = {
    urlChars: 2000,
    gifBytes: 2 * 1024 * 1024,            // a local animated GIF is kept byte for byte, so it stays animated
    staticChars: 150000,                  // a still picture is shrunk to fit this (as a data URL)
    staticSide: 640,
    assetBudgetChars: 5000000,            // all local pictures together; Chrome allows about 10 MB for everything the extension keeps
    legacyGifChars: 1400000,
  };
  const ASSET_RE = /^asset:[a-f0-9]{24}$/;
  const DATA_RE = /^data:image\/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$/;
  const HEX_STYLE = { fit: ['cover', 'contain'] };

  // ---- addresses
  const fail = (code, error, help) => ({ ok: false, code, error, help: help || '' });
  const COPY_HELP = 'Open the picture on its own, right-click it, choose “Copy Image Address”, and paste that address here.';
  const PAGES = [
    [/(^|\.)giphy\.com$/, (u) => !/^(media\d*|i)\.giphy\.com$/.test(u.hostname), 'That is a Giphy page, not the picture itself.', 'On Giphy, right-click the GIF and choose “Copy Image Address”. A working address starts with https://media.giphy.com/ or https://i.giphy.com/ and ends in .gif.'],
    [/(^|\.)tenor\.com$/, (u) => !/^(media\d*|c)\.tenor\.com$/.test(u.hostname), 'That is a Tenor page, not the picture itself.', 'On Tenor, right-click the GIF and choose “Copy Image Address”. A working address starts with https://media.tenor.com/ or https://c.tenor.com/.'],
    [/(^|\.)imgur\.com$/, (u) => u.hostname !== 'i.imgur.com', 'That is an Imgur page, not the picture itself.', 'Open the picture, right-click it and choose “Copy Image Address”. A working address starts with https://i.imgur.com/.'],
    [/(^|\.)(pinterest\.[a-z.]+|pin\.it)$/, () => true, 'That is a Pinterest page, not the picture itself.', COPY_HELP],
    [/(^|\.)(youtube\.com|youtu\.be|instagram\.com|tiktok\.com|facebook\.com|x\.com|twitter\.com|reddit\.com)$/, (u) => !/^(i|preview|external-preview)\.redd\.it$/.test(u.hostname), 'That is a web page, not a picture.', COPY_HELP],
    [/(^|\.)(google|bing|duckduckgo)\.[a-z.]+$/, () => true, 'That is a search page, not a picture.', COPY_HELP],
  ];

  function privateHost(h) {
    if (!h || !h.includes('.')) return true;                                    // no single-word hosts
    if (/^\[|:/.test(h) || /^\d+(\.\d+){3}$/.test(h) || /^\d+$/.test(h)) return true;   // no IP addresses
    return /(^|\.)(localhost|local|internal|lan|home|corp|test|invalid|example)$/.test(h);
  }

  /**
   * Checks an address a student typed or pasted. Returns { ok:true, url, host, direct, animated } or
   * { ok:false, code, error, help } with words that say what to do next. Uses real URL parsing, accepts https only.
   */
  function parseRemoteUrl(input) {
    let raw = String(input ?? '').trim();
    if (!raw) return fail('empty', 'Paste the address of a picture.');
    if (raw.length > LIMITS.urlChars) return fail('long', 'That address is too long.');
    if (/[\u0000-\u001f\u007f\s]/.test(raw)) return fail('invalid', 'That address contains spaces or hidden characters.', 'Copy the address again.');
    if (/^(javascript|data|file|blob|vbscript|chrome|chrome-extension|about|ftp|ws|wss):/i.test(raw)) return fail('scheme', 'Only https:// addresses can be used.', 'For a picture on your computer, choose it, drop it on the card or paste the file instead.');
    if (/^http:\/\//i.test(raw)) return fail('insecure', 'That address is not secure (it starts with http://).', 'Only https:// addresses can be used. Try changing http:// to https://, or save the picture and choose the file.');
    if (!/^[a-z][a-z0-9+.-]*:/i.test(raw) && /^[\w-]+(\.[\w-]+)+(\/|$)/.test(raw)) raw = 'https://' + raw;
    let u;
    try { u = new URL(raw); } catch (_) { return fail('invalid', 'That does not look like a web address.', 'It should start with https://'); }
    if (u.protocol !== 'https:') return fail('scheme', 'Only https:// addresses can be used.');
    if (u.username || u.password) return fail('credentials', 'Addresses that contain a login are not allowed.');
    const host = u.hostname.toLowerCase();
    if (privateHost(host)) return fail('host', 'That address points to a private or unusable place, so it was not accepted.', 'Use the public address of a picture on the internet.');
    for (const [re, isPage, why, help] of PAGES) if (re.test(host) && isPage(u)) return fail('page', why, help);
    u.hash = '';
    const href = u.href;
    if (/["'<>\\`]/.test(href)) return fail('invalid', 'That address contains characters that are not allowed.');
    if (href.length > LIMITS.urlChars) return fail('long', 'That address is too long.');
    const ext = (/\.(gif|png|jpe?g|webp)(?:$|[?#])/i.exec(u.pathname + u.search) || [])[1];
    const directHost = /^(media\d*|i)\.giphy\.com$|^(media\d*|c)\.tenor\.com$|^i\.imgur\.com$/.test(host);
    return { ok: true, url: href, host, direct: !!(ext || directHost), animated: /^gif$/i.test(ext || '') || /giphy|tenor/.test(host) };
  }

  /** True for an address that parseRemoteUrl would accept unchanged (used when reading stored settings). */
  const validStoredUrl = (v) => { if (typeof v !== 'string') return false; const r = parseRemoteUrl(v); return r.ok && r.url === v; };

  // ---- pictures on the device
  /** What the first bytes of a picture say it is. Never trusts the file name or the claimed type. */
  function sniff(bytes) {
    const b = bytes;
    if (b.length >= 6 && b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x38 && (b[4] === 0x39 || b[4] === 0x37) && b[5] === 0x61) return 'image/gif';
    if (b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
    if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
    if (b.length >= 12 && b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 && b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50) return 'image/webp';
    return '';
  }
  /** Checks a data URL: allowed type, base64 only, and the real bytes match the claimed type. Returns { ok, mime, chars } or { ok:false, error }. */
  function checkDataUrl(dataUrl, opts = {}) {
    if (typeof dataUrl !== 'string' || !DATA_RE.test(dataUrl)) return { ok: false, error: 'That is not a usable picture.' };
    const mime = dataUrl.slice(5, dataUrl.indexOf(';'));
    let head = [];
    try { head = Array.from(root.atob(dataUrl.slice(dataUrl.indexOf(',') + 1, dataUrl.indexOf(',') + 33).replace(/=+$/, '').padEnd(32, 'A')), (c) => c.charCodeAt(0)); } catch (_) { return { ok: false, error: 'That picture is damaged.' }; }
    if (sniff(head) !== mime) return { ok: false, error: 'That file is not really a ' + mime.slice(6).toUpperCase() + ' picture.' };
    const limit = mime === 'image/gif' ? Math.ceil(LIMITS.gifBytes * 4 / 3) + 4 : LIMITS.staticChars;
    if (dataUrl.length > (opts.max || limit)) return { ok: false, error: mime === 'image/gif' ? 'That GIF is over 2 MB.' : 'That picture is too large.', tooLarge: true };
    return { ok: true, mime, chars: dataUrl.length };
  }
  /** A short stable id from the picture's own bytes, so the same picture is stored once. */
  async function assetId(dataUrl) {
    const buf = new TextEncoder().encode(dataUrl);
    const sum = new Uint8Array(await root.crypto.subtle.digest('SHA-256', buf));
    return Array.from(sum.slice(0, 12), (x) => x.toString(16).padStart(2, '0')).join('');
  }

  // ---- how a cover is displayed (non-destructive: the stored picture is never re-encoded for these)
  const STYLE_DEFAULTS = Object.freeze({ fit: 'cover', x: 50, y: 50, zoom: 1, brightness: 1, overlay: 0.2 });
  function sanitizeStyle(input) {
    const s = input && typeof input === 'object' && !Array.isArray(input) ? input : {};
    const num = (v, lo, hi, d) => (typeof v === 'number' && Number.isFinite(v) ? Math.min(hi, Math.max(lo, v)) : d);
    return { fit: HEX_STYLE.fit.includes(s.fit) ? s.fit : STYLE_DEFAULTS.fit, x: num(s.x, 0, 100, 50), y: num(s.y, 0, 100, 50), zoom: num(s.zoom, 1, 3, 1),
      brightness: num(s.brightness, 0.4, 1.6, 1), overlay: num(s.overlay, 0, 0.7, STYLE_DEFAULTS.overlay) };
  }
  const isDefaultStyle = (s) => JSON.stringify(sanitizeStyle(s)) === JSON.stringify(STYLE_DEFAULTS);

  root.NexusImages = { LIMITS, ASSET_RE, DATA_RE, STYLE_DEFAULTS, parseRemoteUrl, validStoredUrl, sniff, checkDataUrl, assetId, sanitizeStyle, isDefaultStyle };
})(globalThis);
