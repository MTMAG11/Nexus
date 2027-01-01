// Versioned storage. Settings are shared; everything that is about a person (notes, bookmarks, simulations, history,
// completion, course appearance) is kept per Schoology account and school. Chrome's extension storage is not
// encrypted by this extension.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const SCHEMA = 2;   // 2: course pictures live in separate asset keys (see images.js)
  const K = { schema: 'nx:schema', settings: 'nx:settings', scope: 'nx:scope', bg: 'nx:bg', look: 'nx:look', replica: 'nx:replica', account: 'nx:account', data: (scope) => 'nx:data:' + scope, asset: (scope, id) => 'nx:img:' + scope + ':' + id, assetPrefix: (scope) => 'nx:img:' + scope + ':', grades: (scope) => 'nx:grades:' + scope };
  const LIMITS = { noteChars: 18000, notes: 1500, bookmarks: 600, history: 600, recent: 30, searches: 10, sims: 30, tasks: 1000 };

  const GONE = { most: 200, days: 60 };
  const emptyData = () => ({ v: 1, notes: {}, bookmarks: [], completed: {}, starred: {}, tasks: {}, gone: {}, courses: {}, art: {}, pictures: [], sims: {}, official: {}, gradeConfig: {}, gpaCourses: [], officialGrades: {}, reportLinks: {}, schedule: null, shared: { linked: false, confirmed: false, values: {} }, gradeHistory: [], gradeChanges: [], setAside: [], gpaConfig: null, history: [], recent: [], searches: [], seenGrades: {} });


  const ID_RE = /^[\w-]{1,40}$/;
  const str = (v, n) => (typeof v === 'string' ? v.slice(0, n) : '');
  /** One of the student's own tasks as it may be kept, or null. */
  function task(v) {
    const title = U.isObject(v) ? str(v.title, 200).trim() : ''; if (!title) return null;
    const date = /^\d{4}-\d{2}-\d{2}$/.test(v.date) ? v.date : '';
    return { title, date, time: date && /^([01]\d|2[0-3]):[0-5]\d$/.test(v.time) ? v.time : '', courseId: ID_RE.test(String(v.courseId || '')) ? String(v.courseId) : '', at: U.num(v.at) || 0, doneAt: U.num(v.doneAt) || 0 };
  }
  const numOr = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : undefined);

  function sanitizeGradeConfig(c) {
    const out = { model: c.model === 'weighted' ? 'weighted' : 'points', decimals: Number.isInteger(c.decimals) ? U.clamp(c.decimals, 0, 4) : 1,
      missingPolicy: c.missingPolicy === 'ignore' ? 'ignore' : 'zero', letterOn: c.letterOn === 'raw' ? 'raw' : 'rounded', categories: [], assignCat: {} };
    if (Array.isArray(c.categories)) out.categories = c.categories.filter(U.isObject).slice(0, 30).map((x) => ({ id: ID_RE.test(String(x.id)) ? String(x.id) : U.uid('c'), name: str(x.name, 60) || 'Category',
      weight: numOr(x.weight) === undefined ? undefined : U.clamp(x.weight, 0, 100), dropLowest: Number.isInteger(x.dropLowest) ? U.clamp(x.dropLowest, 0, 20) : 0 }));
    if (U.isObject(c.assignCat)) for (const [k, v] of Object.entries(c.assignCat).slice(0, 2000)) if (ID_RE.test(k) && (v === '' || ID_RE.test(String(v)))) out.assignCat[k] = String(v);
    return out;
  }
  function sanitizeScenario(x) {
    const changes = {};
    if (U.isObject(x.changes)) for (const [k, v] of Object.entries(x.changes).slice(0, 2000)) if (ID_RE.test(k) && U.isObject(v)) changes[k] = { score: numOr(v.score), max: numOr(v.max) };
    const added = (Array.isArray(x.added) ? x.added : []).filter(U.isObject).slice(0, 100).map((a) => ({ id: ID_RE.test(String(a.id)) ? String(a.id) : U.uid('h'), name: str(a.name, 60), categoryId: ID_RE.test(String(a.categoryId)) ? String(a.categoryId) : null,
      score: numOr(a.score) ?? 0, max: numOr(a.max) ?? 1, status: 'graded' }));
    return { id: ID_RE.test(String(x.id)) ? String(x.id) : U.uid('s'), name: str(x.name, 60) || 'Scenario', changes, added, removed: (Array.isArray(x.removed) ? x.removed : []).filter((v) => ID_RE.test(String(v))).slice(0, 2000).map(String) };
  }
  function sanitizeGpaCourse(c) {
    return { id: ID_RE.test(String(c.id)) ? String(c.id) : U.uid('g'), courseId: ID_RE.test(String(c.courseId)) ? String(c.courseId) : '', name: str(c.name, 60), letter: str(c.letter, 6), percent: numOr(c.percent) === undefined ? null : U.clamp(c.percent, 0, 1000), period: str(c.period, 30),
      credits: numOr(c.credits) === undefined ? 1 : U.clamp(c.credits, 0, 20), level: /^[a-z0-9]{1,12}$/i.test(String(c.level)) ? String(c.level) : 'regular', term: str(c.term, 20), include: c.include !== false, calculated: c.calculated === true };
  }

  /**
   * A cover is one of: '' (none), 'asset:<id>' (a picture kept on this device), an https address (only used when the
   * student allowed pictures from the internet), or a data URL left by version 1.0.2 (moved into an asset on upgrade).
   */
  const PICTURES = 40;
  function sanitizeCover(v) {
    const I = root.NexusImages;
    if (typeof v !== 'string' || !v) return '';
    if (I.ASSET_RE.test(v) || /^lib:[a-z0-9-]{1,60}$/.test(v)) return v;
    if (v.startsWith('https://')) return I.validStoredUrl(v) ? v : '';
    if (v.length <= I.LIMITS.legacyGifChars && I.DATA_RE.test(v) && v.length <= (v.startsWith('data:image/gif') ? I.LIMITS.legacyGifChars : 220000)) return v;
    return '';
  }

  /** Which done marks differ tells the shared values what changed, whichever button or screen did it. */
  const hostOf = (scope) => String(scope).split('|')[0];

  /** Keeps stored person-data to a known shape and size. */
  function sanitizeData(input) {
    const d = emptyData();
    const s = U.isObject(input) ? input : {};
    for (const [k, n] of Object.entries(U.isObject(s.notes) ? s.notes : {}).slice(0, LIMITS.notes)) {
      if (U.isObject(n) && typeof n.text === 'string' && /^[ac]:[\w-]{1,40}$/.test(k)) d.notes[k] = { text: n.text.slice(0, LIMITS.noteChars), at: U.num(n.at, 0) };
    }
    if (Array.isArray(s.bookmarks)) d.bookmarks = s.bookmarks.filter((b) => U.isObject(b) && typeof b.title === 'string' && U.safeUrl(b.url, 'https://x.invalid/'))
      .slice(0, LIMITS.bookmarks).map((b) => ({ id: typeof b.id === 'string' ? b.id.slice(0, 40) : U.uid('b'), key: typeof b.key === 'string' ? b.key.slice(0, 80) : '',
        title: b.title.slice(0, 200), url: String(b.url).slice(0, 2000), courseId: typeof b.courseId === 'string' ? b.courseId.slice(0, 40) : '', label: typeof b.label === 'string' ? b.label.slice(0, 40) : '', at: U.num(b.at, 0) }));
    if (U.isObject(s.completed)) for (const [k, v] of Object.entries(s.completed)) if (/^[\w-]{1,40}$/.test(k) && U.num(v) !== null) d.completed[k] = v;
    // The student's own tasks. They are not assignments, and Schoology knows nothing of them.
    if (U.isObject(s.tasks)) for (const [k, v] of Object.entries(s.tasks).slice(0, LIMITS.tasks)) { const t = task(v); if (/^t[\w-]{1,39}$/.test(k) && t) d.tasks[k] = t; }
    // Tasks deleted lately, here or on another device, and when: for taking back (docs/sync.md).
    if (U.isObject(s.gone)) for (const [k, v] of Object.entries(s.gone).sort((a, b) => (b[1] && b[1].goneAt || 0) - (a[1] && a[1].goneAt || 0)).slice(0, GONE.most)) { const t = task(v); if (/^t[\w-]{1,39}$/.test(k) && t && !d.tasks[k] && U.num(v.goneAt) !== null && v.goneAt > Date.now() - GONE.days * 86400000) d.gone[k] = { ...t, goneAt: v.goneAt }; }
    if (U.isObject(s.starred)) for (const [k, v] of Object.entries(s.starred)) if (/^[\w-]{1,40}$/.test(k) && U.num(v) !== null) d.starred[k] = v;      // prioritized, and since when
    if (U.isObject(s.courses)) for (const [id, c] of Object.entries(s.courses)) {
      if (!/^[\w-]{1,40}$/.test(id) || !U.isObject(c)) continue;
      d.courses[id] = { nickname: typeof c.nickname === 'string' ? c.nickname.slice(0, 60) : '', color: root.NexusThemes && root.NexusThemes.normaliseColor(c.color) || '', icon: typeof c.icon === 'string' ? c.icon.slice(0, 4) : '',
        pinned: c.pinned === true, hidden: c.hidden === true, order: U.num(c.order),
        cover: sanitizeCover(c.cover), coverStyle: root.NexusImages.sanitizeStyle(c.coverStyle),
        coverHeight: U.num(c.coverHeight) === null ? null : U.clamp(Math.round(c.coverHeight), 60, 320),
        coverArt: root.NexusImages.ASSET_RE.test(String(c.coverArt || '')) ? c.coverArt : '', coverArtOf: typeof c.coverArtOf === 'string' ? c.coverArtOf.slice(0, 2000) : '' };
    }
    // the pixel-art scene each course was given when it had no picture of yours, so it stays the same one
    if (U.isObject(s.art)) for (const [id, name] of Object.entries(s.art).slice(0, 500)) if (/^[\w-]{1,40}$/.test(id) && typeof name === 'string' && /^[a-z0-9-]{1,40}$/.test(name)) d.art[id] = name;
    if (Array.isArray(s.pictures)) d.pictures = s.pictures.filter((p) => U.isObject(p) && /^[a-f0-9]{24}$/.test(String(p.id))).slice(0, PICTURES).map((p) => ({ id: p.id, name: str(p.name, 60), at: U.num(p.at, 0) }));
    if (U.isObject(s.sims)) for (const [id, list] of Object.entries(s.sims)) if (/^[\w-]{1,40}$/.test(id) && Array.isArray(list)) d.sims[id] = list.filter(U.isObject).slice(0, LIMITS.sims).map(sanitizeScenario);
    if (U.isObject(s.official)) for (const [id, v] of Object.entries(s.official)) if (/^[\w-]{1,40}$/.test(id) && U.num(v) !== null) d.official[id] = v;
    if (U.isObject(s.gradeConfig)) for (const [id, c] of Object.entries(s.gradeConfig)) if (/^[\w-]{1,40}$/.test(id) && U.isObject(c)) d.gradeConfig[id] = sanitizeGradeConfig(c);
    if (U.isObject(s.officialGrades)) for (const [id, g] of Object.entries(s.officialGrades)) {
      if (!/^[\w-]{1,40}$/.test(id) || !U.isObject(g)) continue;
      const letter = str(g.letter, 6).toUpperCase(), percent = numOr(g.percent) === undefined ? null : U.clamp(g.percent, 0, 1000);
      if (letter || percent !== null) d.officialGrades[id] = { letter, percent, period: str(g.period, 30), at: U.num(g.at, 0), src: g.src === 'schoology' ? 'schoology' : 'entered' };
    }
    if (U.isObject(s.reportLinks) && root.NexusReport) for (const [id, l] of Object.entries(s.reportLinks).slice(-200)) {
      if (!/^[\w-]{1,40}$/.test(id) || !U.isObject(l) || !/^[\w-]{1,40}$/.test(String(l.c)) || !root.NexusReport.METHODS.includes(l.m)) continue;
      d.reportLinks[id] = { c: String(l.c), m: l.m, h: str(l.h, 300), n: U.num(l.n, 0), meta: str(l.meta, 40), from: U.num(l.from, 0), at: U.num(l.at, 0) };
    }
    if (root.NexusSchedule) d.schedule = root.NexusSchedule.sanitize(s.schedule);
    if (root.NexusSync) d.shared = root.NexusSync.sanitize(s.shared);
    const readings = (list) => (Array.isArray(list) ? list : []).filter((e) => U.isObject(e) && /^[\w-]{1,40}$/.test(String(e.c))).slice(-20000)
      .map((e) => ({ c: String(e.c), p: str(e.p, 30), l: str(e.l, 6), pct: numOr(e.pct) === undefined ? null : U.clamp(e.pct, 0, 1000), at: U.num(e.at, 0), src: e.src === 'schoology' ? 'schoology' : 'entered', ...(e.gap === true ? { gap: true } : {}), ...(/^[a-z0-9-]{1,40}$/.test(String(e.by || '')) ? { by: e.by } : {}) }));
    const seen = (list) => (Array.isArray(list) ? list : []).filter((e) => U.isObject(e) && /^[\w-]{1,40}$/.test(String(e.c)) && /^(graded|rescored|withdrawn|missing|unmissing|exempt|unexempt|category|weight)$/.test(e.t) && U.num(e.at) !== null).slice(-5000)
      .map((e) => ({ c: String(e.c), p: String(e.p || '').slice(0, 30), t: e.t, n: String(e.n || '').slice(0, 150), from: String(e.from || '').slice(0, 30), to: String(e.to || '').slice(0, 30), at: e.at }));
    d.gradeHistory = readings(s.gradeHistory);
    // Since when other devices of yours share their history with this browser, when one took it back, and when you cleared it here (gradeshare.js, receive).
    for (const f of ['gradeFrom', 'gradeBack']) if (U.isObject(s[f])) { const l = Object.entries(s[f]).filter(([id, at]) => /^[a-z0-9-]{1,40}$/.test(id) && U.num(at) !== null).slice(-60); if (l.length) d[f] = Object.fromEntries(l); }
    if (U.num(s.historyCleared) > 0) d.historyCleared = s.historyCleared;
    d.gradeChanges = seen(s.gradeChanges);
    // Readings taken under a course link you removed: kept, but shown under no course until the report course is linked again.
    if (Array.isArray(s.setAside)) d.setAside = s.setAside.filter((g) => U.isObject(g) && /^[\w-]{1,40}$/.test(String(g.reportId))).slice(0, 200)
      .map((g) => ({ reportId: String(g.reportId), at: U.num(g.at, 0), history: readings(g.history), changes: seen(g.changes) }));
    if (U.isObject(s.gpaConfig) && root.NexusGradebook) {
      const g = root.NexusGradebook.gpaConfig(s.gpaConfig, [], null);
      if (typeof s.gpaConfig.weighted !== 'boolean') delete g.weighted;
      d.gpaConfig = g;
    }
    if (Array.isArray(s.gpaCourses)) d.gpaCourses = s.gpaCourses.slice(0, 200).filter(U.isObject).map(sanitizeGpaCourse);
    if (Array.isArray(s.history)) d.history = s.history.filter(U.isObject).slice(-LIMITS.history);
    if (Array.isArray(s.recent)) d.recent = s.recent.filter(U.isObject).slice(0, LIMITS.recent);
    if (Array.isArray(s.searches)) d.searches = s.searches.filter((x) => typeof x === 'string').slice(0, LIMITS.searches);
    if (U.isObject(s.seenGrades)) for (const [k, v] of Object.entries(s.seenGrades)) if (/^[\w-]{1,40}$/.test(k) && typeof v === 'string') d.seenGrades[k] = v.slice(0, 40);
    return d;
  }

  /**
   * area: a chrome.storage-like object (get/set/remove). All writes go through one queue so two tabs cannot
   * overwrite each other.
   */
  function create(area, { member = async () => false } = {}) {
    let queue = Promise.resolve();
    let newer = false;            // data written by a later version is read, never rewritten by this one
    const locked = (work) => (queue = queue.then(work, work));
    const get = async (key) => (await area.get(key))[key];

    /** Runs migrations. Old installs (the integration-only extension) keep the Nexus Desk link switched on. */
    async function init() {
      return locked(async () => {
        const have = (await get(K.schema)) || 0;
        if (have > SCHEMA) { newer = true; return have; }
        if (have === SCHEMA) return have;
        if (have === 1) { await migrateCovers(); await area.set({ [K.schema]: SCHEMA }); return SCHEMA; }
        const existing = await get(K.settings);
        const legacy = await area.get(['sent', 'lastSync', 'items']);
        const hadDesk = !!(legacy.lastSync || Object.keys(legacy.sent || {}).length || Object.keys(legacy.items || {}).length);
        const s = root.NexusSettings.sanitize(existing);
        if (!existing && hadDesk) { s.features.desk = true; s.mode = 'classic'; }  // an upgrade changes nothing until the student chooses
        await area.set({ [K.settings]: s, [K.schema]: SCHEMA });
        return SCHEMA;
      });
    }

    /** Version 1.0.2 kept pictures inside each account's data. Moves them into assets; a failure leaves that picture where it was. */
    async function migrateCovers() {
      const all = await area.get(null);
      for (const key of Object.keys(all)) {
        if (!key.startsWith('nx:data:')) continue;
        const scope = key.slice('nx:data:'.length);
        const d = sanitizeData(all[key]);
        let changed = false;
        for (const c of Object.values(d.courses)) {
          if (!c.cover || !c.cover.startsWith('data:')) continue;
          try {
            const id = await root.NexusImages.assetId(c.cover);
            await area.set({ [K.asset(scope, id)]: c.cover });
            c.cover = 'asset:' + id; changed = true;
          } catch (_) { /* keep it as it was */ }
        }
        if (changed) await area.set({ [key]: d });
      }
    }
    const getAssets = async (scope, ids) => {
      const keys = [...new Set(ids)].filter((id) => /^[a-f0-9]{24}$/.test(id)).map((id) => K.asset(scope, id));
      const got = keys.length ? await area.get(keys) : {};
      const out = {};
      for (const id of ids) { const v = got[K.asset(scope, id)]; if (typeof v === 'string') out[id] = v; }
      return out;
    };
    /** Saves one picture for a course (replacing the one it had) inside the same queued step, so nothing is left behind. */
    const setCover = (scope, courseId, change) => locked(async () => {
      const I = root.NexusImages;
      const d = sanitizeData(await get(K.data(scope)));
      const before = (d.courses[courseId] || {}).cover || '';
      const wasCourses = JSON.parse(JSON.stringify(d.courses || {}));
      const writes = {}; let cover = before, newKey = null;
      if (change.kind === 'clear') cover = '';
      else if (change.kind === 'keep') cover = before;
      else if (change.kind === 'library') { if (!/^[a-z0-9-]{1,60}$/.test(String(change.id))) throw new Error('That picture is not in the library.'); cover = 'lib:' + change.id; }
      else if (change.kind === 'picture') {      // one that is already kept here
        const id = String(change.id); if (!/^[a-f0-9]{24}$/.test(id) || typeof (await area.get(K.asset(scope, id)))[K.asset(scope, id)] !== 'string') throw new Error('That picture is no longer here.'); cover = 'asset:' + id;
      } else if (change.kind === 'url') { if (!I.validStoredUrl(change.url)) throw new Error('That is not a usable picture address.'); cover = change.url; }
      else if (change.kind === 'data') {
        const ok = I.checkDataUrl(change.dataUrl);
        if (!ok.ok) throw new Error(ok.error);
        const id = await I.assetId(change.dataUrl);
        newKey = K.asset(scope, id);
        const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(K.assetPrefix(scope)));
        if (!keys.includes(newKey)) {
          const others = new Set([...Object.entries(d.courses).filter(([k]) => k !== courseId || change.keep).map(([, c]) => c.cover), ...d.pictures.map((p) => 'asset:' + p.id)]);
          const stored = keys.length ? await area.get(keys) : {};
          let used = 0;
          for (const k of keys) if (others.has('asset:' + k.slice(K.assetPrefix(scope).length))) used += (stored[k] || '').length;
          if (used + change.dataUrl.length > I.LIMITS.assetBudgetChars) throw new Error('There’s no space for another picture. Remove one you don’t use anymore and try again.');
          // One quota for the whole extension: a picture may push out collected pages, but never your own data.
          if (area.getBytesInUse) {
            const [total, cache] = await Promise.all([area.getBytesInUse(null), area.getBytesInUse(['items'])]);
            if (total - cache + change.dataUrl.length > (area.QUOTA_BYTES || 10_485_760) - 2_000_000) throw new Error('There’s not enough space for that picture. Remove one you don’t use anymore and try again.');
          }
          writes[newKey] = change.dataUrl;
        }
        cover = 'asset:' + id;
      } else throw new Error('Unknown change.');
      // A picture of the student's own that leaves its class is kept among Your pictures. Only Delete there removes one.
      const left = /^asset:/.test(before) && cover !== before && change.keep ? before.slice(6) : '';
      if (left && !d.pictures.some((p) => p.id === left) && !Object.entries(d.courses).some(([k, x]) => k !== courseId && x.cover === before)) {
        if (d.pictures.length >= PICTURES) throw new Error('You already keep ' + PICTURES + ' pictures, so the one on this class would have been lost. Delete one under Your pictures first.');
        d.pictures.unshift({ id: left, name: 'Earlier cover', at: Date.now() });
      }
      const c = d.courses[courseId] || { nickname: '', color: '', icon: '', pinned: false, hidden: false, order: null, cover: '', coverStyle: I.sanitizeStyle() };
      c.cover = cover;
      if (change.style) c.coverStyle = I.sanitizeStyle(change.style);
      if (change.color !== undefined) c.color = root.NexusThemes.normaliseColor(change.color) || '';
      d.courses[courseId] = c;
      // 1) the new picture, 2) the course that points at it, 3) only then remove pictures nothing refers to.
      if (Object.keys(writes).length) await area.set(writes).catch(() => { throw new Error('Chrome couldn’t save that picture (storage might be full).'); });
      if (root.NexusSync.tracks(d.shared) && root.NexusLookSync) root.NexusLookSync.captureCourses(d.shared, hostOf(scope), wasCourses, d.courses, await replicaName(), Date.now(), (await getSettings()).share.art === false);
      try { await area.set({ [K.data(scope)]: sanitizeData(d) }); }
      catch (e) { if (newKey && writes[newKey]) await area.remove(newKey).catch(() => {}); throw new Error('Chrome couldn’t save that picture (storage might be full).'); }
      await sweepAssets(scope, d);
      return d;
    });
    /**
     * Keeps a picture that arrived from Nexus Desk under its own name, after checking it is that picture and a real one.
     * Returns 'stored', 'have', 'refused' or 'full'. Nothing already kept is ever replaced or removed to make room.
     */
    const putAsset = (scope, id, dataUrl) => locked(async () => {
      const I = root.NexusImages;
      if (!/^[a-f0-9]{24}$/.test(String(id)) || !I.checkDataUrl(dataUrl).ok || (await I.assetId(dataUrl)) !== id) return 'refused';
      const key = K.asset(scope, id);
      if ((await area.get(key))[key]) return 'have';
      const d = sanitizeData(await get(K.data(scope)));
      const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(K.assetPrefix(scope)));
      const stored = keys.length ? await area.get(keys) : {};
      const used = keys.reduce((n, k) => n + (typeof stored[k] === 'string' ? stored[k].length : 0), 0);
      if (used + dataUrl.length > I.LIMITS.assetBudgetChars) return 'full';
      if (area.getBytesInUse) {
        const [total, cache] = await Promise.all([area.getBytesInUse(null), area.getBytesInUse(['items'])]);
        if (total - cache + dataUrl.length > (area.QUOTA_BYTES || 10_485_760) - 2_000_000) return 'full';
      }
      try { await area.set({ [key]: dataUrl }); } catch (_) { return 'full'; }
      return 'stored';
    });
    /** Your own pictures. Adding checks the picture and the room for it; removing one a course shows takes it off the list only. */
    const addPicture = (scope, dataUrl, name) => locked(async () => {
      const I = root.NexusImages, ok = I.checkDataUrl(dataUrl); if (!ok.ok) throw new Error(ok.error);
      const id = await I.assetId(dataUrl), key = K.asset(scope, id), d = sanitizeData(await get(K.data(scope)));
      if (d.pictures.some((p) => p.id === id)) return id;
      if (d.pictures.length >= PICTURES) throw new Error('You already keep ' + PICTURES + ' pictures. Delete one first.');
      const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(K.assetPrefix(scope))), stored = keys.length ? await area.get(keys) : {};
      if (!stored[key]) {
        const left = area.getBytesInUse ? (area.QUOTA_BYTES || 10_485_760) - 2_000_000 - (await area.getBytesInUse(null)) + (await area.getBytesInUse(['items'])) : Infinity;
        if (keys.reduce((n, k) => n + (stored[k] || '').length, 0) + dataUrl.length > I.LIMITS.assetBudgetChars || dataUrl.length > left) throw new Error('There’s no space for another picture. Delete one you don’t use anymore and try again.');
      }
      d.pictures.unshift({ id, name: str(name, 60).replace(/\.[a-z0-9]{2,5}$/i, ''), at: Date.now() });
      await area.set({ [key]: dataUrl, [K.data(scope)]: d });
      return id;
    });
    const removePicture = (scope, id) => locked(async () => { const d = sanitizeData(await get(K.data(scope))); d.pictures = d.pictures.filter((p) => p.id !== id); await area.set({ [K.data(scope)]: d }); await sweepAssets(scope, d); return id; });
    /** Deletes this account's pictures that no course refers to. Returns how many were removed. */
    async function sweepAssets(scope, d) {
      const prefix = K.assetPrefix(scope);
      const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(prefix));
      const wanted = new Set([...Object.values(d.courses).flatMap((c) => [c.cover, c.coverArt]), ...d.pictures.map((p) => 'asset:' + p.id)]);
      // the copy of the page background kept for Nexus Desk belongs to no course
      const facts = (await area.get('nx:deskFacts'))['nx:deskFacts'];
      if (facts && facts.scope === scope && /^[a-f0-9]{24}$/.test(facts.bgArt || '')) wanted.add('asset:' + facts.bgArt);
      const dead = keys.filter((k) => !wanted.has('asset:' + k.slice(prefix.length)));
      if (dead.length) await area.remove(dead);
      return dead.length;
    }
    const sweep = (scope) => locked(async () => sweepAssets(scope, sanitizeData(await get(K.data(scope)))));
    const assetUsage = async (scope) => {
      const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(K.assetPrefix(scope)));
      const v = keys.length ? await area.get(keys) : {};
      return { count: keys.length, chars: keys.reduce((n, k) => n + (typeof v[k] === 'string' ? v[k].length : 0), 0) };
    };
    const getSettings = async () => root.NexusSettings.sanitize(await get(K.settings));
    const emptyLook = () => root.NexusSync.sanitize({ linked: true, values: {} });
    const getLook = async () => root.NexusSync.sanitize({ linked: true, ...(await get(K.look)) });
    /** `quiet`: taking in the other side's values, so nothing is stamped as the person's own change. */
    const setSettings = (change, { quiet = false, keepPresets = false } = {}) => locked(async () => {
      const current = root.NexusSettings.sanitize(await get(K.settings));
      const next = root.NexusSettings.sanitize(typeof change === 'function' ? change(current) || current : { ...current, ...change });
      const writes = { [K.settings]: next };
      // While the Desk link is on, a change to the look (theme, tweaks, presets) is stamped so it can travel.
      if (!quiet && root.NexusLookSync && root.NexusSync && (next.features.desk || current.features.desk || (await member()))) {
        const look = await getLook();
        root.NexusLookSync.captureSettings(look, current, next, await replicaName(), Date.now(), { keepPresets });
        writes[K.look] = look;
      }
      await area.set(writes);
      return next;
    });
    /** Takes in the look values (theme, tweaks, presets) the other side sent. Returns what was overridden. */
    const absorbLook = (wires, how) => locked(async () => {
      const look = await getLook();
      const worn = () => (look.values['app:look|theme'] || {}).v, before = worn();
      const overridden = root.NexusSync.absorbInto(look.values, wires, how);
      const current = root.NexusSettings.sanitize(await get(K.settings));
      // Saved themes that did not fit earlier are looked at again whenever there is room for them.
      const slots = new Set(overridden.changed);
      if ((current.customThemes || []).length < root.NexusThemes.MAX_CUSTOM) for (const s of root.NexusLookSync.presetsWaiting(current, look.values).slots) slots.add(s);
      let next = root.NexusSettings.sanitize(root.NexusLookSync.projectSettings(current, look.values, slots));
      // A theme taken off on the other side: back to the standard look. Where none was ever shared, nothing said is nothing meant.
      if (typeof before === 'string' && worn() === null) next = root.NexusSettings.sanitize({ ...next, themeId: 'system' });
      await area.set({ [K.look]: look, [K.settings]: next });
      return { overridden, changed: JSON.stringify(next) !== JSON.stringify(current), presetsWaiting: root.NexusLookSync.presetsWaiting(next, look.values).ids.length };
    });
    /** Stamps the look as it is now (the first connection), so the other side sees it as the person's choice. */
    const enrolLook = (host, now) => locked(async () => {
      const look = await getLook();
      const settings = root.NexusSettings.sanitize(await get(K.settings));
      const replica = await replicaName();
      const wires = root.NexusLookSync.enrolment({ courses: {} }, settings, host, replica, now).filter((w) => !look.values[w.key + '|' + w.field]);
      root.NexusSync.merge(look.values, wires);
      await area.set({ [K.look]: look });
      return look;
    });
    /**
     * Whether this browser's theme, or its courses' pictures, are the same as on the other devices. Going apart changes nothing here. Coming
     * together says whose to use: 'ask' answers { differs: true } and changes nothing when they are not the same; 'take' or 'give' settles it.
     */
    const setShare = (scope, what, on, how = 'ask') => locked(async () => {
      if (what !== 'theme' && what !== 'art') return { ok: false };
      const L = root.NexusLookSync, was = root.NexusSettings.sanitize(await get(K.settings)), next = root.NexusSettings.sanitize({ ...was, share: { ...was.share, [what]: on } }), at = Date.now();
      if (was.share[what] === on) return { ok: true };
      if (!on || !(was.features.desk || (await member()))) { await area.set({ [K.settings]: next }); return { ok: true }; }
      if (what === 'theme') {
        const look = await getLook();
        if (how === 'ask' && L.themeDiffers(look.values, was)) return { ok: true, differs: true };
        const out = how === 'give' ? next : root.NexusSettings.sanitize(L.projectSettings(next, look.values));
        L.giveTheme(look, out, await replicaName(), at);          // after taking theirs, that is only what they never heard of
        await area.set({ [K.look]: look, [K.settings]: out }); return { ok: true };
      }
      const d = sanitizeData(await get(K.data(scope))), host = hostOf(scope);
      if (how === 'ask' && L.artDiffers(d.shared.values, host, d.courses)) return { ok: true, differs: true };
      if (root.NexusSync.tracks(d.shared)) { if (how !== 'give') L.projectCourses(d, d.shared.values, host); L.giveArt(d.shared, host, d.courses, await replicaName(), at); }
      await area.set({ [K.data(scope)]: sanitizeData(d), [K.settings]: next }); return { ok: true };
    });
    const getData = async (scope) => sanitizeData(await get(K.data(scope)));
    const replica = () => locked(replicaName);
    /** `quiet`: the change is not the person's doing now (taking in the other side's values, moving ids), so nothing is stamped. */
    const mutateData = (scope, change, { quiet = false } = {}) => locked(async () => {
      if (newer) throw new Error('This data was saved by a newer version of Nexus, so nothing was changed. Update the extension.');
      const d = sanitizeData(await get(K.data(scope)));
      const artApart = (await getSettings()).share.art === false; Object.defineProperty(d, 'artApart', { value: artApart });      // known to the change, never stored
      const before = { completed: { ...d.completed }, starred: { ...d.starred }, tasks: { ...d.tasks }, kept: root.NexusKeepSync && root.NexusSync.tracks(d.shared) ? root.NexusKeepSync.facts(d) : null };
      const beforeCourses = JSON.parse(JSON.stringify(d.courses || {}));
      const r = change(d);
      let next = r || d;
      if (!quiet && root.NexusSync && root.NexusSync.tracks(next.shared)) {
        const host = hostOf(scope), by = await replicaName(), now = Date.now();
        root.NexusSync.capture(next, before, host, by, now);
        if (root.NexusLookSync) root.NexusLookSync.captureCourses(next.shared, host, beforeCourses, next.courses, by, now, artApart);
      }
      next = sanitizeData(next);
      await area.set({ [K.data(scope)]: next });
      return next;
    });
    const clearData = (scope) => locked(async () => { const prefix = K.assetPrefix(scope); const keys = Object.keys(await area.get(null)).filter((k) => k.startsWith(prefix)); await area.remove([K.data(scope), K.grades(scope), 'nx:days:' + scope, 'nx:put:' + scope, ...keys]); });

    /** The school-only data of versions before 1.3.0: moved into the confirmed account on request, or deleted. */
    const legacy = (scope, action) => locked(async () => {
      const old = scope.split('|')[0] + '|unknown-user';
      const oldKeys = Object.keys(await area.get(null)).filter((k) => k === K.data(old) || k.startsWith(K.assetPrefix(old)));
      if (!oldKeys.length) return false;
      if (action === 'adopt') {
        const mine = sanitizeData(await get(K.data(scope))), was = sanitizeData(await get(K.data(old)));
        // What this account already has always wins.
        for (const f of ['notes', 'completed', 'starred', 'tasks', 'gone', 'courses', 'sims', 'official', 'gradeConfig', 'officialGrades', 'seenGrades']) mine[f] = { ...was[f], ...mine[f] };
        const urls = new Set(mine.bookmarks.map((b) => b.url));
        mine.bookmarks = [...mine.bookmarks, ...was.bookmarks.filter((b) => !urls.has(b.url))];
        if (!mine.gpaCourses.length) mine.gpaCourses = was.gpaCourses;
        if (!mine.gpaConfig) mine.gpaConfig = was.gpaConfig;
        mine.gradeHistory = [...was.gradeHistory, ...mine.gradeHistory].sort((a, b) => a.at - b.at);
        mine.gradeChanges = [...was.gradeChanges, ...mine.gradeChanges].sort((a, b) => a.at - b.at);
        mine.history = [...was.history, ...mine.history];
        const assets = oldKeys.filter((k) => k !== K.data(old));
        const got = assets.length ? await area.get(assets) : {};
        const moved = {};
        for (const k of assets) moved[K.assetPrefix(scope) + k.slice(K.assetPrefix(old).length)] = got[k];
        await area.remove(assets);                         // first, so the copy does not need the space twice
        try { await area.set({ ...moved, [K.data(scope)]: sanitizeData(mine) }); }
        catch (e) { await area.set(got); throw e; }
      }
      await area.remove(oldKeys.filter((k) => k === K.data(old) || action === 'delete'));
      return true;
    });
    /** Names this installation in the stamps it makes. Never part of a backup. */
    const replicaName = async () => {
      const saved = await get(K.replica);
      if (typeof saved === 'string' && /^[a-z0-9-]{1,40}$/.test(saved)) return saved;
      const fresh = 'ext-' + Array.from(crypto.getRandomValues(new Uint8Array(4)), (b) => b.toString(16).padStart(2, '0')).join('');
      await area.set({ [K.replica]: fresh });
      return fresh;
    };
    /**
     * Restores a validated backup. Everything is worked out first and written in one call, so it either all happens or
     * nothing does; then it is read back before success is reported.
     */
    const restore = (backup, options) => locked(async () => {
      if (newer) throw new Error('This data was saved by a newer version of Nexus, so nothing was changed. Update the extension.');
      const all = await area.get(null);
      const plan = root.NexusBackup.plan(all, backup, { ...options, room: area.QUOTA_BYTES || 10_485_760, replica: await get(K.replica) });
      if (plan.why) throw new Error(plan.why);
      try { await area.set(plan.writes); }
      catch (_) { throw new Error('Chrome could not save the restored data (storage may be full). Nothing was changed.'); }
      const saved = await area.get(Object.keys(plan.writes));
      const plain = (v) => JSON.stringify(v, (_, x) => (x && typeof x === 'object' && !Array.isArray(x) ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, x[k]])) : x));
      for (const [key, value] of Object.entries(plan.writes)) if (plain(saved[key]) !== plain(value)) throw new Error('The restored data could not be read back. Keep your backup file and try again.');
      return Object.keys(plan.writes);
    });
    const getScope = () => get(K.scope);
    const setScope = (scope) => locked(() => area.set({ [K.scope]: scope }));
    /** Background image: kept apart from settings because it is large. */
    const getBackground = () => get(K.bg);
    const setBackground = (dataUrl) => locked(() => (dataUrl ? area.set({ [K.bg]: dataUrl }) : area.remove(K.bg)));

    return { replica, init, restore, legacy, getAssets, setCover, addPicture, removePicture, putAsset, sweep, assetUsage, getSettings, setSettings, setShare, getLook, absorbLook, enrolLook, getData, mutateData, clearData, getScope, setScope, getBackground, setBackground };
  }

  root.NexusStore = { task, SCHEMA, KEYS: K, LIMITS, emptyData, sanitizeData, create };
})(globalThis);
