// Your own tasks as the small stamped values the apps use for them: `tk:<uuid>`, one value per field (Shared/Sources/NexusCore/Sync/
// TaskValues.swift). The extension knows five of the fields. The others (notes, what a note was written over, repeat, project …) stay as they came and travel on.
(function (root) {
  'use strict';
  const UUID = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', KEY = new RegExp('^tk:(' + UUID + ')$'), OWN = new RegExp('^t(' + UUID + ')$');
  const FIELDS = ['title', 'notes', 'due', 'end', 'priority', 'category', 'rule', 'minutes', 'star', 'course', 'project', 'done', 'deleted', 'from'], MINE = ['title', 'due', 'course', 'done'];
  /** A task made before tasks travelled keeps its short name here; to the others it is always the same uuid, worked out from that name. */
  function uuid(id) {
    const m = OWN.exec(id); if (m) return m[1]; let out = '';
    for (let k = 0; k < 4; k++) { let h = 0x811c9dc5 ^ (k * 0x9e3779b1); for (const ch of 'nexus-task|' + k + '|' + id) { h = Math.imul(h ^ ch.charCodeAt(0), 0x01000193); h ^= h >>> 15; } h = Math.imul(h ^ h >>> 16, 0x85ebca6b); h ^= h >>> 13; out += (h >>> 0).toString(16).padStart(8, '0'); }
    return `${out.slice(0, 8)}-${out.slice(8, 12)}-8${out.slice(13, 16)}-a${out.slice(17, 20)}-${out.slice(20, 32)}`;
  }
  const keyOf = (id) => 'tk:' + uuid(id), day = (t) => { const d = new Date(t), p = (n) => String(n).padStart(2, '0'); return { date: `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`, time: `${p(d.getHours())}:${p(d.getMinutes())}` }; };
  const moment = (date, time) => new Date(`${date}T${time}:00`).getTime();
  const fields = (t) => ({ title: t.title, due: !t.date ? null : t.time ? moment(t.date, t.time) : t.date, course: /^\d{1,20}$/.test(t.courseId) ? t.courseId : null, done: t.doneAt || null, deleted: false });
  const num = (v, max = 4e12) => typeof v === 'number' && Number.isFinite(v) && Math.abs(v) < max;
  function isValid(w) {
    if (!w || !KEY.test(w.key) || !FIELDS.includes(w.field)) return false; const v = w.value, s = typeof v === 'string';
    switch (w.field) {
      case 'title': return s && v.length > 0 && v.length <= 4000; case 'notes': return s && v.length <= 20000; case 'category': return s && v.length <= 400; case 'deleted': return typeof v === 'boolean';
      case 'from': return Array.isArray(v) && v.length === 3 && num(v[0], 1e15) && v[0] >= 0 && num(v[1], 1e9) && v[1] >= 0 && typeof v[2] === 'string' && /^[a-z0-9-]{1,40}$/.test(v[2]);
      case 'priority': return num(v, 100); case 'minutes': return v === null || (num(v, 10001) && v >= 0); case 'course': return v === null || (s && /^\d{1,20}$/.test(v)); case 'project': return v === null || (s && new RegExp('^' + UUID + '$', 'i').test(v));
      case 'due': return v === null || num(v) || (s && /^\d{4}-\d{2}-\d{2}$/.test(v)); case 'star': return v === null || (s && /^\d{4}-\d{2}-\d{2}$/.test(v)); case 'rule': return v === null || (typeof v === 'object' && !Array.isArray(v) && JSON.stringify(v).length <= 2000);
      default: return v === null || num(v);
    }
  }
  /** Stamps what was changed. A task that was deleted says so, and nothing else about it. */
  function capture(values, before, after, by, now, S = root.NexusSync) {
    let seen = null; for (const e of Object.values(values)) if (!seen || S.compare(e.at, seen) > 0) seen = e.at; const out = [];
    const put = (key, field, value) => { const have = values[key + '|' + field]; if (have ? JSON.stringify(have.v) === JSON.stringify(value) : value === null && field !== 'title') return; seen = S.nextStamp(seen, by, now); out.push({ key, field, value, at: seen }); };
    for (const id of new Set([...Object.keys(before), ...Object.keys(after)])) {
      const was = before[id], is = after[id], key = keyOf(id); if (JSON.stringify(was) === JSON.stringify(is)) continue; if (!is) { put(key, 'deleted', true); continue; }
      const f = fields(is), old = was && fields(was); for (const k of [...MINE, 'deleted']) if (!old || JSON.stringify(old[k]) !== JSON.stringify(f[k]) || (k === 'deleted' && (values[key + '|deleted'] || {}).v)) put(key, k, f[k]);
    }
    S.merge(values, out); return out.length;
  }
  /** Everything here that the others have not heard of. */
  function enrol(values, tasks, by, S = root.NexusSync) { for (const [id, t] of Object.entries(tasks)) { const key = keyOf(id); if (values[key + '|title']) continue; for (const [field, value] of Object.entries(fields(t))) if (value !== null) S.merge(values, [{ key, field, value, at: [Math.max(0, t.at || 0), 0, by] }]); } }
  /** Makes the tasks agree with the values, for the keys that just changed (all of them without `keys`). */
  function project(data, keys, limit = 1000) {
    const things = {}; for (const [slot, e] of Object.entries(data.shared.values)) { const cut = slot.lastIndexOf('|'), key = slot.slice(0, cut); if (KEY.test(key) && (!keys || keys.has(key))) (things[key] = things[key] || {})[slot.slice(cut + 1)] = e.v; }
    const names = new Map([...Object.keys(data.gone || {}), ...Object.keys(data.tasks)].map((id) => [keyOf(id), id]));
    for (const [key, v] of Object.entries(things)) {
      const id = names.get(key) || 't' + key.slice(3), was = data.tasks[id]; if (v.deleted === true) { if (was) (data.gone = data.gone || {})[id] = { ...was, goneAt: data.shared.values[key + '|deleted'].at[0] }; delete data.tasks[id]; continue; } if (data.gone) delete data.gone[id]; if (typeof v.title !== 'string') continue; if (!was && Object.keys(data.tasks).length >= limit) continue;
      const due = typeof v.due === 'number' ? day(v.due) : { date: v.due || '', time: '' }, at = data.shared.values[key + '|title'].at[0];
      const next = root.NexusStore.task({ at, ...was, title: v.title, date: due.date, time: due.time, courseId: v.course || (was && v.course === undefined ? was.courseId : ''), doneAt: v.done || 0 }); if (next) data.tasks[id] = was && was.title === next.title.slice(0, 200) ? { ...next, title: was.title } : next;
    }
  }
  root.NexusTaskSync = { KEY, keyOf, uuid, fields, isValid, capture, enrol, project };
})(globalThis);
