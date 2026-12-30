// How a course's own look (colour, nickname, icon, pin, order, cover) and the student's appearance (the active theme,
// its tweaks, saved theme presets) travel between Nexus Desk and the extension. Sync protocol 3. Same small stamped
// values as sync.js and calsync.js; Shared/Sources/NexusCore/Sync/AppearanceValues.swift is the Desk copy and
// Contracts/look-sync-vectors.json is run by both. See docs/sync.md ("Looks and presets").
//
//   course  key crs:<school>/<course number>   fields: color nickname icon pinned hidden order cover coverStyle coverHeight coverArt
//   look    key app:look                       fields: theme accent density fontScale starred zone, and tweaks:<theme id>
//   preset  key pre:<theme id>                 fields: name theme deleted
//
// Merge rules (every field keeps the value with the newer stamp):
//   * An unset value is null, so clearing a nickname or a cover is a value like any other.
//   * A preset is never hard-deleted: `deleted` is a field, so a deletion travels and can be undone by a later stamp.
//   * A preset edited on both sides while apart keeps the later edit; the other is offered back as a copy (see conflicts).
//   * Layout preferences (sidebar, panel order, density of a window) are per product and never travel.
(function (root) {
  'use strict';
  const U = root.NexusUtil, T = root.NexusThemes, C = root.NexusCalSync, S = root.NexusSync;

  const COURSE_FIELDS = ['color', 'nickname', 'icon', 'pinned', 'hidden', 'order', 'cover', 'coverStyle', 'coverHeight', 'coverArt'];
  const LOOK_SCALARS = ['theme', 'accent', 'density', 'fontScale', 'backgroundArt', 'starred', 'zone'];
  /**
   * What stays on a device that looks its own way (`settings.share`): the theme with everything done to it, or the courses' pictures. Values of
   * the other devices are still kept while apart, only not shown, so taking them again later needs nothing sent.
   */
  const ART_FIELDS = ['cover', 'coverStyle', 'coverHeight', 'coverArt'], THEME_FIELDS = ['theme', 'accent', 'density', 'fontScale', 'backgroundArt'];
  const isArt = (f) => ART_FIELDS.includes(f), isTheme = (f) => THEME_FIELDS.includes(f) || f.startsWith('tweaks:');
  const without = (o, no) => Object.fromEntries(Object.entries(o).filter(([f]) => !no(f)));
  const themeApart = (s) => !!(s && s.share && s.share.theme === false);
  const ID = /^[a-zA-Z0-9_-]{1,40}$/;
  const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));
  const orNull = (v) => (v === '' || v === undefined ? null : v);

  // ---------- keys
  const courseKey = (host, id) => (/^\d{4,20}$/.test(String(id)) ? `crs:${String(host).toLowerCase()}/${id}` : null);
  const courseIdOf = (key, host) => { const m = /^crs:([^/]+)\/(\d{4,20})$/.exec(String(key)); return m && m[1] === String(host).toLowerCase() ? m[2] : null; };
  const LOOK_KEY = 'app:look';
  const presetKey = (id) => (ID.test(String(id)) ? 'pre:' + id : null);
  const kindOf = (key) => (/^crs:/.test(key) ? 'course' : key === LOOK_KEY ? 'look' : /^pre:/.test(key) ? 'preset' : null);

  // ---------- courses
  /** A course's own look as fields. Unset things are null. Only pictures that can be named on the wire are sent. */
  function courseFields(c) {
    const I = root.NexusImages;
    const cover = typeof c.cover === 'string' && (I.ASSET_RE.test(c.cover) || /^lib:[a-z0-9-]{1,60}$/.test(c.cover) || c.cover.startsWith('https://')) ? c.cover : null;
    return {
      color: c.color ? String(c.color).toLowerCase() : null, nickname: orNull(c.nickname), icon: orNull(c.icon), pinned: c.pinned === true, hidden: c.hidden === true,
      order: c.order === undefined ? null : c.order, cover, coverStyle: cover ? I.sanitizeStyle(c.coverStyle) : null,
      coverHeight: c.coverHeight === undefined ? null : c.coverHeight,
      // a picture Desk can show for a library or web cover: a checked copy, named by its content (see NexusCoverArt)
      coverArt: cover && !I.ASSET_RE.test(cover) && I.ASSET_RE.test(c.coverArt || '') && c.coverArtOf === cover ? c.coverArt : null,
    };
  }
  /** Writes the fields that have arrived into one stored course (the rest of it is left as it is). */
  function applyCourse(c, v) {
    const I = root.NexusImages;
    if ('color' in v) c.color = v.color === null ? '' : (T.normaliseColor(v.color) || '');
    if ('nickname' in v) c.nickname = v.nickname === null ? '' : String(v.nickname).slice(0, 60);
    if ('icon' in v) c.icon = v.icon === null ? '' : String(v.icon).slice(0, 4);
    if ('pinned' in v) c.pinned = v.pinned === true;
    if ('hidden' in v) c.hidden = v.hidden === true;
    if ('order' in v) c.order = U.num(v.order);
    if ('cover' in v) c.cover = v.cover === null ? '' : String(v.cover);
    if ('coverStyle' in v && v.coverStyle) c.coverStyle = I.sanitizeStyle(v.coverStyle);
    if ('coverArt' in v) { c.coverArt = v.coverArt === null ? '' : String(v.coverArt); c.coverArtOf = c.coverArt ? c.cover : ''; }
    if ('coverHeight' in v) c.coverHeight = U.num(v.coverHeight) === null ? null : U.clamp(Math.round(v.coverHeight), 60, 320);
    return c;
  }
  const blankCourse = () => ({ nickname: '', color: '', icon: '', pinned: false, hidden: false, order: null, cover: '', coverStyle: root.NexusImages.sanitizeStyle(), coverHeight: null, coverArt: '', coverArtOf: '' });

  /** Stamps what changed in the courses' own looks. `before`/`after` are `data.courses`. Returns the stamped values. */
  function captureCourses(store, host, before, after, replica, now, artApart = false) {
    const changed = [];
    for (const id of new Set([...Object.keys(before || {}), ...Object.keys(after || {})])) {
      const key = courseKey(host, id); if (!key) continue;
      const a = before && before[id], b = after && after[id];
      if (JSON.stringify(a) === JSON.stringify(b)) continue;
      changed.push(...C.capture(S, store, key, a ? { ...a } : null, b ? { ...b } : null, artApart ? (c) => without(courseFields(c), isArt) : courseFields, replica, now));
    }
    return changed;
  }
  /** Makes `data.courses` agree with the stored course values. */
  function projectCourses(data, values, host, only) {
    const things = {};
    for (const [slot, e] of Object.entries(values)) {
      const cut = slot.lastIndexOf('|'), key = slot.slice(0, cut);
      if (kindOf(key) !== 'course') continue;
      const id = courseIdOf(key, host); if (!id || (only && !only.has(key))) continue;
      if (data.artApart && isArt(slot.slice(cut + 1))) continue;
      (things[id] = things[id] || {})[slot.slice(cut + 1)] = e.v;
    }
    for (const [id, v] of Object.entries(things)) { const c = data.courses[id] || blankCourse(); data.courses[id] = applyCourse(c, v); }
  }

  // ---------- the active look and saved presets (settings)
  /** Starred artwork by its library id, and starred themes as theme:<id>. Null when nothing is starred. */
  const starredOf = (m) => { const l = [...((m && m.favorites) || []), ...((m && m.themes) || []).map((id) => 'theme:' + id)].slice(0, 200); return l.length ? l : null; };
  function lookFields(s) {
    const o = s.overrides || {}, f = {
      theme: s.themeId || null, accent: orNull(o.accent), density: orNull(o.density), fontScale: o.fontScale === undefined ? null : o.fontScale,
      starred: starredOf(s.media),
      zone: (s.sync && s.sync.timeZone) || null,
    };
    for (const [id, tw] of Object.entries(s.themeTweaks || {})) f['tweaks:' + id] = clone(tw);
    return f;
  }
  const presetTheme = (t) => { const o = JSON.parse(T.exportTheme ? T.exportTheme(t) : '{}'); delete o.name; delete o.about; return o; };      // where a theme came from stays with this browser's copy
  const presetFields = (t) => ({ name: t.name, theme: presetTheme(t), deleted: false });

  /** Stamps what changed between two states of the settings: the active look and every saved preset. */
  function captureSettings(store, before, after, replica, now, { keepPresets = false } = {}) {
    const changed = [];
    changed.push(...C.capture(S, store, LOOK_KEY, before ? { ...before } : null, after ? { ...after } : null, themeApart(before) || themeApart(after) ? (s) => without(lookFields(s), isTheme) : lookFields, replica, now));
    const had = new Map(((before && before.customThemes) || []).map((t) => [t.id, t])), has = new Map(((after && after.customThemes) || []).map((t) => [t.id, t]));
    for (const id of new Set([...had.keys(), ...has.keys()])) {
      const key = presetKey(id); if (!key) continue;
      const a = had.get(id), b = has.get(id);
      if (a && b && JSON.stringify(a) === JSON.stringify(b)) continue;
      const gone = a && !b;
      if (gone && keepPresets) continue;   // a reset of the settings never deletes a saved preset, here or on the other side
      changed.push(...C.capture(S, store, key, a || null, gone ? null : b, (t) => (t ? presetFields(t) : {}), replica, now));
      if (gone) changed.push(...C.capture(S, store, key, null, { ...a, __deleted: true }, () => ({ deleted: true }), replica, now));
    }
    return changed;
  }
  /** Together again, with this device's look for all of them: whatever differs from what the others hold is a choice made now. */
  function give(store, key, fields, only, replica, now) {
    const held = {}; for (const [slot, e] of Object.entries(store.values)) { const cut = slot.lastIndexOf('|'); if (slot.slice(0, cut) === key && only(slot.slice(cut + 1))) held[slot.slice(cut + 1)] = e.v; }
    const mine = Object.fromEntries(Object.entries(fields).filter(([f]) => only(f)));
    return C.capture(S, store, key, held, mine, (x) => x, replica, now);
  }
  const giveTheme = (store, settings, replica, now) => give(store, LOOK_KEY, lookFields(settings), isTheme, replica, now);
  const giveArt = (store, host, courses, replica, now) => Object.entries(courses || {}).flatMap(([id, c]) => { const key = courseKey(host, id); return key ? give(store, key, courseFields(c), isArt, replica, now) : []; });
  /** Whether the other devices look different, so that coming together again needs an answer. */
  const differs = (values, key, fields, only) => Object.entries(values).some(([slot, e]) => { const cut = slot.lastIndexOf('|'), f = slot.slice(cut + 1); return slot.slice(0, cut) === key && only(f) && JSON.stringify(e.v) !== JSON.stringify(fields[f] === undefined ? null : fields[f]); });
  const themeDiffers = (values, settings) => differs(values, LOOK_KEY, lookFields(settings), (f) => isTheme(f) && f !== 'backgroundArt');
  const artDiffers = (values, host, courses) => Object.keys(values).some((slot) => { const key = slot.slice(0, slot.lastIndexOf('|')), id = courseIdOf(key, host); return !!id && slot.endsWith('|cover') && differs(values, key, courseFields((courses || {})[id] || blankCourse()), (f) => f === 'cover'); });
  /**
   * Saved themes that arrived from Nexus Desk and are not here only because the limit is reached: their ids and the value slots to
   * look at again once there is room. Nothing is dropped for good; the person is told how many are waiting.
   */
  function presetsWaiting(settings, values) {
    const have = new Set((settings.customThemes || []).map((t) => t.id)), by = {};
    for (const [slot, e] of Object.entries(values || {})) {
      const cut = slot.lastIndexOf('|'), key = slot.slice(0, cut);
      if (kindOf(key) !== 'preset') continue;
      (by[key.slice(4)] = by[key.slice(4)] || {})[slot.slice(cut + 1)] = e.v;
    }
    const ids = [];
    for (const [id, v] of Object.entries(by)) {
      if (have.has(id) || v.deleted === true || typeof v.name !== 'string' || !U.isObject(v.theme)) continue;
      if (T.validate({ ...v.theme, format: 'nexus-theme', version: 2, id, name: v.name }).ok) ids.push(id);
    }
    const slots = new Set(); for (const id of ids) for (const f of ['name', 'theme', 'deleted']) slots.add('pre:' + id + '|' + f);
    return { ids: ids.sort(), slots };
  }
  /** Settings with the stored look values applied. Nothing is written; the caller saves what comes back. */
  function projectSettings(settings, values, changed) {
    const out = clone(settings), look = {}, presets = {};
    for (const [slot, e] of Object.entries(values)) {
      const cut = slot.lastIndexOf('|'), key = slot.slice(0, cut), field = slot.slice(cut + 1), kind = kindOf(key);
      if (kind === 'look') { if (themeApart(settings) && isTheme(field)) continue; if (!changed || changed.has(slot)) look[field] = e.v; }
      else if (kind === 'preset') { const p = presets[key.slice(4)] = presets[key.slice(4)] || {}; p[field] = e.v; if (changed && changed.has(slot)) p.__hit = true; }
    }
    if (typeof look.theme === 'string') out.themeId = look.theme;
    out.overrides = out.overrides || {};
    for (const [f, k] of [['accent', 'accent'], ['density', 'density'], ['fontScale', 'fontScale']]) if (f in look) { if (look[f] === null) delete out.overrides[k]; else out.overrides[k] = look[f]; }
    // Null means "work it out here", which is each product's own business: it clears nothing on the other side.
    if (typeof look.zone === 'string') out.sync = { ...(out.sync || {}), timeZone: look.zone };
    if ('starred' in look) { const l = look.starred || []; out.media = { ...(out.media || {}), favorites: l.filter((x) => !x.startsWith('theme:')), themes: l.filter((x) => x.startsWith('theme:')).map((x) => x.slice(6)) }; }
    out.themeTweaks = out.themeTweaks || {};
    for (const [f, v] of Object.entries(look)) if (f.startsWith('tweaks:')) { const id = f.slice(7); if (v === null) delete out.themeTweaks[id]; else out.themeTweaks[id] = v; }
    const list = (out.customThemes || []).slice();
    for (const [id, v] of Object.entries(presets)) {
      if (changed && !v.__hit) continue;
      const at = list.findIndex((t) => t.id === id);
      if (v.deleted === true) { if (at >= 0) list.splice(at, 1); continue; }
      if (typeof v.name !== 'string' || !U.isObject(v.theme)) continue;
      const r = T.validate({ ...v.theme, format: 'nexus-theme', version: 2, id, name: v.name });
      if (!r.ok) continue;
      if (at >= 0) list[at] = list[at].about ? { ...r.theme, about: list[at].about } : r.theme; else if (list.length < T.MAX_CUSTOM) list.push(r.theme);
    }
    out.customThemes = list;
    return out;
  }

  /** Stamps every course look and preset that is already here (the first connection), at their own times. */
  function enrolment(data, settings, host, replica, at) {
    const out = [], put = (key, f) => { for (const [field, value] of Object.entries(f)) if (value !== null && value !== false) out.push({ key, field, value, at: [at, 0, replica] }); };
    for (const [id, c] of Object.entries(data.courses || {})) { const key = courseKey(host, id); if (key) put(key, data.artApart ? without(courseFields(c), isArt) : courseFields(c)); }
    if (settings) {
      // The theme everybody starts with was not chosen by anybody: it must not take the place of one chosen on the other side.
      const f = { ...lookFields(settings), theme: settings.themeId === 'system' ? null : settings.themeId || null };
      put(LOOK_KEY, themeApart(settings) ? without(f, isTheme) : f);
      for (const t of settings.customThemes || []) { const key = presetKey(t.id); if (key) put(key, presetFields(t)); }
    }
    return out;
  }

  /**
   * What the dashboard shows for a course when nothing was chosen: its own colour and a default pixel-art scene (a `lib:px-` cover
   * and the scene's animated picture). Sent in both the live exchange and the test snapshot, stamped at time 0: they fill an
   * empty slot in Nexus Desk and lose to any choice made on either side. Nothing is stored on this side, so a default never
   * becomes a choice. `defaults` is what the dashboard resolved ({id: {color, art}}); `artIds` names each scene's picture.
   */
  function defaultValues(data, host, defaults, replica, artIds, backgroundArt) {
    const out = [], at = [0, 0, replica];
    // The page background is the extension's own and Desk never edits it, so it travels as a real, strictly rising stamp (the time it
    // changed), not as a stamp-0 default: replacing it, removing it (null) or switching back to an earlier picture is never refused
    // as an equal or older value. `backgroundArt` is { id, at }; `at` is 0 until a background has ever been reported.
    const bg = U.isObject(backgroundArt) ? backgroundArt : {};
    if (Number.isInteger(bg.at) && bg.at > 0) out.push({ key: LOOK_KEY, field: 'backgroundArt', value: /^[a-f0-9]{24}$/.test(bg.id || '') ? 'asset:' + bg.id : null, at: [bg.at, 0, replica] });
    if (!U.isObject(defaults)) return out;
    for (const [id, d] of Object.entries(defaults).slice(0, 80)) {
      const key = courseKey(host, id); if (!key || !U.isObject(d)) continue;
      const mine = (data.courses || {})[id] || {};
      if (!mine.color && HEX.test(d.color || '')) out.push({ key, field: 'color', value: String(d.color).toLowerCase(), at });
      const cover = mine.cover || '';
      const scene = !cover && /^px-[a-z0-9-]{1,40}$/.test(d.art || '') ? d.art : /^lib:px-[a-z0-9-]{1,40}$/.test(cover) ? cover.slice(4) : '';
      if (!cover && scene) out.push({ key, field: 'cover', value: 'lib:' + scene, at });
      const art = scene && !mine.coverArt && U.isObject(artIds) ? artIds[scene.slice(3)] : '';
      if (art && /^[a-f0-9]{24}$/.test(art)) out.push({ key, field: 'coverArt', value: 'asset:' + art, at });
    }
    return out;
  }

  /**
   * The scenes another copy of this extension (another browser, the phone) gives the courses nobody chose a picture for, where they came out on
   * top of ours: taken over, so a course looks the same everywhere. A picture of the student's own, or a default of our own, changes nothing.
   */
  function usualFrom(wires, host, data, replica) {
    const out = {};
    for (const w of wires || []) {
      if (w.field !== 'cover' || kindOf(w.key) !== 'course' || !Array.isArray(w.at) || w.at[0] !== 0 || w.at[2] === replica) continue;
      const id = courseIdOf(w.key, host), m = /^lib:px-([a-z0-9-]{1,40})$/.exec(w.value || '');
      if (id && m && !((data.courses || {})[id] || {}).cover && (data.art || {})[id] !== m[1]) out[id] = m[1];
    }
    return out;
  }

  // ---------- validation of what the other side sends
  const FIELD = /^[a-zA-Z][a-zA-Z0-9:._ -]{0,63}$/;
  const HEX = /^#[0-9a-fA-F]{6}$/;
  const small = (v, n) => JSON.stringify(v).length <= n;
  function isValid(w, host) {
    if (!w || typeof w.key !== 'string' || typeof w.field !== 'string' || !FIELD.test(w.field) || w.value === undefined || w.key.length > 80) return false;
    const kind = kindOf(w.key), v = w.value, str = (n) => v === null || (typeof v === 'string' && v.length <= n);
    if (kind === 'course') {
      if (!courseIdOf(w.key, host)) return false;
      switch (w.field) {
        case 'color': return v === null || HEX.test(v);
        case 'nickname': return str(60);
        case 'icon': return str(8);
        case 'pinned': case 'hidden': return typeof v === 'boolean';
        case 'order': return v === null || (Number.isInteger(v) && v >= 0 && v <= 99999);
        case 'cover': return v === null || (typeof v === 'string' && v.length <= 2000 && (/^asset:[a-f0-9]{24}$/.test(v) || /^lib:[a-z0-9-]{1,60}$/.test(v) || v.startsWith('https://')));
        case 'coverStyle': return v === null || (U.isObject(v) && small(v, 400));
        case 'coverArt': return v === null || (typeof v === 'string' && /^asset:[a-f0-9]{24}$/.test(v));
        case 'coverHeight': return v === null || (typeof v === 'number' && v >= 60 && v <= 320);
        default: return false;
      }
    }
    if (kind === 'look') {
      if (w.field === 'theme') return v === null || (typeof v === 'string' && ID.test(v));
      if (w.field === 'accent') return v === null || HEX.test(v);
      if (w.field === 'density') return v === null || ['compact', 'comfortable', 'spacious'].includes(v);
      if (w.field === 'fontScale') return v === null || (typeof v === 'number' && v >= 0.8 && v <= 1.5);
      if (w.field === 'starred') return v === null || (Array.isArray(v) && v.length <= 200 && v.every((x) => typeof x === 'string' && /^(theme:)?[a-zA-Z0-9_-]{1,60}$/.test(x)));
      if (w.field === 'zone') return v === null || (typeof v === 'string' && v.length <= 64 && /^[A-Za-z_]+(\/[A-Za-z0-9_+-]+){1,2}$/.test(v));
      if (w.field === 'backgroundArt') return v === null || (typeof v === 'string' && /^asset:[a-f0-9]{24}$/.test(v));
      return /^tweaks:[a-zA-Z0-9_-]{1,40}$/.test(w.field) && (v === null || (U.isObject(v) && small(v, 8000)));
    }
    if (kind === 'preset') {
      if (!ID.test(w.key.slice(4))) return false;
      if (w.field === 'name') return typeof v === 'string' && v.length > 0 && v.length <= 60;
      if (w.field === 'deleted') return typeof v === 'boolean';
      if (w.field === 'theme') return U.isObject(v) && small(v, 20000);
      return false;
    }
    return false;
  }

  root.NexusLookSync = { PROTOCOL: 3, COURSE_FIELDS, LOOK_SCALARS, LOOK_KEY, courseKey, courseIdOf, presetKey, kindOf, courseFields, applyCourse, blankCourse, captureCourses,
    projectCourses, usualFrom, defaultValues, lookFields, presetFields, captureSettings, projectSettings, presetsWaiting, enrolment, isValid, giveTheme, giveArt, themeDiffers, artDiffers };
})(globalThis);
