// The smaller things a student makes for themselves, as the stamped values every device of theirs shares (sync protocol 5): `me:note/<a|c|d>/<number>`, `me:mark/<name>`,
// `me:gpa/<course>` and `me:prefs`. The apps' copy of this is Shared/Sources/NexusCore/Sync/KeptValues.swift, where each is described; Contracts/keep-vectors.json holds both to it.
// What is not shown here (how the apps are set up, a bookmark's folder path) stays as it came and travels on. An entered grade never leaves: only level, credits and whether it counts.
(function (root) {
  'use strict';
  const MAX = 20000, NOTE = /^me:note\/([acd])\/(\d{1,20})$/, MARK = /^me:mark\/([0-9a-f]{32})$/, GPA = /^me:gpa\/(\d{1,20})$/, utf8 = new TextEncoder();
  const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v), isOurs = (key) => key.startsWith('me:');
  const split = (slot) => { const i = slot.lastIndexOf('|'); return [slot.slice(0, i), slot.slice(i + 1)]; };
  const size = (v) => utf8.encode(JSON.stringify(v).replace(/\//g, '\\/')).length;
  /** A short name for a long address, the same in both languages. */
  function name(s) {
    const b = utf8.encode(s); let out = '';
    for (let k = 0; k < 4; k++) { let h = 0x811c9dc5 ^ Math.imul(k, 0x9e3779b1); for (const x of b) { h = Math.imul(h ^ x, 0x01000193); h ^= h >>> 15; } h = Math.imul(h ^ h >>> 16, 0x85ebca6b); h ^= h >>> 13; out += (h >>> 0).toString(16).padStart(8, '0'); }
    return out;
  }
  function isValid(w) {
    if (!w || typeof w.key !== 'string' || typeof w.field !== 'string' || w.value === undefined || size(w.value) > MAX) return false; const v = w.value;
    if (NOTE.test(w.key)) return w.field === 'text' ? typeof v === 'string' : w.field === 'from' && root.NexusSync.isStamp(v);
    if (MARK.test(w.key)) return w.field === 'mark' && (v === null || (isObject(v) && typeof v.title === 'string' && typeof v.url === 'string' && v.url.length <= 2000 && (v.url !== '' || typeof v.folder === 'string')));
    if (GPA.test(w.key)) return w.field === 'setup' && (v === null || isObject(v));
    return w.key === 'me:prefs' && /^[a-zA-Z]{1,40}$/.test(w.field);
  }

  // ---------- what is here, as values
  const noteKey = (k) => { const m = /^([ac]):(d?)(\d{1,20})$/.exec(k); return m && (m[1] === 'c' ? (m[2] ? null : 'me:note/c/' + m[3]) : `me:note/${m[2] || 'a'}/${m[3]}`); };
  const noteId = (key) => { const m = NOTE.exec(key); return m[1] === 'c' ? 'c:' + m[2] : 'a:' + (m[1] === 'd' ? 'd' : '') + m[2]; };
  /** A course's folder is the same bookmark by its page here as by its number on the phone. */
  const folderOf = (url) => { const m = /^https:\/\/[^/]+\/course\/(\d+)\/materials\/?\?(?:[^#]*&)?f=(\d+)/.exec(url); return m && { course: m[1], folder: m[2] }; };
  const markName = (b) => { const f = folderOf(b.url); return name(f ? `folder/${f.course}/${f.folder}` : b.url); };
  const mark = (b) => { const f = folderOf(b.url); return { title: b.title, url: b.url, kind: f ? 'folder' : 'link', course: f ? f.course : /^\d{1,20}$/.test(b.courseId) ? b.courseId : '', path: [], at: b.at || 0, ...(f ? { folder: f.folder } : {}), ...(b.label ? { label: b.label } : {}) }; };
  const setup = (r) => { const o = {}; if (r.level && r.level !== 'regular') o.level = r.level; if (r.credits !== 1) o.credits = r.credits; if (r.include === false) o.out = true; return Object.keys(o).length ? o : null; };
  function facts(d) {
    const f = {};
    for (const [k, n] of Object.entries(d.notes || {})) { const key = noteKey(k); if (key) f[key + '|text'] = n.text; }
    for (const b of d.bookmarks || []) f[`me:mark/${markName(b)}|mark`] = mark(b);
    for (const r of d.gpaCourses || []) if (/^\d{1,20}$/.test(r.courseId)) f[`me:gpa/${r.courseId}|setup`] = setup(r);
    return f;
  }
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b), none = (v) => v === null || v === undefined || v === '';
  /** `before`: facts() as they were. */
  function capture(values, before, data, by, now, S = root.NexusSync) {
    const after = facts(data), out = []; let seen = null;
    for (const slot of new Set([...Object.keys(before), ...Object.keys(after)])) {
      if (same(before[slot], after[slot])) continue; const [key, field] = split(slot), have = values[slot];
      let value = after[slot]; if (value === undefined) value = field === 'text' ? '' : null;
      if (have ? same(have.v, value) : none(value)) continue;
      if (field === 'mark' && value && have && isObject(have.v)) { value = { ...have.v, ...value, kind: have.v.kind || value.kind, path: have.v.path || [], ...(value.label ? {} : { label: undefined }) }; value = JSON.parse(JSON.stringify(value)); }
      if (!isValid({ key, field, value })) continue;                     // too long to travel stays here
      if (!seen) for (const e of Object.values(values)) if (!seen || S.compare(e.at, seen) > 0) seen = e.at;
      out.push({ key, field, value, at: (seen = S.nextStamp(seen, by, now)) });
      if (field === 'text') { const from = values[key + '|from']; out.push({ key, field: 'from', value: have && have.at[2] !== by ? have.at : from ? from.v : [0, 0, by], at: (seen = S.nextStamp(seen, by, now)) }); }
    }
    S.merge(values, out); return out.length;
  }
  /** Everything here that the others have not heard of, dated when it was made. */
  function enrol(values, data, by, S = root.NexusSync) {
    const at = {}; for (const [k, n] of Object.entries(data.notes || {})) at[noteKey(k) + '|text'] = n.at; for (const b of data.bookmarks || []) at[`me:mark/${markName(b)}|mark`] = b.at;
    for (const [slot, value] of Object.entries(facts(data))) { const [key, field] = split(slot); if (!none(value) && !values[slot] && isValid({ key, field, value })) S.merge(values, [{ key, field, value, at: [Math.max(0, Math.round(at[slot]) || 1), 0, by] }]); }
  }

  /**
   * Two devices wrote in one note, neither knowing of the other. Nexus Desk and the phone make the older text a note of its own; here it is put under the newer one.
   * Every browser that meets the two writes the very same words with the same stamp. Asked before the merge.
   */
  function rescue(values, wires, S = root.NexusSync) {
    const came = new Map(wires.map((w) => [w.key + '|' + w.field, { v: w.value, at: w.at }])), out = [];
    for (const w of wires) {
      if (w.field !== 'text' || !NOTE.test(w.key)) continue; const old = values[w.key + '|text']; if (!old || old.at[2] === w.at[2] || old.v === w.value) continue;
      const newer = S.compare(w.at, old.at) > 0, won = newer ? { v: w.value, at: w.at } : old, lost = newer ? old : { v: w.value, at: w.at }, its = newer ? came.get(w.key + '|from') : values[w.key + '|from'];
      if (!its || !S.isStamp(its.v) || S.compare(lost.at, its.v) <= 0 || !lost.v.trim() || won.v.includes(lost.v.trim())) continue;
      const value = won.v ? `${won.v}\n\n(other version)\n${lost.v}` : lost.v, text = { key: w.key, field: 'text', value, at: [won.at[0], won.at[1] + 1, won.at[2]] }; if (!isValid(text)) continue;
      out.push(text, { key: w.key, field: 'from', value: won.at, at: [won.at[0], won.at[1] + 2, won.at[2]] });
    }
    return out;
  }
  /** Makes notes, bookmarks and GPA setup agree with the values, for the keys that just changed (all of them without `keys`). */
  function project(data, host, keys) {
    const L = root.NexusStore.LIMITS;
    for (const [slot, e] of Object.entries(data.shared.values)) {
      if (!slot.startsWith('me:')) continue; const [key, field] = split(slot); if (keys && !keys.has(key)) continue; let m;
      if (field === 'text') {
        const id = noteId(key); if (!e.v.trim()) delete data.notes[id]; else if ((data.notes[id] || {}).text !== e.v) data.notes[id] = { text: e.v, at: e.at[0] };
      } else if ((m = MARK.exec(key))) {
        const i = data.bookmarks.findIndex((b) => markName(b) === m[1]); if (e.v === null) { if (i >= 0) data.bookmarks.splice(i, 1); continue; }
        const url = e.v.folder && !folderOf(e.v.url) ? `https://${host}/course/${e.v.course}/materials?f=${e.v.folder}` : e.v.url, was = data.bookmarks[i], b = { id: was ? was.id : 'b' + m[1].slice(0, 20), key: was ? was.key : '', title: e.v.title, url, courseId: String(e.v.course || ''), label: String(e.v.label || ''), at: Number(e.v.at) || 0 };
        if (markName(b) !== m[1] || !root.NexusUtil.safeUrl(url, 'https://x.invalid/')) continue;
        if (was) data.bookmarks[i] = b; else if (data.bookmarks.length < L.bookmarks) { const n = data.bookmarks.findIndex((x) => x.at < b.at); data.bookmarks.splice(n < 0 ? data.bookmarks.length : n, 0, b); }
      } else if ((m = GPA.exec(key))) {
        const i = data.gpaCourses.findIndex((r) => r.courseId === m[1]), v = e.v || {}; if (i < 0 && !e.v) continue;
        const r = { ...(i < 0 ? { id: 'g' + m[1], courseId: m[1], name: '', letter: '', percent: null, period: '', term: '', calculated: false } : data.gpaCourses[i]), level: v.level || 'regular', credits: typeof v.credits === 'number' ? v.credits : 1, include: v.out !== true };
        if (i < 0) data.gpaCourses.push(r); else data.gpaCourses[i] = r;
      }
    }
  }
  root.NexusKeepSync = { isOurs, isValid, name, markName, facts, capture, enrol, rescue, project };
})(globalThis);
