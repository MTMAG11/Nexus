// What the grade report says about where a grade comes from, and what changed between two readings of it. Pure functions.
// Nothing here is advice, a mastery score or a guess at why a grade moved: it is arithmetic on the scores Schoology
// showed, and it says when that arithmetic does not reproduce Schoology's own grade. See docs/insights.md.
(function (root) {
  'use strict';
  const G = () => root.NexusGrades;
  const finite = (v) => typeof v === 'number' && Number.isFinite(v);
  const CHANGE_TYPES = ['graded', 'rescored', 'withdrawn', 'missing', 'unmissing', 'exempt', 'unexempt', 'category', 'weight'];
  const CHANGES_MAX = 5000;
  /** How close the calculation has to be to Schoology's grade before its parts are presented as explaining it. */
  const TOLERANCE = 0.5;

  /**
   * `base` is what the grade engine is given for one period (NexusModel.gradeCourse); `official` its official percentage,
   * or null. Returns null when nothing can be counted.
   */
  function analyse(base, official) {
    const all = G().compute(base);
    if (all.percent === null) return null;
    const matches = finite(official) ? Math.abs(all.percent - official) <= TOLERANCE : null;
    const counted = base.assignments.filter((a) => G().classify(a, base.missingPolicy).kind === 'counted'
      && (base.model !== 'weighted' || base.categories.some((c) => c.id === a.categoryId)));
    const catName = new Map(base.categories.map((c) => [c.id, c.name]));
    // The effect of one score is the grade with it minus the grade without it, worked out by the same engine.
    const assessments = counted.map((a) => {
      const without = G().compute({ ...base, assignments: base.assignments.filter((x) => x !== a) }).percent;
      const c = G().classify(a, base.missingPolicy);
      return { id: a.id, name: a.name, category: catName.get(a.categoryId) || '', earned: c.earned, possible: c.possible,
        percent: c.possible > 0 ? (c.earned / c.possible) * 100 : null, effect: without === null ? null : all.percent - without };
    });
    const categories = all.categories.map((r) => {
      const given = base.categories.find((c) => c.id === r.id) || {};
      const inside = base.assignments.filter((a) => a.categoryId === r.id);
      return { id: r.id, name: r.name, weight: r.weight, official: given.official || null, percent: r.percent, counted: r.count, listed: inside.length,
        // How many points of the final percentage are lost here: its share of the weight times what is short of 100%.
        lost: base.model === 'weighted' && finite(r.weightUsed) && r.percent !== null ? Math.max(0, (r.weightUsed / 100) * (100 - r.percent)) : null };
    }).sort((a, b) => (b.lost ?? -1) - (a.lost ?? -1));
    const limits = [];
    const uncounted = base.assignments.length - counted.length;
    if (uncounted) limits.push(`${uncounted} listed item${uncounted === 1 ? ' is' : 's are'} not counted here (not graded yet, exempt, letter or rubric only, or without a weighted category).`);
    limits.push('Your grade report doesn’t show dropped scores, extra credit rules, rounding or if your teacher changed something, so those aren’t counted.');
    return { percent: all.percent, official: finite(official) ? official : null, matches, categories, assessments,
      pulledDown: assessments.filter((a) => a.effect !== null && a.effect < -0.005).sort((a, b) => a.effect - b.effect),
      lowest: assessments.filter((a) => a.percent !== null && a.percent < 100).sort((a, b) => a.percent - b.percent),
      limits };
  }

  /** Points earned over points possible by course folder (the teacher's own grouping). Not a grade: weights are ignored. */
  function byFolder(assessments, items) {
    const groups = new Map();
    for (const a of assessments) {
      const item = (items || {})[a.id];
      const folder = item && Array.isArray(item.folder) && item.folder[0];
      if (!folder || !(a.possible > 0)) continue;
      const g = groups.get(folder) || { name: folder, earned: 0, possible: 0, count: 0 };
      g.earned += a.earned; g.possible += a.possible; g.count++;
      groups.set(folder, g);
    }
    return [...groups.values()].map((g) => ({ ...g, percent: (g.earned / g.possible) * 100 })).sort((a, b) => a.percent - b.percent);
  }

  // ---------- what changed between two readings
  const valueOf = (i) => (i.score !== null && i.score !== undefined && i.max !== null && i.max !== undefined ? `${i.score} / ${i.max}` : i.percentShown || (finite(i.percent) ? `${i.percent}%` : '') || i.letter || '');
  const gradeText = (g) => (g ? g.percentShown || (finite(g.percent) ? `${g.percent}%` : '') || g.letter || '' : '');
  const itemsOf = (p) => [...p.items, ...p.categories.flatMap((c) => c.items)];

  /**
   * Changes Schoology showed between the report read before and this one, for courses linked to a course here
   * (`matched`: local id -> report course). Only what is in both readings, or new in a period already known, counts:
   * something that is merely absent may not have been read, so it is never reported as removed.
   */
  function changes(before, after, matched, at) {
    const out = [];
    const old = new Map(((before && before.courses) || []).map((c) => [c.id, c]));
    const ids = new Set(((after && after.courses) || []).map((c) => c.id));
    for (const [courseId, rc] of Object.entries(matched || {})) {
      const was = old.get(rc.id);
      if (!was || !ids.has(rc.id)) continue;
      for (const p of rc.periods) {
        const q = was.periods.find((x) => x.id === p.id);
        if (!q) continue;
        const add = (t, n, from, to) => out.push({ c: courseId, p: p.name || '', t, n: String(n || '').slice(0, 150), from: String(from || '').slice(0, 30), to: String(to || '').slice(0, 30), at });
        // A row's identity is its number and the work it links to; a number reused for other work is not the same row.
        const rows = new Map();
        for (const i of itemsOf(q)) rows.set(i.id, [...(rows.get(i.id) || []), i]);
        const earlier = (i) => (rows.get(i.id) || []).find((b) => !b.key || !i.key || b.key === i.key);
        for (const i of itemsOf(p)) {
          const b = earlier(i) || { graded: false, missing: false, exempt: false };
          const name = i.title || 'Untitled';
          if (i.graded && !b.graded) add('graded', name, '', valueOf(i));
          else if (i.graded && b.graded && valueOf(i) !== valueOf(b)) add('rescored', name, valueOf(b), valueOf(i));
          else if (!i.graded && b.graded && !i.exempt) add('withdrawn', name, valueOf(b), '');
          if (!!i.missing !== !!b.missing) add(i.missing ? 'missing' : 'unmissing', name, '', '');
          if (!!i.exempt !== !!b.exempt) add(i.exempt ? 'exempt' : 'unexempt', name, '', '');
        }
        for (const c of p.categories) {
          const b = q.categories.find((x) => x.id === c.id);
          if (!b) continue;
          if (gradeText(c.grade) !== gradeText(b.grade)) add('category', c.name, gradeText(b.grade), gradeText(c.grade));
          if (finite(c.weight) && finite(b.weight) && c.weight !== b.weight) add('weight', c.name, `${b.weight}%`, `${c.weight}%`);
        }
      }
    }
    return out;
  }

  /** Adds changes to what is recorded. Like grade history: nothing is ever thinned; when full, nothing more is added. */
  const record = (list, found) => (list.length + found.length > CHANGES_MAX ? list : [...list, ...found]);

  function sentence(e) {
    const arrow = e.from && e.to ? `${e.from} → ${e.to}` : e.to || e.from;
    return {
      graded: `${e.n}: graded ${arrow}`, rescored: `${e.n}: score changed ${arrow}`, withdrawn: `${e.n}: grade no longer shown (was ${e.from})`,
      missing: `${e.n}: marked Missing`, unmissing: `${e.n}: no longer marked Missing`, exempt: `${e.n}: marked exempt`, unexempt: `${e.n}: no longer exempt`,
      category: `${e.n} category: ${arrow || 'grade changed'}`, weight: `${e.n} weight: ${arrow}`,
    }[e.t] || e.n;
  }

  root.NexusInsights = { TOLERANCE, CHANGE_TYPES, CHANGES_MAX, analyse, byFolder, changes, record, sentence };
})(globalThis);
