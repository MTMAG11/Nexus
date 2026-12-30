// A picture somebody attached is taken apart and put together again from the parts that make up the picture. Place, camera, names and anything hidden behind it are left out,
// and a file that is only called a picture is refused. Nothing is decoded: that is the browser's work, later, in the dashboard.
import { Refuse } from './lib.js';
const bad = (m = 'That is not a picture Nexus can take. Use a PNG or JPEG.') => new Refuse(400, 'picture', m);
const PNG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], KEEP = new Set(['IHDR', 'PLTE', 'tRNS', 'gAMA', 'sRGB', 'IDAT', 'IEND']);
const join = (l) => { const out = new Uint8Array(l.reduce((n, x) => n + x.length, 0)); let at = 0; for (const x of l) { out.set(x, at); at += x.length; } return out; };
const size = (w, h) => { if (!w || !h || w > 10000 || h > 10000 || w * h > 40e6) throw bad('That picture is too large.'); return { width: w, height: h }; };
export function clean(b) {
  const v = new DataView(b.buffer, b.byteOffset, b.byteLength);
  if (b.length > 60 && PNG.every((x, i) => b[i] === x)) {
    const out = [b.subarray(0, 8)]; let at = 8, dim = null, data = false;
    while (at + 12 <= b.length) {
      const n = v.getUint32(at), type = String.fromCharCode(...b.subarray(at + 4, at + 8)), end = at + 12 + n; if (end > b.length) throw bad();
      if (type === 'IHDR') { if (at !== 8 || n !== 13) throw bad(); dim = size(v.getUint32(at + 8), v.getUint32(at + 12)); } else if (!dim) throw bad();
      if (type === 'IDAT') data = true; if (KEEP.has(type)) out.push(b.subarray(at, end)); if (type === 'IEND') { if (!data) throw bad(); return { type: 'image/png', data: join(out), ...dim }; } at = end;
    }
    throw bad();
  }
  if (b.length > 60 && b[0] === 0xff && b[1] === 0xd8) {
    const out = [b.subarray(0, 2)]; let at = 2, dim = null, turn = 0;
    while (at + 4 <= b.length) {
      if (b[at] !== 0xff) throw bad(); const m = b[at + 1]; if (m === 0xff) { at++; continue; } const n = v.getUint16(at + 2), end = at + 2 + n; if (n < 2 || end > b.length) throw bad();
      if ([0xc0, 0xc1, 0xc2].includes(m)) { if (n < 8) throw bad(); dim = size(v.getUint16(at + 7), v.getUint16(at + 5)); }
      if (m === 0xda) {
        if (!dim) throw bad(); let e = b.length; while (e > end + 1 && !(b[e - 2] === 0xff && b[e - 1] === 0xd9)) e--; if (e <= end + 1) throw bad();
        // Up to the first end mark: what follows it is not part of the picture.
        let x = end; while (x + 1 < e && !(b[x] === 0xff && b[x + 1] === 0xd9)) x++; out.push(b.subarray(at, x + 2)); return { type: 'image/jpeg', data: join(out), ...dim, turn };
      }
      if (m === 0xe0 || (m < 0xe0 && m !== 0xd9) || m === 0xee) out.push(b.subarray(at, end)); at = end;      // the notes (E1 to EF, but for the color mark EE) and comments (FE) stay behind
    }
  }
  throw bad();
}
