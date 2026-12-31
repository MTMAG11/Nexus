// What-if grades for Schoology's own grade report. Pure: report data in, numbers out. It reuses the grade engine
// (NexusGrades.compute and simulate) that the Nexus Grades simulator uses, and it never touches anything stored:
// the scores here are hypothetical, live only in the page that asked, and are never grade history.
(function (root) {
  'use strict';
  const G = () => root.NexusGrades, R = () => root.NexusReport;
  const finite = (v) => typeof v === 'number' && Number.isFinite(v);

  /**
   * The engine's course for one grading period of a report course: its categories and weights, and each item with the score
   * Schoology shows. `opts`: { decimals, missingPolicy ('ignore' | 'zero'), scale }.
   */
  function baseOf(period, opts) {
    const o = opts || {};
    const categories = (period.categories || []).filter((c) => typeof c.weight === 'number').map((c) => ({ id: c.id, name: c.name, weight: c.weight, official: R().hasGrade(c.grade) ? c.grade : null }));
    const rows = [...(period.categories || []).flatMap((c) => (c.items || []).map((i) => [i, c])), ...(period.items || []).map((i) => [i, null])];
    const assignments = rows.map(([i, c]) => ({
      id: i.assignmentId || 'g' + i.id, rowId: i.id, name: i.title || 'Untitled', categoryId: c ? c.id : null, categoryName: c ? c.name : '',
      score: i.max !== null && i.score !== null ? i.score : null, max: i.max, gradeText: i.letter || i.percentShown || i.exception || '',
      status: i.exempt || /exempt|excused/i.test(i.exception || '') ? 'exempt' : i.missing && i.score === null ? 'missing' : i.score !== null && i.max !== null ? 'graded' : 'ungraded',
    }));
    const base = { source: 'report', period: period.id, model: categories.length ? 'weighted' : 'points', categories, assignments,
      rounding: { decimals: Number.isInteger(o.decimals) ? o.decimals : 2 }, missingPolicy: o.missingPolicy === 'zero' ? 'zero' : 'ignore', letterOn: 'rounded' };
    if (Array.isArray(o.scale) && o.scale.length) base.scale = o.scale;
    return base;
  }

  /**
   * The scenario for typed values. entries: { [assignmentId]: { score, max, exclude } } where score and max are numbers or
   * null/'' for "not entered". A score needs a maximum, from the report or typed; without one it is listed in `needsMax`
   * and not applied. Returns { scenario, applied, needsMax, excluded }.
   */
  function scenarioOf(base, entries) {
    const changes = {}, removed = [], needsMax = [];
    let applied = 0;
    for (const a of base.assignments) {
      const e = (entries || {})[a.id];
      if (!e) continue;
      if (e.exclude) { removed.push(a.id); applied++; continue; }
      if (!finite(e.score)) continue;
      const max = finite(e.max) ? e.max : a.max;
      if (!finite(max) || max <= 0) { needsMax.push(a.id); continue; }
      changes[a.id] = { score: e.score, max, status: 'graded' };
      applied++;
    }
    return { scenario: { changes, removed }, applied, needsMax, excluded: removed.length };
  }

  /**
   * One course: its grading periods (each { id, name, weight, base }) with and without the typed values.
   * Returns { periods: [{ id, baseline, result }], overall: { baseline, result }, applied, needsMax, weighted }.
   */
  function evaluate(periods, entries) {
    const G_ = G();
    let applied = 0; const needsMax = [];
    const out = periods.map((p) => {
      const s = scenarioOf(p.base, entries);
      applied += s.applied; needsMax.push(...s.needsMax);
      const baseline = G_.compute(p.base), result = s.applied ? G_.compute(G_.simulate(p.base, s.scenario)) : baseline;
      return { id: p.id, name: p.name, weight: p.weight, baseline, result, applied: s.applied };
    });
    const weighted = out.length > 1 && out.every((p) => finite(p.weight));
    let overall;
    if (weighted) {
      const mk = (key) => G_.computePeriods(periods.map((p, i) => ({ id: p.id, name: p.name, weight: p.weight, course: key === 'result' ? (out[i].applied ? G_.simulate(p.base, scenarioOf(p.base, entries).scenario) : p.base) : p.base })),
        { rounding: periods[0].base.rounding, scale: periods[0].base.scale });
      overall = { baseline: mk('baseline'), result: mk('result') };
    } else if (out.length === 1) overall = { baseline: out[0].baseline, result: out[0].result };
    else overall = null;      // several periods with no weights: Schoology's course grade rule is not known, so none is guessed
    return { periods: out, overall, applied, needsMax, weighted };
  }

  /** Whether the engine's baseline matches the grade Schoology shows (within half a point), so the screen can say how far to trust it. */
  function trust(calculatedPercent, officialPercent) {
    if (!finite(calculatedPercent) || !finite(officialPercent)) return 'unknown';
    return Math.abs(calculatedPercent - officialPercent) <= 0.5 ? 'matches' : 'differs';
  }


  /**
   * Why the calculated baseline can differ from the grade Schoology records, found by measuring, never by adjusting.
   * `periods` as for evaluate; `recorded` is { percent, ... } of the course grade (or null). Returns
   * { gap, categories, notLeftOut, missing, alt, unusable, notes } where:
   *  - gap: calculated minus recorded, in percentage points (null when either is missing)
   *  - categories: every category whose own recorded grade differs from the calculation by more than half a point
   *  - unusable: work that carries a grade on the page but no points the engine can use (rubric, letter, text, no maximum)
   *  - missing: work marked Missing (left out here; `alt` is the baseline if Schoology counted each as zero)
   *  - notes: plain findings, each with the numbers behind it
   * What the report cannot show (extra credit, dropped scores, a teacher's override) is named, not guessed.
   */
  function diagnose(periods, recorded) {
    const G_ = G(), out = { gap: null, categories: [], unusable: [], missing: [], alt: null, notes: [] };
    const base = evaluate(periods, {});
    const calc = base.overall ? base.overall.baseline.percent : null;
    const rec = recorded && finite(recorded.percent) ? recorded.percent : null;
    if (finite(calc) && finite(rec)) out.gap = Math.round((calc - rec) * 100) / 100;
    for (const p of periods) {
      const res = G_.compute(p.base);
      for (const k of p.base.categories) {
        const mine = res.categories.find((x) => x.id === k.id);
        const off = k.official && finite(k.official.percent) ? k.official.percent : null;
        if (mine && finite(mine.percent) && finite(off) && Math.abs(mine.percent - off) > 0.5) out.categories.push({ name: k.name, recorded: off, calculated: Math.round(mine.percent * 100) / 100 });
        else if (mine && mine.percent === null && finite(off)) out.categories.push({ name: k.name, recorded: off, calculated: null });
      }
      for (const a of p.base.assignments) {
        if (a.status === 'ungraded' && a.gradeText && !/^(?:—|-)$/.test(a.gradeText)) out.unusable.push(a.name);
        if (a.status === 'missing') out.missing.push(a.name);
      }
    }
    if (out.missing.length) {
      const alt = periods.map((p) => ({ ...p, base: { ...p.base, missingPolicy: 'zero' } }));
      const o = evaluate(alt, {}).overall; out.alt = o ? o.baseline.percent : null;
    }
    if (finite(out.gap) && Math.abs(out.gap) > 0.5) {
      if (out.categories.length) out.notes.push(`${out.categories.map((c) => c.name).join(', ')} ${out.categories.length === 1 ? 'is' : 'are'} already off in its own recorded grade, so the difference starts there.`);
      if (out.unusable.length) out.notes.push(`${out.unusable.length} graded ${out.unusable.length === 1 ? 'item has' : 'items have'} no points to calculate with (rubric, letter or text grades): ${out.unusable.slice(0, 3).join(', ')}${out.unusable.length > 3 ? '…' : ''}.`);
      if (out.missing.length && finite(out.alt) && finite(rec)) out.notes.push(`${out.missing.length} Missing ${out.missing.length === 1 ? 'item is' : 'items are'} left out; counted as zero the baseline would be ${Math.round(out.alt * 100) / 100}%${Math.abs(out.alt - rec) < Math.abs(calc - rec) ? ', closer to the recorded grade' : ''}.`);
      if (!out.categories.length && !out.unusable.length && !out.missing.length) out.notes.push('Nothing on the page explains why. It could be extra credit, dropped scores, hidden items or something your teacher changed, those don’t show up in the report.');
    }
    return out;
  }

  root.NexusWhatIf = { baseOf, scenarioOf, evaluate, trust, diagnose };
})(globalThis);
