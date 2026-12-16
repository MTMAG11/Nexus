// Reads everything the screens need from extension storage and turns it into one plain object (`ctx`).
// Screens never write to storage themselves: they ask the background worker, which applies changes one at a time.
(function (root) {
  'use strict';
  const K = () => root.NexusStore.KEYS;

  /**
   * identity: { host, userId } for a Schoology page (the account that page shows), or nothing for the extension's own
   * pages (the account last confirmed). When the page's account cannot be told, or is not the account the collected
   * list belongs to, no personal data is returned at all (`restricted`).
   */
  async function load(area, now = Date.now(), identity) {
    const raw = await area.get(['items', 'courses', 'lastSync', 'lastScan', 'sync', 'origin', 'needsLogin', 'nx:idHosts', 'nx:index', 'indexRun', K().settings, K().scope, K().bg]);
    const settings = root.NexusSettings.sanitize(raw[K().settings]);
    const stored = raw[K().scope] || 'local|unknown-user';
    let scope = stored, restricted = false, why = '';
    if (identity) {
      const who = root.NexusScope.resolve(raw['nx:idHosts'] || {}, identity.host, identity.userId);
      scope = who.scope;
      if (!who.scope) { restricted = true; why = 'unconfirmed'; }
      else if (who.state === 'verified' && who.scope !== stored) { restricted = true; why = 'other-account'; }
      else if (who.state === 'host-only' && stored.split('|')[0] !== who.host && stored !== 'local|unknown-user') { restricted = true; why = 'other-account'; }
    }
    const data = scope ? root.NexusStore.sanitizeData((await area.get(K().data(scope)))[K().data(scope)]) : root.NexusStore.emptyData();
    const items = restricted ? {} : (raw.items || {});
    const courses = restricted ? [] : (Array.isArray(raw.courses) ? raw.courses : []);
    const A = root.NexusAssignments;
    const offset = restricted ? null : A.schoolOffset(raw.items || {});
    const rows = A.rows(items, courses, restricted ? root.NexusStore.emptyData() : data, now);
    const rawViews = A.courseList(courses, restricted ? {} : data.courses);
    // Resolve each cover to something that can be drawn: a picture kept on this device, a linked picture (only when allowed), or nothing.
    const wantIds = restricted ? [] : rawViews.map((v) => v.cover).filter((v) => root.NexusImages.ASSET_RE.test(v)).map((v) => v.slice(6));
    const assetKeys = wantIds.map((id) => root.NexusStore.KEYS.asset(scope, id));
    const assets = assetKeys.length ? await area.get(assetKeys) : {};
    const courseViews = rawViews.map((v) => {
      let src = '', kind = '', blocked = '';
      if (root.NexusImages.ASSET_RE.test(v.cover)) { src = assets[root.NexusStore.KEYS.asset(scope, v.cover.slice(6))] || ''; kind = src ? 'local' : ''; if (!src) blocked = 'missing'; }
      else if (v.cover.startsWith('https://')) { if (settings.images.remote) { src = v.cover; kind = 'remote'; } else blocked = 'remote-off'; }
      else if (v.cover) { src = v.cover; kind = 'local'; }
      return { ...v, coverRef: v.cover, cover: src, coverKind: kind, coverBlocked: blocked };
    });
    return { settings, scope: scope || stored, data: restricted ? root.NexusStore.emptyData() : data, items, courses, courseViews, rows, now, restricted, restrictedWhy: why, origin: raw.origin || '',
      lastSync: raw.lastSync || null, lastScan: raw.lastScan || null, sync: raw.sync || null, index: raw['nx:index'] && (raw['nx:index'].scope === scope) ? raw['nx:index'] : null, indexRun: raw.indexRun || null, needsLogin: !!raw.needsLogin, background: raw[K().bg] || '',
      identity: identity || null, offset, prefersDark: !!(root.matchMedia && root.matchMedia('(prefers-color-scheme: dark)').matches) };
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
        score: score ? score.score : null, max: score ? score.max : null, gradeText: r.grade || '', status: score ? 'graded' : (r.due && r.due.key < root.NexusAssignments.nowKey(ctx.now) && !r.submission ? 'ungraded' : 'ungraded') };
    });
    return { model: cfg.model === 'weighted' ? 'weighted' : 'points', categories, assignments, rounding: { decimals: Number.isInteger(cfg.decimals) ? cfg.decimals : 1 },
      missingPolicy: cfg.missingPolicy === 'ignore' ? 'ignore' : 'zero', letterOn: cfg.letterOn === 'raw' ? 'raw' : 'rounded' };
  }

  root.NexusModel = { load, gradeCourse };
})(globalThis);
