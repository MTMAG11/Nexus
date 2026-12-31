// Settings: one validated object. Anything unknown or out of range falls back to the default, so a damaged or
// hand-edited value can never leave the extension unusable.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const MODES = ['classic', 'enhanced', 'redesigned'];
  const FEATURES = ['navigation', 'courseAppearance', 'assignments', 'search', 'bookmarks', 'notes', 'grades', 'gradeHistory', 'notifications', 'desk'];
  const SECTIONS = ['upcoming', 'overdue', 'recentGrades', 'courses', 'bookmarks', 'recent'];
  const PANELS = ['schedule', 'progress', 'todo', 'week', 'grades', 'feedback', 'gpa', 'courses'];
  // Where the panels stand until the student moves one: [wide column, narrow column, across the top].
  const standard = () => [['courses'], ['progress', 'todo', 'week', 'grades', 'feedback', 'gpa'], ['schedule']];
  const ARRANGED = { day: standard(), courses: standard() };
  const DESIGN = 16;
  /** The places a student can go. The rest (Home, Settings, Customize, Feedback) is the way out of every arrangement and cannot be put away. */
  const PLACES = ['activity', 'courses', 'calendar', 'assignments', 'grades', 'search', 'library'];
  const HEAD = ['search', 'eye', 'art'];           // the buttons at the top of Home that can be put away
  const TODO = Object.freeze({ rows: 14, late: true, later: true, done: true, by: 'day' });
  const PROGRESS = Object.freeze({ ring: 'full', confetti: true, span: 'week', classes: false });      // ring: full | half | off; span: week | two | month (progress.js); classes: the classes listed with their counts
  const SOON = Object.freeze({ days: 7, as: 'days' });      // Upcoming deadlines: 7 or 14 days, as days | list
  const LOOKS = 8;                                  // how many earlier looks are kept
  /** What changing the theme can leave as it is, and the parts of a theme each of them means. */
  const KEEPS = { colors: ['colors', 'paint'], fonts: ['font', 'headingFont', 'fontScale', 'headingWeight', 'bodyWeight', 'tracking'], covers: ['covers'], background: ['background', 'texture'],
    cards: ['radius', 'cardRadius', 'cardShape', 'names', 'cardMin', 'borderWidth', 'shadow', 'surfaceAlpha', 'blur', 'control', 'skin'], nav: ['nav', 'tone', 'navWidth'], spacing: ['density', 'contentWidth', 'schedule'] };

  const DEFAULTS = Object.freeze({
    v: 1,
    onboarded: false,
    agreement: { v: 0, at: 0 },   // the explanation of what Nexus reads that was agreed to. 0: nothing is read (NexusUtil.agreement)
    modeChangedAt: 0,         // set whenever the student picks a mode, so a pick always takes effect, even after "Show original"
    design: DESIGN,           // which design the stored choices belong to: 1.5.0 (15) made the standard cover taller, 1.6.0 (16) made today's schedule a panel of its own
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
    dashboard: { layout: '', order: SECTIONS, hidden: [], density: 'comfortable', coverHeight: 132, flip: false, off: [], defaultArt: '', showCodes: false, showGpa: false, showFeedback: true, showPeriod: true, cardDetail: 'next', arrange: {},   // arrange: { day | courses: [[wide], [narrow], [top]] }, only once a panel was moved
      side: 'normal', bar: true, tint: true, gpaCard: '', form: 'cards', head: [], todo: TODO, progress: PROGRESS, soon: SOON },   // form: courses as cards or as a list; side: how wide the narrow column is; head: buttons put away; todo: what the To do list shows
    voice: 'friendly',        // friendly | plain: whether Home opens with a sentence or with the date
    nav: { hidden: [], order: [], layout: 'full', courses: 'pinned', tight: false },   // layout: full | compact | hidden. hidden: places kept under More; courses: none | pinned | all, as shortcuts
    keep: [],                 // what stays as it is when another theme is picked (KEEPS)
    looks: [],                // the looks before this one, newest first: { at, themeId, tweaks, dashboard, nav }
    notifications: { hideValues: true },
    gpa: { levels: { honors: 0.5, ap: 1 } },
    grades: { display: 'original', hidden: false, cards: true },    // display: original | percent | letter | both. hidden: covered on every Nexus screen; cards: shown on course cards. How grades look, nothing more: reading, history and sharing go on
    studioLook: 'auto',       // Studio's own tools: light, dark, or as the theme beside them is
    clashSeen: false,         // the note about another extension that also restyles Schoology was dismissed
    share: { theme: true, art: true },   // whether this browser follows, and is followed in, its theme and its courses' pictures; about this browser, so it never travels
    sync: { auto: true, index: true, timeZone: '' },   // auto: look for courses and recent work when Schoology opens; index: slowly read older materials in the background
    images: { speed: 1, remote: false, animate: 'system', covers: 'everywhere' },   // remote: pictures from the internet are off until the student allows them
    page: { rounded: true, zoom: 1, schoolLogo: false, schoolBar: false },   // how Schoology's own pages are dressed in Enhanced and Redesigned
    graph: { course: '', range: 'all', from: '', to: '', axis: 'auto', hidden: [] },   // how the grade history chart was last set
    disabledPages: [],        // page kinds where the student turned the redesign off
  });

  const clone = (v) => JSON.parse(JSON.stringify(v));

  /** Its usual column when anything stands there, otherwise wherever its neighbors went: a new part never opens a column the student had emptied. */
  function place(out, col, id, n, i) {
    const near = [...col.slice(0, n).reverse().map((x) => [x, 1]), ...col.slice(n + 1).map((x) => [x, 0])], at = (cols) => { for (const [x, after] of near) for (const c of cols) if (c.includes(x)) { c.splice(c.indexOf(x) + after, 0, id); return true; } return false; };
    if (!n && out[i].length) out[i].unshift(id); else if (!(out[i].length ? at([out[i]]) : at(out))) out[i].push(id);
  }
  /** A stored arrangement with every panel in it exactly once, or null. A panel it does not know of stands where it always did. */
  function arranged(input, layout) {
    if (!Array.isArray(input) || (input.length !== 2 && input.length !== 3) || !input.every(Array.isArray)) return null;
    const seen = new Set(), out = [...input, ...(input.length === 2 ? [[]] : [])].map((col) => col.filter((id) => PANELS.includes(id) && !seen.has(id) && seen.add(id)));
    const late = ['progress', 'feedback'];      // parts later than the oldest stored arrangement: an arrangement without them is older than they are, not damaged
    for (const isLate of [false, true]) ARRANGED[layout].forEach((col, i) => col.forEach((id, n) => { if (seen.has(id) || late.includes(id) !== isLate) return; seen.add(id); if (isLate) place(out, col, id, n, i); else out[i].push(id); }));
    return out;
  }
  /** The Home panels in their two columns, as the student left them. */
  const arrangement = (settings) => { const l = homeLayout(settings); return (settings.dashboard.arrange[l] || ARRANGED[l]).map((col) => [...col]); };
  /** The arrangement after one panel went up, down, to the other column, or to a place: 'main', 'side' or 'top'. */
  function movePanel(settings, id, how) {
    const a = arrangement(settings), c = a.findIndex((col) => col.includes(id)), at = c < 0 ? -1 : a[c].indexOf(id);
    if (at < 0) return a;
    const to = { across: c === 0 ? 1 : 0, main: 0, side: 1, top: 2 }[how];
    if (to === c) return a;
    a[c].splice(at, 1);
    if (to !== undefined) a[to].push(id); else {
      // Past the panels that are switched off, so that one press is always one visible step.
      let i = at; const by = how === 'up' ? -1 : 1; do i += by; while (i >= 0 && i < a[c].length && !shows(settings, a[c][by < 0 ? i : i - 1]));
      a[c].splice(U.clamp(i, 0, a[c].length), 0, id);
    }
    return a;
  }
  /** Is this part of Home switched on? Today's schedule, GPA and Recently graded have switches of their own, because they are not simply on for everybody. */
  const shows = (settings, id) => (id === 'schedule' ? settings.dashboard.showPeriod : id === 'gpa' ? settings.dashboard.showGpa : id === 'feedback' ? settings.dashboard.showFeedback : !settings.dashboard.off.includes(id));
  /** The change of `dashboard` that puts a part away or brings it back. */
  const showPanel = (settings, id, on) => (id === 'schedule' ? { showPeriod: on } : id === 'gpa' ? { showGpa: on } : id === 'feedback' ? { showFeedback: on } : { off: on ? settings.dashboard.off.filter((x) => x !== id) : [...settings.dashboard.off.filter((x) => x !== id), id] });
  /** The change of `dashboard` that keeps an arrangement, for the layout in use. */
  const arrangePatch = (settings, a) => ({ arrange: { ...settings.dashboard.arrange, [homeLayout(settings)]: a } });

  /** Whole Homes to start from. They change what stands where and nothing else: no theme, no picture, no tool. */
  const HOMES = {
    recommended: { off: [], showPeriod: true, showGpa: false, showFeedback: true, flip: false, side: 'normal', form: 'cards', head: [], cardDetail: 'next', coverHeight: 132, arrange: null, todo: { ...TODO } },
    simple: { off: ['week', 'grades'], showPeriod: true, showGpa: false, showFeedback: false, flip: false, side: 'normal', form: 'list', head: ['art', 'eye'], cardDetail: 'next', coverHeight: 132, arrange: null, todo: { ...TODO, later: false } },
    planner: { off: ['grades'], showPeriod: true, showGpa: false, showFeedback: false, flip: false, side: 'normal', form: 'list', head: ['art'], cardDetail: 'none', coverHeight: 132, arrange: [['todo'], ['progress', 'week', 'courses', 'grades', 'feedback', 'gpa'], ['schedule']], todo: { ...TODO, rows: 40 } },
  };
  function homePatch(settings, id) { const { arrange, ...rest } = clone(HOMES[id]), l = homeLayout(settings), all = { ...settings.dashboard.arrange }; if (arrange) all[l] = arrange; else delete all[l]; return { ...rest, arrange: all }; }
  /** Which of them is on now, or ''. */
  const homeNow = (settings) => Object.keys(HOMES).find((id) => { const p = homePatch(settings, id), d = settings.dashboard, l = homeLayout(settings); return Object.keys(p).every((k) => (k === 'arrange' ? JSON.stringify(p.arrange[l] || ARRANGED[l]) === JSON.stringify(arrangement(settings)) : k === 'off' || k === 'head' ? String([...p[k]].sort()) === String([...d[k]].sort()) : JSON.stringify(p[k]) === JSON.stringify(d[k]))); }) || '';

  /** The places in the student's order. Ones the order does not know yet stand where they always did. */
  function placeOrder(settings) {
    const out = settings.nav.order.filter((id) => PLACES.includes(id));
    PLACES.forEach((id, i) => { if (out.includes(id)) return; const before = PLACES.slice(0, i).reverse().find((x) => out.includes(x)); out.splice(before ? out.indexOf(before) + 1 : 0, 0, id); });
    return out;
  }
  function movePlace(settings, id, by) { const o = placeOrder(settings), i = o.indexOf(id); if (i < 0) return o; o.splice(i, 1); o.splice(U.clamp(i + by, 0, o.length), 0, id); return o; }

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
      if (Array.isArray(s.dashboard.off)) out.dashboard.off = [...new Set(s.dashboard.off.filter((x) => PANELS.includes(x) && !['schedule', 'gpa', 'feedback'].includes(x)))];
      // Whoever keeps no to-do list on Home is not given a progress ring either; it is there to be switched on.
      if (s.dashboard.progress === undefined && out.dashboard.off.includes('todo')) out.dashboard.off = [...new Set([...out.dashboard.off, 'progress'])];
      if (U.isObject(s.dashboard.arrange)) for (const l of Object.keys(ARRANGED)) { const a = arranged(s.dashboard.arrange[l], l); if (a && JSON.stringify(a) !== JSON.stringify(ARRANGED[l])) out.dashboard.arrange[l] = a; }
      if (s.dashboard.flip === true) out.dashboard.flip = true;
      if (['first', 'last'].includes(s.dashboard.gpaCard)) out.dashboard.gpaCard = s.dashboard.gpaCard;      // the GPA as a card among the courses
      if (s.dashboard.tint === false) out.dashboard.tint = false;      // courses without a color of their own take the theme's, or keep the ones Nexus gives everywhere
      if (s.dashboard.bar === false) out.dashboard.bar = false;      // the side column beside the other pages, folded away
      if (s.dashboard.defaultArt === 'lines') out.dashboard.defaultArt = 'lines';
      if (['compact', 'comfortable'].includes(s.dashboard.density)) out.dashboard.density = s.dashboard.density;
      if (Number.isFinite(s.dashboard.coverHeight) && !(!(s.design >= 15) && s.dashboard.coverHeight === 112)) out.dashboard.coverHeight = Math.min(320, Math.max(60, Math.round(s.dashboard.coverHeight)));
      if (typeof s.dashboard.showCodes === 'boolean') out.dashboard.showCodes = s.dashboard.showCodes;
      if (typeof s.dashboard.showGpa === 'boolean') out.dashboard.showGpa = s.dashboard.showGpa;
      out.dashboard.showFeedback = typeof s.dashboard.showFeedback === 'boolean' ? s.dashboard.showFeedback : !out.dashboard.off.includes('grades');      // never decided: with the grades, or away with them
      if (U.isObject(s.dashboard.progress)) { const p = s.dashboard.progress, o = out.dashboard.progress; if (['half', 'off'].includes(p.ring)) o.ring = p.ring; if (['two', 'month'].includes(p.span)) o.span = p.span; for (const k of ['confetti', 'classes']) if (typeof p[k] === 'boolean') o[k] = p[k]; }
      if (U.isObject(s.dashboard.soon)) { if (s.dashboard.soon.days === 14) out.dashboard.soon.days = 14; if (s.dashboard.soon.as === 'list') out.dashboard.soon.as = 'list'; }
      if (['next', 'tasks', 'none'].includes(s.dashboard.cardDetail)) out.dashboard.cardDetail = s.dashboard.cardDetail;
      if (typeof s.dashboard.showPeriod === 'boolean') out.dashboard.showPeriod = s.dashboard.showPeriod;
      // Until 1.6.0 one switch covered the week and today's schedule. Whoever had put both away still has both away.
      if (!(s.design >= 16) && out.dashboard.off.includes('week')) out.dashboard.showPeriod = false;
      if (['narrow', 'wide'].includes(s.dashboard.side)) out.dashboard.side = s.dashboard.side;
      if (s.dashboard.form === 'list') out.dashboard.form = 'list';
      if (Array.isArray(s.dashboard.head)) out.dashboard.head = HEAD.filter((x) => s.dashboard.head.includes(x));
      if (U.isObject(s.dashboard.todo)) { const t = s.dashboard.todo, o = out.dashboard.todo; if ([6, 14, 40].includes(t.rows)) o.rows = t.rows; for (const k of ['late', 'later', 'done']) if (typeof t[k] === 'boolean') o[k] = t[k]; if (t.by === 'course') o.by = 'course'; }
    }
    if (s.voice === 'plain') out.voice = 'plain';
    if (U.isObject(s.nav) && ['full', 'compact', 'hidden'].includes(s.nav.layout)) out.nav.layout = s.nav.layout;
    // A list of hidden places was stored before 1.6.0 but never did anything, so it starts to count only with a choice made since.
    if (U.isObject(s.nav) && s.design >= 16) {
      for (const k of ['hidden', 'order']) if (Array.isArray(s.nav[k])) out.nav[k] = [...new Set(s.nav[k].filter((x) => PLACES.includes(x)))];
      if (['none', 'all'].includes(s.nav.courses)) out.nav.courses = s.nav.courses;
      out.nav.tight = s.nav.tight === true;
    }
    if (Array.isArray(s.keep)) out.keep = Object.keys(KEEPS).filter((k) => s.keep.includes(k));
    if (Array.isArray(s.looks) && T) out.looks = s.looks.filter((l) => U.isObject(l) && typeof l.themeId === 'string' && /^[a-z0-9-_]{1,40}$/i.test(l.themeId) && Number.isFinite(l.at)).slice(0, LOOKS).map((l) => {
      const own = sanitize({ design: DESIGN, onboarded: s.onboarded, dashboard: l.dashboard, nav: l.nav }); return { at: l.at, themeId: l.themeId, tweaks: T.tweaks(l.tweaks), dashboard: own.dashboard, nav: own.nav };
    });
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
    if (['auto', 'light', 'dark'].includes(s.studioLook)) out.studioLook = s.studioLook;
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

  const lookKey = (l) => JSON.stringify([l.themeId, l.tweaks, l.dashboard, l.nav]);
  /** The look that is about to be replaced, put before the ones already kept, so that a change of mind days later is one press. */
  function rememberLook(s, dark) {
    const id = s.themeId === 'system' ? (dark ? 'nexus-dark' : 'nexus-light') : s.themeId, now = clone({ themeId: s.themeId, tweaks: s.themeTweaks[id] || {}, dashboard: s.dashboard, nav: s.nav });
    const key = lookKey;
    return [{ at: Date.now(), ...now }, ...s.looks.filter((l) => key(l) !== key(now))].slice(0, LOOKS);
  }

  root.NexusSettings = { rememberLook, lookKey, MODES, MODE_INFO, FEATURES, SECTIONS, DEFAULTS, sanitize, merge, active, homeLayout, arrangement, movePanel, arrangePatch, shows, showPanel, PANELS, PLACES, HEAD, HOMES, homePatch, homeNow, placeOrder, movePlace, KEEPS, LOOKS };
})(globalThis);
