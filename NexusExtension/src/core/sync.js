// Values Nexus Desk and the extension can both change, merged by the newer stamp. Desk's copy of these rules is
// Shared/Sources/NexusCore/Sync/SharedValues.swift; Contracts/sync-vectors.json is run by both. See docs/sync.md.
(function (root) {
  'use strict';

  /** The newest sync version this extension speaks. 1: done marks. 2: also events and schedules. 3: also courses' looks, the active theme and presets. 4: also your own tasks. 5: also notes, bookmarks and GPA setup (docs/sync.md). */
  const PROTOCOL = 5;
  const MAX_VALUES = 50000;
  const MAX_FUTURE = 86400000;       // a stamp further ahead would win over everything done for a long time
  const VALUE_CHARS = 20000;
  const BY = /^[a-z0-9-]{1,40}$/;
  const FIELD = /^[a-zA-Z]{1,40}$/;

  const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
  const empty = () => ({ linked: false, confirmed: false, values: {} });
  /** Whether changes are stamped: for Nexus Desk on this computer, for the Nexus account, or both. */
  const tracks = (shared) => !!shared && (shared.linked === true || shared.account === true);

  const isStamp = (s) => Array.isArray(s) && s.length === 3 && Number.isSafeInteger(s[0]) && s[0] >= 0
    && Number.isInteger(s[1]) && s[1] >= 0 && s[1] < 1e9 && typeof s[2] === 'string' && BY.test(s[2]);
  /**
   * How many of `values` from `start` go in one request: by count and by encoded size (Nexus Desk refuses a request over about
   * 5 MB, and a few large values must not make every round fail). Never fewer than one.
   */
  function pageLength(values, start, maxChars = 1500000, maxCount = 1500) {
    let n = 0, used = 0;
    for (let i = start; i < values.length && n < maxCount; i++) {
      const size = JSON.stringify(values[i]).length;
      if (n && used + size > maxChars) break;
      n++; used += size;
    }
    return n;
  }
  const compare = (a, b) => a[0] - b[0] || a[1] - b[1] || (a[2] < b[2] ? -1 : a[2] > b[2] ? 1 : 0);
  /** Later than now and than anything seen. */
  const nextStamp = (seen, by, now) => (seen && seen[0] >= now ? [seen[0], seen[1] + 1, by] : [now, 0, by]);
  const newest = (values) => Object.values(values).reduce((n, e) => (!n || compare(e.at, n) > 0 ? e.at : n), null);

  // ---------- identity: one stored id ("123", or "d123" for a discussion) is one shared key
  const keyFor = (host, id) => {
    const m = /^(d?)(\d{4,20})$/.exec(String(id));
    return m ? `sgy:${String(host).toLowerCase()}/${m[1] ? 'd' : 'a'}/${m[2]}` : null;
  };
  const idOf = (key, host) => {
    const m = /^sgy:([^/]+)\/(a|d)\/(\d{4,20})$/.exec(String(key));
    return m && m[1] === String(host).toLowerCase() ? (m[2] === 'd' ? 'd' : '') + m[3] : null;
  };

  function isValid(w, host, now) {
    if (!isObject(w) || typeof w.key !== 'string' || w.key.length > 260 || !w.key.startsWith(`sgy:${host}/`)) return false;
    if (typeof w.field !== 'string' || !FIELD.test(w.field) || !isStamp(w.at) || w.at[0] > now + MAX_FUTURE) return false;
    if (w.field in MARKS) return typeof w.value === 'boolean';
    return w.value !== undefined && JSON.stringify(w.value).length <= VALUE_CHARS;
  }

  // The marks on one assignment that are shared, and where each is kept here.
  const MARKS = { done: 'completed', star: 'starred' };
  const slot = (w) => w.key + '|' + w.field;

  /** Keeps the newer of each. Order and repetition of what arrives make no difference. Returns `values`. */
  function merge(values, wires) {
    let count = Object.keys(values).length;
    for (const w of wires) {
      const k = slot(w), mine = values[k];
      if (mine) { if (compare(w.at, mine.at) > 0) values[k] = { ...mine, v: w.value, at: w.at }; }
      else if (count < MAX_VALUES) { values[k] = { v: w.value, at: w.at }; count++; }
    }
    return values;
  }

  const wire = (k, e) => { const cut = k.lastIndexOf('|'); return { key: k.slice(0, cut), field: k.slice(cut + 1), value: e.v, at: e.at }; };
  const outgoing = (shared) => Object.keys(shared.values).sort().map((k) => wire(k, shared.values[k]));
  /** Values Nexus Desk has not yet shown it saved. */
  const pending = (shared) => Object.values(shared.values).filter((e) => !e.base || compare(e.base, e.at) !== 0).length;

  function sanitize(input) {
    const out = empty();
    if (!isObject(input)) return out;
    out.linked = input.linked === true;
    out.confirmed = out.linked && input.confirmed === true;
    if (input.account === true) out.account = true;
    if (isObject(input.values)) for (const [k, e] of Object.entries(input.values).slice(0, MAX_VALUES)) {
      if (!/^(sgy:[\w.-]+\/[\w/.-]{1,240}|crs:[\w.-]+\/\d{4,20}|app:look|pre:[\w-]{1,40}|tk:[0-9a-f-]{36}|me:[a-z]{1,8}(\/[acd])?(\/[0-9a-f]{1,32})?)\|[a-zA-Z][a-zA-Z0-9:._ -]{0,63}$/.test(k) || !isObject(e) || !isStamp(e.at) || e.v === undefined) continue;
      if (/^sgy:.*\|(done|star)$/.test(k) && typeof e.v !== 'boolean') continue;
      out.values[k] = isStamp(e.base) ? { v: e.v, at: e.at, base: e.base } : { v: e.v, at: e.at };
    }
    return out;
  }

  /** Makes the done marks and stars agree with the stored values. */
  function project(data, host, changed) {
    for (const [k, e] of Object.entries(data.shared.values)) {
      const cut = k.lastIndexOf('|'), field = k.slice(cut + 1), id = field in MARKS && idOf(k.slice(0, cut), host);
      if (!id) continue;
      const mine = data[MARKS[field]] = data[MARKS[field]] || {};
      if (e.v === true) { if (!(id in mine)) mine[id] = e.at[0]; }
      else delete mine[id];
    }
    // Courses' looks are applied only where the other side's value just won, so a restored backup is never undone by an older value.
    if (root.NexusLookSync && changed) root.NexusLookSync.projectCourses(data, data.shared.values, host, new Set([...changed].map((x) => x.slice(0, x.lastIndexOf('|')))));
    if (root.NexusTaskSync) root.NexusTaskSync.project(data, changed && keysIn(changed, 'tk:'));
    if (root.NexusKeepSync) root.NexusKeepSync.project(data, host, changed && keysIn(changed, 'me:'));
  }

  const keysIn = (slots, start) => new Set([...slots].filter((x) => x.startsWith(start)).map((x) => x.slice(0, x.lastIndexOf('|'))));
  /** Stamps what was just ticked, unticked or starred. `before` is { completed, starred } as they were. */
  function capture(data, before, host, replica, now) {
    if (tracks(data.shared) && before.tasks && root.NexusTaskSync) root.NexusTaskSync.capture(data.shared.values, before.tasks, data.tasks || {}, replica, now);
    if (!tracks(data.shared)) return;
    if (before.kept && root.NexusKeepSync) root.NexusKeepSync.capture(data.shared.values, before.kept, data, replica, now);
    let seen = newest(data.shared.values);
    const changed = [];
    for (const [field, name] of Object.entries(MARKS)) {
      const was = before[name] || {}, have = data[name] || {};
      for (const id of new Set([...Object.keys(was), ...Object.keys(have)])) {
        const is = id in have;
        const key = keyFor(host, id);
        if ((id in was) === is || !key) continue;
        const mine = data.shared.values[key + '|' + field];
        if (mine && mine.v === is) continue;
        const at = nextStamp(seen, replica, now);
        seen = at;
        changed.push({ key, field, value: is, at });
      }
    }
    merge(data.shared.values, changed);
  }

  /** The marks already here, stamped with when they were made. Only what is set: a missing mark says nothing. */
  const enrolment = (data, host, replica) => Object.entries(MARKS).flatMap(([field, name]) => Object.entries(data[name] || {})
    .map(([id, at]) => ({ key: keyFor(host, id), field, value: true, at: [Math.max(0, Math.round(Number(at)) || 0), 0, replica] }))
    .filter((w) => w.key));

  /**
   * Takes in what Nexus Desk has saved. Returns the marks where both sides had changed since they last agreed and
   * disagreed, with the one that was kept.
   */
  function absorbInto(values, wires, { agree = true } = {}) {
    const overridden = [], changed = new Set();
    for (const w of wires) {
      const mine = values[slot(w)], was = mine && mine.at;
      if (mine && mine.base && compare(mine.at, mine.base) !== 0 && compare(w.at, mine.base) !== 0 && compare(w.at, mine.at) !== 0
        && JSON.stringify(w.value) !== JSON.stringify(mine.v)) overridden.push({ key: w.key, field: w.field, kept: compare(w.at, mine.at) > 0 ? w.value : mine.v, mine: mine.v, theirs: w.value, mineAt: mine.at, theirsAt: w.at });
      merge(values, [w]);
      const now = values[slot(w)];
      if (now) { if (agree) now.base = w.at; if (!was || compare(was, now.at) !== 0) changed.add(slot(w)); }
    }
    overridden.changed = changed;
    return overridden;
  }
  /** `agree` false: from another device. Only Nexus Desk's own answer says what Nexus Desk has. */
  function absorb(data, host, wires, how) {
    const both = how && how.agree === false && root.NexusKeepSync ? root.NexusKeepSync.rescue(data.shared.values, wires) : [];       // Nexus Desk looks after its own
    const overridden = absorbInto(data.shared.values, [...wires, ...both], how);
    project(data, host, overridden.changed);
    return overridden;
  }

  root.NexusSync = { tracks, pageLength, PROTOCOL, MAX_FUTURE, isStamp, empty, compare, nextStamp, keyFor, idOf, isValid, merge, outgoing, pending, sanitize, project, capture, enrolment, absorb, absorbInto };
})(globalThis);
