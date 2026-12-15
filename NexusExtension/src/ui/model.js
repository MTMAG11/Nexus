// Reads everything the screens need from extension storage and turns it into one plain object (`ctx`).
// Screens never write to storage themselves: they ask the background worker, which applies changes one at a time.
(function (root) {
  'use strict';
  const K = () => root.NexusStore.KEYS;

  async function load(area, now = Date.now()) {
    const raw = await area.get(['items', 'courses', 'lastSync', 'lastScan', 'sync', 'origin', 'needsLogin', K().settings, K().scope, K().bg]);
    const settings = root.NexusSettings.sanitize(raw[K().settings]);
    const scope = raw[K().scope] || 'local|unknown-user';
    const data = root.NexusStore.sanitizeData((await area.get(K().data(scope)))[K().data(scope)]);
    const items = raw.items || {};
    const courses = Array.isArray(raw.courses) ? raw.courses : [];
    const A = root.NexusAssignments;
    const rows = A.dedupe(A.rows(items, courses, data, now));
    const courseViews = A.courseList(courses, data.courses);
    return { settings, scope, data, items, courses, courseViews, rows, now, origin: raw.origin || '', lastSync: raw.lastSync || null, lastScan: raw.lastScan || null,
      sync: raw.sync || null, needsLogin: !!raw.needsLogin, background: raw[K().bg] || '',
      prefersDark: !!(root.matchMedia && root.matchMedia('(prefers-color-scheme: dark)').matches) };
  }

  /** What the grade engine needs for one course: the work Schoology showed scores for, plus the student's own setup. */
  function gradeCourse(ctx, courseId) {
    const cfg = ctx.data.gradeConfig[courseId] || {};
    const rows = ctx.rows.filter((r) => r.courseId === courseId);
    const categories = Array.isArray(cfg.categories) ? cfg.categories : [];
    const byName = new Map(categories.map((c) => [String(c.name).toLowerCase(), c.id]));
    const assignments = rows.map((r) => {
      const score = r.score;
      return { id: r.id, name: r.title, categoryId: (cfg.assignCat && cfg.assignCat[r.id]) || (r.category ? (byName.get(r.category.toLowerCase()) || null) : null), categoryName: r.category,
        score: score ? score.score : null, max: score ? score.max : null, status: score ? 'graded' : (r.due && r.due.key < root.NexusAssignments.nowKey(ctx.now) && !r.submission ? 'ungraded' : 'ungraded') };
    });
    return { model: cfg.model === 'weighted' ? 'weighted' : 'points', categories, assignments, rounding: { decimals: Number.isInteger(cfg.decimals) ? cfg.decimals : 1 },
      missingPolicy: cfg.missingPolicy === 'ignore' ? 'ignore' : 'zero', letterOn: cfg.letterOn === 'raw' ? 'raw' : 'rounded' };
  }

  root.NexusModel = { load, gradeCourse };
})(globalThis);
