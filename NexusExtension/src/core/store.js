// Versioned storage. Settings are shared; everything that is about a person (notes, bookmarks, simulations, history,
// completion, course appearance) is kept per Schoology account and school. Chrome's extension storage is not
// encrypted by this extension.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const SCHEMA = 1;
  const K = { schema: 'nx:schema', settings: 'nx:settings', scope: 'nx:scope', bg: 'nx:bg', data: (scope) => 'nx:data:' + scope };
  const LIMITS = { noteChars: 5000, notes: 1500, bookmarks: 600, history: 600, recent: 30, searches: 10, sims: 30 };

  const emptyData = () => ({ v: 1, notes: {}, bookmarks: [], completed: {}, courses: {}, sims: {}, official: {}, gradeConfig: {}, gpaCourses: [], history: [], recent: [], searches: [], seenGrades: {} });


  const ID_RE = /^[\w-]{1,40}$/;
  const str = (v, n) => (typeof v === 'string' ? v.slice(0, n) : '');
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
    return { id: ID_RE.test(String(c.id)) ? String(c.id) : U.uid('g'), courseId: ID_RE.test(String(c.courseId)) ? String(c.courseId) : '', name: str(c.name, 60), letter: str(c.letter, 3),
      credits: numOr(c.credits) === undefined ? 1 : U.clamp(c.credits, 0, 20), level: /^[a-z0-9]{1,12}$/i.test(String(c.level)) ? String(c.level) : 'regular', term: str(c.term, 20), include: c.include !== false, calculated: c.calculated === true };
  }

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
    if (U.isObject(s.courses)) for (const [id, c] of Object.entries(s.courses)) {
      if (!/^[\w-]{1,40}$/.test(id) || !U.isObject(c)) continue;
      d.courses[id] = { nickname: typeof c.nickname === 'string' ? c.nickname.slice(0, 60) : '', color: root.NexusThemes && root.NexusThemes.normaliseColor(c.color) || '', icon: typeof c.icon === 'string' ? c.icon.slice(0, 4) : '',
        pinned: c.pinned === true, hidden: c.hidden === true, order: U.num(c.order),
        cover: typeof c.cover === 'string' && c.cover.length <= (c.cover.startsWith('data:image/gif') ? 1400000 : 220000) && /^data:image\/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$/.test(c.cover) ? c.cover : '' };
    }
    if (U.isObject(s.sims)) for (const [id, list] of Object.entries(s.sims)) if (/^[\w-]{1,40}$/.test(id) && Array.isArray(list)) d.sims[id] = list.filter(U.isObject).slice(0, LIMITS.sims).map(sanitizeScenario);
    if (U.isObject(s.official)) for (const [id, v] of Object.entries(s.official)) if (/^[\w-]{1,40}$/.test(id) && U.num(v) !== null) d.official[id] = v;
    if (U.isObject(s.gradeConfig)) for (const [id, c] of Object.entries(s.gradeConfig)) if (/^[\w-]{1,40}$/.test(id) && U.isObject(c)) d.gradeConfig[id] = sanitizeGradeConfig(c);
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
  function create(area) {
    let queue = Promise.resolve();
    const locked = (work) => (queue = queue.then(work, work));
    const get = async (key) => (await area.get(key))[key];

    /** Runs migrations. Old installs (the integration-only extension) keep the Nexus Desk link switched on. */
    async function init() {
      return locked(async () => {
        const have = (await get(K.schema)) || 0;
        if (have >= SCHEMA) return have;
        const existing = await get(K.settings);
        const legacy = await area.get(['sent', 'lastSync', 'items']);
        const hadDesk = !!(legacy.lastSync || Object.keys(legacy.sent || {}).length || Object.keys(legacy.items || {}).length);
        const s = root.NexusSettings.sanitize(existing);
        if (!existing && hadDesk) { s.features.desk = true; s.mode = 'classic'; }  // an upgrade changes nothing until the student chooses
        await area.set({ [K.settings]: s, [K.schema]: SCHEMA });
        return SCHEMA;
      });
    }

    const getSettings = async () => root.NexusSettings.sanitize(await get(K.settings));
    const setSettings = (change) => locked(async () => {
      const current = root.NexusSettings.sanitize(await get(K.settings));
      const next = root.NexusSettings.sanitize(typeof change === 'function' ? change(current) || current : { ...current, ...change });
      await area.set({ [K.settings]: next });
      return next;
    });
    const getData = async (scope) => sanitizeData(await get(K.data(scope)));
    const mutateData = (scope, change) => locked(async () => {
      const d = sanitizeData(await get(K.data(scope)));
      const r = change(d);
      const next = sanitizeData(r || d);
      await area.set({ [K.data(scope)]: next });
      return next;
    });
    const clearData = (scope) => locked(() => area.remove(K.data(scope)));
    const getScope = () => get(K.scope);
    const setScope = (scope) => locked(() => area.set({ [K.scope]: scope }));
    /** Background image: kept apart from settings because it is large. */
    const getBackground = () => get(K.bg);
    const setBackground = (dataUrl) => locked(() => (dataUrl ? area.set({ [K.bg]: dataUrl }) : area.remove(K.bg)));

    return { init, getSettings, setSettings, getData, mutateData, clearData, getScope, setScope, getBackground, setBackground };
  }

  root.NexusStore = { SCHEMA, KEYS: K, LIMITS, emptyData, sanitizeData, create };
})(globalThis);
