// Settings: one validated object. Anything unknown or out of range falls back to the default, so a damaged or
// hand-edited value can never leave the extension unusable.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const MODES = ['classic', 'enhanced', 'redesigned'];
  const FEATURES = ['navigation', 'courseAppearance', 'assignments', 'search', 'bookmarks', 'notes', 'grades', 'gradeHistory', 'notifications', 'desk'];
  const SECTIONS = ['upcoming', 'overdue', 'recentGrades', 'courses', 'bookmarks', 'recent'];
  const PANELS = ['todo', 'week', 'grades', 'courses'];
  // Where the panels stand until the student moves one: [wide column, narrow column]. Courses First keeps the courses in the wide one.
  const ARRANGED = { day: [['courses'], ['todo', 'week', 'grades']], courses: [['courses'], ['todo', 'week', 'grades']] };

  const DEFAULTS = Object.freeze({
    v: 1,
    onboarded: false,
    agreement: { v: 0, at: 0 },   // the explanation of what Nexus reads that was agreed to. 0: nothing is read (NexusUtil.agreement)
    modeChangedAt: 0,         // set whenever the student picks a mode, so a pick always takes effect, even after "Show original"
    design: 15,               // which design the standard sizes belong to: 1.5.0 made the standard cover taller, and a standard one from before follows
    seenVersion: '',          // the version whose "What's new" the student has seen or dismissed (empty: not yet)
    onboardingStep: 0,        // where the welcome tour is; kept so changing a theme never restarts it
    enabled: true,            // master switch: off leaves Schoology exactly as the school made it
    safeMode: false,          // on: no interface changes at all, data kept
    mode: 'enhanced',
    themeId: 'system',
    overrides: {},
    customThemes: [],
    themeTweaks: {},          // what you changed on a theme, kept per theme so switching loses nothing
    palettes: [],             // your own colour sets
    courseColors: { recent: [] },   // colours chosen with the custom picker, newest first (#rrggbb)
    media: { favorites: [], recent: [], themes: [] },   // covers from the built-in library
    features: { navigation: true, courseAppearance: true, assignments: true, search: true, bookmarks: true, notes: true, grades: true,
      gradeHistory: false, notifications: false, desk: false },
    deskShare: { grades: false },     // what is shown to Nexus Desk beyond done marks and looks. Off until the student turns it on.
    dashboard: { layout: '', order: SECTIONS, hidden: [], density: 'comfortable', coverHeight: 132, flip: false, off: [], defaultArt: '', showCodes: false, showGpa: false, showPeriod: true, cardDetail: 'next', arrange: {} },   // arrange: { day | courses: [[wide], [narrow]] }, only once a panel was moved
    voice: 'friendly',        // friendly | plain: whether Home opens with a sentence or with the date
    nav: { hidden: [], layout: 'full' },          // layout: full | compact | hidden. It changes nothing about the look.
    notifications: { hideValues: true },
    gpa: { levels: { honors: 0.5, ap: 1 } },
    grades: { display: 'original', hidden: false, cards: true },    // display: original | percent | letter | both. hidden: covered on every Nexus screen; cards: shown on course cards. How grades look, nothing more: reading, history and sharing go on
    clashSeen: false,         // the note about another extension that also restyles Schoology was dismissed
    share: { theme: true, art: true },   // whether this browser follows, and is followed in, its theme and its courses' pictures; about this browser, so it never travels
    sync: { auto: true, index: true, timeZone: '' },   // auto: look for courses and recent work when Schoology opens; index: slowly read older materials in the background
    images: { speed: 1, remote: false, animate: 'system', covers: 'everywhere' },   // remote: pictures from the internet are off until the student allows them
    page: { rounded: true, zoom: 1, schoolLogo: false, schoolBar: false },   // how Schoology's own pages are dressed in Enhanced and Redesigned
    graph: { course: '', range: 'all', from: '', to: '', axis: 'auto', hidden: [] },   // how the grade history chart was last set
    disabledPages: [],        // page kinds where the student turned the redesign off
  });

  const clone = (v) => JSON.parse(JSON.stringify(v));

  /** A stored arrangement with every panel in it exactly once, or null. A panel it does not know of stands where it always did. */
  function arranged(input, layout) {
    if (!Array.isArray(input) || input.length !== 2 || !input.every(Array.isArray)) return null;
    const seen = new Set(), out = input.map((col) => col.filter((id) => PANELS.includes(id) && !seen.has(id) && seen.add(id)));
    ARRANGED[layout].forEach((col, i) => { for (const id of col) if (!seen.has(id)) { seen.add(id); out[i].push(id); } });
    return out;
  }
  /** The Home panels in their two columns, as the student left them. */
  const arrangement = (settings) => { const l = homeLayout(settings); return (settings.dashboard.arrange[l] || ARRANGED[l]).map((col) => [...col]); };
  /** The arrangement after one panel went up, down or to the other column. */
  function movePanel(settings, id, how) {
    const a = arrangement(settings), c = a[0].includes(id) ? 0 : 1, at = a[c].indexOf(id);
    if (at < 0) return a;
    a[c].splice(at, 1);
    if (how === 'across') a[1 - c].push(id); else a[c].splice(U.clamp(at + (how === 'up' ? -1 : 1), 0, a[c].length), 0, id);
    return a;
  }

  function sanitize(input) {
    const s = U.isObject(input) ? input : {};
    const out = clone(DEFAULTS);
    out.onboarded = s.onboarded === true;
    out.agreement = U.agreement(s);
    out.modeChangedAt = Number.isFinite(s.modeChangedAt) && s.modeChangedAt > 0 ? Math.floor(s.modeChangedAt) : 0;
    out.seenVersion = typeof s.seenVersion === 'string' && /^[\w.-]{1,20}$/.test(s.seenVersion) ? s.seenVersion : '';
    out.onboardingStep = Number.isInteger(s.onboardingStep) ? U.clamp(s.onboardingStep, 0, 6) : 0;
    out.enabled = s.enabled !== false;
    out.safeMode = s.safeMode === true;
    if (MODES.includes(s.mode)) out.mode = s.mode;
    if (typeof s.themeId === 'string' && /^[a-z0-9-_]{1,40}$/i.test(s.themeId)) out.themeId = s.themeId;
    if (U.isObject(s.overrides)) {
      if (root.NexusThemes && root.NexusThemes.normaliseColor(s.overrides.accent)) out.overrides.accent = root.NexusThemes.normaliseColor(s.overrides.accent);
      if (['compact', 'comfortable', 'spacious'].includes(s.overrides.density)) out.overrides.density = s.overrides.density;
      if (U.num(s.overrides.fontScale) !== null) out.overrides.fontScale = U.clamp(s.overrides.fontScale, 0.8, 1.5);
    }
    if (Array.isArray(s.customThemes) && root.NexusThemes) {
      out.customThemes = s.customThemes.slice(0, root.NexusThemes.MAX_CUSTOM).map((t) => root.NexusThemes.validate({ ...t, id: t && t.id })).filter((r) => r.ok).map((r) => r.theme);
    }
    const T = root.NexusThemes;
    if (U.isObject(s.themeTweaks) && T) for (const [id, t] of Object.entries(s.themeTweaks).slice(0, 60)) {
      const kept = /^[a-z0-9-_]{1,40}$/i.test(id) ? T.tweaks(t) : {};
      if (Object.keys(kept).length) out.themeTweaks[id] = kept;
    }
    if (Array.isArray(s.palettes) && T) out.palettes = s.palettes.filter((p) => U.isObject(p) && /^[a-z0-9-_]{1,40}$/i.test(String(p.id))).slice(0, 30)
      .map((p) => ({ id: String(p.id), name: String(p.name || 'Palette').replace(/[\u0000-\u001f<>]/g, '').slice(0, 40) || 'Palette', colors: T.tweaks({ colors: p.colors }).colors || {} }));
    if (U.isObject(s.courseColors) && Array.isArray(s.courseColors.recent)) out.courseColors.recent = [...new Set(s.courseColors.recent.map((c) => (T && T.normaliseColor ? T.normaliseColor(c) : null)).filter(Boolean))].slice(0, 8);
    if (U.isObject(s.media)) for (const k of ['favorites', 'recent', 'themes']) if (Array.isArray(s.media[k]))
      out.media[k] = [...new Set(s.media[k].filter((x) => typeof x === 'string' && /^[a-z0-9-_]{1,60}$/i.test(x)))].slice(0, k === 'recent' ? 24 : 150);
    if (U.isObject(s.features)) for (const f of FEATURES) if (typeof s.features[f] === 'boolean') out.features[f] = s.features[f];
    if (U.isObject(s.deskShare) && typeof s.deskShare.grades === 'boolean') out.deskShare.grades = s.deskShare.grades;
    if (U.isObject(s.share)) for (const k of ['theme', 'art']) out.share[k] = s.share[k] !== false;
    if (U.isObject(s.dashboard)) {
      if (['day', 'courses'].includes(s.dashboard.layout)) out.dashboard.layout = s.dashboard.layout;
      if (Array.isArray(s.dashboard.order)) {
        const seen = new Set(); const o = [];
        for (const k of s.dashboard.order) if (SECTIONS.includes(k) && !seen.has(k)) { seen.add(k); o.push(k); }
        out.dashboard.order = [...o, ...SECTIONS.filter((k) => !seen.has(k))];
      }
      if (Array.isArray(s.dashboard.hidden)) out.dashboard.hidden = [...new Set(s.dashboard.hidden.filter((k) => SECTIONS.includes(k)))];
      // home panels you have switched off, and whether courses without a picture get artwork ('') or colour lines
      if (Array.isArray(s.dashboard.off)) out.dashboard.off = [...new Set(s.dashboard.off.filter((x) => PANELS.includes(x)))];
      if (U.isObject(s.dashboard.arrange)) for (const l of Object.keys(ARRANGED)) { const a = arranged(s.dashboard.arrange[l], l); if (a && JSON.stringify(a) !== JSON.stringify(ARRANGED[l])) out.dashboard.arrange[l] = a; }
      if (s.dashboard.flip === true) out.dashboard.flip = true;
      if (s.dashboard.defaultArt === 'lines') out.dashboard.defaultArt = 'lines';
      if (['compact', 'comfortable'].includes(s.dashboard.density)) out.dashboard.density = s.dashboard.density;
      if (Number.isFinite(s.dashboard.coverHeight) && !(s.design !== 15 && s.dashboard.coverHeight === 112)) out.dashboard.coverHeight = Math.min(320, Math.max(60, Math.round(s.dashboard.coverHeight)));
      if (typeof s.dashboard.showCodes === 'boolean') out.dashboard.showCodes = s.dashboard.showCodes;
      if (typeof s.dashboard.showGpa === 'boolean') out.dashboard.showGpa = s.dashboard.showGpa;
      if (['next', 'tasks', 'none'].includes(s.dashboard.cardDetail)) out.dashboard.cardDetail = s.dashboard.cardDetail;
      if (typeof s.dashboard.showPeriod === 'boolean') out.dashboard.showPeriod = s.dashboard.showPeriod;
    }
    if (s.voice === 'plain') out.voice = 'plain';
    if (U.isObject(s.nav) && ['full', 'compact', 'hidden'].includes(s.nav.layout)) out.nav.layout = s.nav.layout;
    if (U.isObject(s.nav) && Array.isArray(s.nav.hidden)) out.nav.hidden = [...new Set(s.nav.hidden.filter((k) => typeof k === 'string' && /^[a-z0-9-]{1,30}$/.test(k)))].slice(0, 30);
    if (U.isObject(s.notifications)) out.notifications.hideValues = s.notifications.hideValues !== false;
    if (U.isObject(s.gpa) && U.isObject(s.gpa.levels)) {
      for (const [k, v] of Object.entries(s.gpa.levels)) if (/^[a-z0-9]{1,12}$/i.test(k) && U.num(v) !== null) out.gpa.levels[k] = U.clamp(v, 0, 2);
    }
    if (U.isObject(s.grades)) {
      if (['original', 'percent', 'letter', 'both'].includes(s.grades.display)) out.grades.display = s.grades.display;
      out.grades.hidden = s.grades.hidden === true; out.grades.cards = s.grades.cards !== false;
    }
    out.clashSeen = s.clashSeen === true;
    if (U.isObject(s.graph)) {
      const g = s.graph;
      if (typeof g.course === 'string' && /^(all|[\w-]{1,40})?$/.test(g.course)) out.graph.course = g.course;
      if (['all', '90', '30', 'custom'].includes(g.range)) out.graph.range = g.range;
      for (const k of ['from', 'to']) if (typeof g[k] === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(g[k])) out.graph[k] = g[k];
      if (['auto', 'percent', 'letter'].includes(g.axis)) out.graph.axis = g.axis;
      if (Array.isArray(g.hidden)) out.graph.hidden = [...new Set(g.hidden.filter((x) => typeof x === 'string' && /^[\w-]{1,40}$/.test(x)))].slice(0, 100);
    }
    if (U.isObject(s.sync)) {
      if (typeof s.sync.auto === 'boolean') out.sync.auto = s.sync.auto;
      if (typeof s.sync.index === 'boolean') out.sync.index = s.sync.index;
      // The school's time zone, only when you set one (an IANA name the browser knows).
      if (typeof s.sync.timeZone === 'string' && /^[A-Za-z_]+(\/[A-Za-z0-9_+\-]+){1,2}$/.test(s.sync.timeZone)) { try { new Intl.DateTimeFormat('en-US', { timeZone: s.sync.timeZone }); out.sync.timeZone = s.sync.timeZone; } catch (_) { /* unknown zone */ } }
    }
    if (U.isObject(s.images)) {
      out.images.remote = s.images.remote === true; if ([0.5, 1.6].includes(s.images.speed)) out.images.speed = s.images.speed;
      if (['system', 'always', 'hover', 'never'].includes(s.images.animate)) out.images.animate = s.images.animate;
      if (['everywhere', 'dashboard'].includes(s.images.covers)) out.images.covers = s.images.covers;
    }
    if (U.isObject(s.page)) {
      if (typeof s.page.rounded === 'boolean') out.page.rounded = s.page.rounded;
      if (typeof s.page.schoolBar === 'boolean') out.page.schoolBar = s.page.schoolBar;
      if (typeof s.page.schoolLogo === 'boolean') out.page.schoolLogo = s.page.schoolLogo;
      if (U.num(s.page.zoom) !== null) out.page.zoom = U.clamp(Math.round(s.page.zoom * 20) / 20, 0.85, 1.3);
    }
    if (Array.isArray(s.disabledPages)) out.disabledPages = s.disabledPages.filter((k) => /^[a-z-]{1,20}$/.test(k)).slice(0, 20);
    return out;
  }

  /** Which home screen to show. '' means nothing was chosen: see merge(). */
  const homeLayout = (settings) => settings.dashboard.layout || (settings.onboarded ? 'courses' : 'day');

  /** Is the interface allowed to change on this page right now? */
  const active = (settings, pageKind) => settings.enabled && !settings.safeMode && !(settings.disabledPages || []).includes(pageKind);

  /** Applies a partial change to settings. Objects merge one level at a time; arrays and values replace. Unsafe keys are ignored. */
  function merge(current, patch) {
    const bad = new Set(['__proto__', 'constructor', 'prototype']);
    const out = JSON.parse(JSON.stringify(current));
    if (!root.NexusUtil.isObject(patch)) return out;
    for (const key of Object.keys(patch)) {
      if (bad.has(key)) continue;
      const v = patch[key];
      if (root.NexusUtil.isObject(v) && root.NexusUtil.isObject(out[key]) && key !== 'overrides' && key !== 'themeTweaks') {
        for (const k of Object.keys(v)) if (!bad.has(k)) out[key][k] = v[k];
      } else out[key] = v;
    }
    // Someone new starts on Day Line. Someone who already used Nexus keeps the courses-first home until they choose.
    if (out.dashboard && !out.dashboard.layout && patch.onboarded !== undefined && !!patch.onboarded !== !!current.onboarded) out.dashboard.layout = current.onboarded ? 'courses' : 'day';
    return out;
  }

  /** What each look is called and does. */
  const MODE_INFO = {
    classic: ['Classic', 'Schoology looks exactly as your school made it. Nexus adds its tools (search, bookmarks, notes) in a small button.'],
    enhanced: ['Enhanced', 'Schoology keeps its layout. Nexus applies your theme to the page and adds the Nexus button, with the dashboard a click away.'],
    redesigned: ['Redesigned', 'Nexus adds a navigation bar and a course-card dashboard, and a header on course and assignment pages. Schoology’s own pages stay underneath, and the original is one click away.'],
  };

  root.NexusSettings = { MODES, MODE_INFO, FEATURES, SECTIONS, DEFAULTS, sanitize, merge, active, homeLayout, arrangement, movePanel };
})(globalThis);
