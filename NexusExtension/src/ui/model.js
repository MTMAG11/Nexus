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
    const raw = await area.get(['items', 'courses', 'lastSync', 'lastScan', 'sync', 'origin', 'needsLogin', 'nx:idHosts', 'nx:index', 'indexRun', 'nx:locked', 'nx:gradesState', K().settings, K().scope, K().bg, root.NexusCalStore.KEY]);
    const settings = root.NexusSettings.sanitize(raw[K().settings]);
    const stored = raw[K().scope] || 'local|unknown-user';
    let scope = stored, restricted = false, why = '';
    // The extension's own pages show an account only while it is confirmed.
    if (!identity && (raw['nx:locked'] || (raw[K().scope] && !root.NexusScope.isVerified(raw[K().scope])))) { restricted = true; why = 'unconfirmed'; scope = null; }
    if (identity) {
      const who = root.NexusScope.resolve(raw['nx:idHosts'] || {}, identity.host, identity.userId);
      scope = who.scope;
      if (!who.scope) { restricted = true; why = 'unconfirmed'; }
      else if (who.scope !== stored) { restricted = true; why = 'other-account'; }
    }
    const data = scope ? root.NexusStore.sanitizeData((await area.get(K().data(scope)))[K().data(scope)]) : root.NexusStore.emptyData();
    const items = restricted ? {} : (raw.items || {});
    const courses = restricted ? [] : (Array.isArray(raw.courses) ? raw.courses : []);
    const A = root.NexusAssignments;
    const clock = A.schoolClock(items, settings.sync.timeZone);
    const offset = clock.known ? clock.at(now) : null;
    const rawViews = A.courseList(courses, restricted ? {} : data.courses);
    // Resolve each cover to something that can be drawn: a picture kept on this device, a linked picture (only when allowed), or nothing.
    const wantIds = restricted ? [] : rawViews.map((v) => v.cover).filter((v) => root.NexusImages.ASSET_RE.test(v)).map((v) => v.slice(6));
    const assetKeys = wantIds.map((id) => root.NexusStore.KEYS.asset(scope, id));
    const assets = assetKeys.length ? await area.get(assetKeys) : {};
    let calm = false;
    try { calm = !!(root.matchMedia && root.matchMedia('(prefers-reduced-motion: reduce)').matches); } catch (_) { /* no preference to read */ }
    const moving = settings.images.animate === 'always' || (settings.images.animate !== 'never' && !calm);
    const courseViews = rawViews.map((v) => {
      let src = '', kind = '', blocked = '';
      if (root.NexusImages.ASSET_RE.test(v.cover)) { src = assets[root.NexusStore.KEYS.asset(scope, v.cover.slice(6))] || ''; kind = src ? 'local' : ''; if (!src) blocked = 'missing'; }
      else if (v.cover.startsWith('lib:')) { src = root.NexusMedia.url(v.cover.slice(4), moving); kind = src ? 'library' : ''; if (!src) blocked = 'missing'; }
      else if (v.cover.startsWith('https://')) { if (settings.images.remote) { src = v.cover; kind = 'remote'; } else blocked = 'remote-off'; }
      else if (v.cover) { src = v.cover; kind = 'local'; }
      return { ...v, coverRef: v.cover, cover: src, coverKind: kind, coverBlocked: blocked };
    });
    // Schoology's own grade report, as last read for this account.
    let report = null, legacy = false;
    if (scope && !restricted) {
      const gk = root.NexusStore.KEYS.grades(scope), oldScope = scope.split('|')[0] + '|unknown-user';
      const got = await area.get([gk, root.NexusStore.KEYS.data(oldScope)]);
      const saved = root.NexusReport.restore(got[gk]);
      const last = raw['nx:gradesState'] && raw['nx:gradesState'].scope === scope ? raw['nx:gradesState'] : null;
      report = { saved: !!saved, fetchedAt: saved ? saved.fetchedAt : 0, earlier: saved ? saved.earlier : [], state: last, ...root.NexusReport.match(saved, { courses, items: Object.values(items || {}), links: data.reportLinks }) };
      legacy = root.NexusScope.isVerified(scope) && !!got[root.NexusStore.KEYS.data(oldScope)];
    }
    const rows = A.rows(items, courses, restricted ? root.NexusStore.emptyData() : data, now, settings.sync.timeZone, report);
    // Events belong to the confirmed account. The calendar from before that (nx:cal) is shown only in a browser that has never
    // confirmed a Schoology account; to an account it is only offered, never assumed to be its own.
    const CS = root.NexusCalStore;
    let cal = CS.empty(), calLegacy = null, calBlocked = false;
    const unclaimed = CS.sanitize(raw[CS.KEY]);
    if (scope && !restricted && root.NexusScope.isVerified(scope)) {
      const key = CS.keyFor(scope);
      cal = CS.sanitize((await area.get(key))[key]);
      const offer = CS.offered(unclaimed, cal);
      if (offer.open) calLegacy = offer;
    } else if (!Object.keys(raw['nx:idHosts'] || {}).length && !restricted) cal = unclaimed;
    else calBlocked = true;
    return { cal, calLegacy, calBlocked, report, legacy, settings, scope: scope || stored, data: restricted ? root.NexusStore.emptyData() : data, items, courses, courseViews, rows, now, restricted, restrictedWhy: why, origin: raw.origin || '',
      lastSync: raw.lastSync || null, lastScan: raw.lastScan || null, sync: raw.sync || null, index: raw['nx:index'] && (raw['nx:index'].scope === scope) ? raw['nx:index'] : null, indexRun: raw.indexRun || null, needsLogin: !!raw.needsLogin, background: raw[K().bg] || '',
      identity: identity || null, offset, prefersDark: !!(root.matchMedia && root.matchMedia('(prefers-color-scheme: dark)').matches) };
  }

  const reportCourse = (ctx, courseId) => (ctx.report && ctx.report.matched[courseId]) || null;
  const periodsWithWork = (rc) => (rc ? rc.periods.filter((p) => p.items.length || p.categories.some((c) => c.items.length || root.NexusReport.hasGrade(c.grade))) : []);

  /**
   * The official grade of a course, or null. Schoology's report first; a grade you typed is kept and used only when the
   * report has none. With no course total, the latest named grading period that has a grade is shown under its name.
   * `period` asks for one grading period by name.
   */
  function officialOf(ctx, courseId, period) {
    const R = root.NexusReport, rc = reportCourse(ctx, courseId);
    if (rc) {
      const named = rc.periods.filter((p) => R.NAMED(p) && R.hasGrade(p.grade));
      const p = period ? named.find((x) => x.name === period) : null;
      const g = period ? (p && p.grade) : R.hasGrade(rc.grade) ? rc.grade : named.length ? named[named.length - 1].grade : null;
      if (g) return { letter: g.letter, percent: g.percent, percentShown: g.percentShown, period: period || (R.hasGrade(rc.grade) ? '' : named[named.length - 1].name), at: ctx.report.fetchedAt, src: 'schoology' };
    }
    const typed = root.NexusGradebook.officialOf(ctx.data, courseId);
    return typed && (!period || typed.period === period) ? typed : null;
  }

  /**
   * What the grade engine needs for one course. With Schoology's report and no setup of your own, it uses the report's
   * categories, weights and scores for one grading period. Otherwise: the scores collected from assignments, and your setup.
   */
  function gradeCourse(ctx, courseId, periodId) {
    const cfg = ctx.data.gradeConfig[courseId] || {};
    const withWork = cfg.model ? [] : periodsWithWork(reportCourse(ctx, courseId));
    const period = withWork.find((p) => p.id === periodId) || withWork[withWork.length - 1];
    if (period) {
      const categories = period.categories.filter((c) => typeof c.weight === 'number').map((c) => ({ id: c.id, name: c.name, weight: c.weight, official: root.NexusReport.hasGrade(c.grade) ? c.grade : null }));
      const items = [...period.categories.flatMap((c) => c.items.map((i) => [i, c])), ...period.items.map((i) => [i, null])];
      const assignments = items.map(([i, c]) => ({
        id: i.assignmentId || 'g' + i.id, name: i.title || 'Untitled', categoryId: c ? c.id : null, categoryName: c ? c.name : '',
        score: i.max !== null && i.score !== null ? i.score : null, max: i.max, gradeText: i.letter || i.percentShown || i.exception || '',
        status: i.exempt || /exempt|excused/i.test(i.exception) ? 'exempt' : i.missing && i.score === null ? 'missing' : i.score !== null && i.max !== null ? 'graded' : 'ungraded',
      }));
      return { source: 'report', period: period.id, periods: withWork.map((p) => ({ id: p.id, name: p.name || 'No grading period' })), model: categories.length ? 'weighted' : 'points', categories, assignments,
        rounding: { decimals: Number.isInteger(cfg.decimals) ? cfg.decimals : 2 }, missingPolicy: cfg.missingPolicy === 'zero' ? 'zero' : 'ignore', letterOn: 'rounded' };
    }
    const rows = ctx.rows.filter((r) => r.courseId === courseId);
    const categories = Array.isArray(cfg.categories) ? cfg.categories : [];
    const byName = new Map(categories.map((c) => [String(c.name).toLowerCase(), c.id]));
    const assignments = rows.map((r) => {
      const score = r.score;
      return { id: r.id, name: r.title, categoryId: (cfg.assignCat && cfg.assignCat[r.id]) || (r.category ? (byName.get(r.category.toLowerCase()) || null) : null), categoryName: r.category,
        score: score ? score.score : null, max: score ? score.max : null, gradeText: r.grade || '', status: score ? 'graded' : (r.due && r.due.key < root.NexusAssignments.nowKey(ctx.now, ctx.offset) && !r.submission ? 'ungraded' : 'ungraded') };
    });
    return { source: 'collected', period: '', periods: [], model: cfg.model === 'weighted' ? 'weighted' : 'points', categories, assignments, rounding: { decimals: Number.isInteger(cfg.decimals) ? cfg.decimals : 1 },
      missingPolicy: cfg.missingPolicy === 'ignore' ? 'ignore' : 'zero', letterOn: cfg.letterOn === 'raw' ? 'raw' : 'rounded' };
  }

  root.NexusModel = { load, gradeCourse, officialOf, reportCourse };
})(globalThis);
