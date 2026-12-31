// Grade calculation. Pure: plain data in, plain data out, no browser or Schoology code. Nothing here ever changes
// its input, so official records stay official and a simulation is a separate copy.
//
// What is supported (each has tests): total points; weighted categories; weighted grading periods; a final
// exam weight; extra credit; exempt and ungraded work; missing work counted as zero or ignored; dropping the lowest
// scores in a category; rounding to whole numbers or decimals; letter scales; what-if changes and added work;
// the score needed to reach a target. It does NOT guess a school's policy: whatever is not configured is not applied.
(function (root) {
  'use strict';

  const DEFAULT_SCALE = [
    { min: 93, letter: 'A' }, { min: 90, letter: 'A-' }, { min: 87, letter: 'B+' }, { min: 83, letter: 'B' }, { min: 80, letter: 'B-' },
    { min: 77, letter: 'C+' }, { min: 73, letter: 'C' }, { min: 70, letter: 'C-' }, { min: 67, letter: 'D+' }, { min: 63, letter: 'D' },
    { min: 60, letter: 'D-' }, { min: 0, letter: 'F' },
  ];

  const finite = (v) => typeof v === 'number' && Number.isFinite(v);

  /** Rounds a percentage. mode: 'half-up' (default) or 'none'. */
  function round(value, rounding) {
    const r = rounding || {};
    if (r.mode === 'none') return value;
    const d = Number.isInteger(r.decimals) ? Math.min(4, Math.max(0, r.decimals)) : 0;
    const f = 10 ** d;
    // The tiny nudge makes 89.5 round to 90 even though 89.5 is stored as 89.4999999.
    return Math.round((value + Number.EPSILON * Math.abs(value)) * f + 1e-9) / f;
  }

  function letterFor(percent, scale) {
    if (!finite(percent)) return null;
    const rows = [...(scale && scale.length ? scale : DEFAULT_SCALE)].sort((a, b) => b.min - a.min);
    return (rows.find((r) => percent >= r.min) || rows[rows.length - 1]).letter;
  }

  /** How one assignment counts: 'counted' (with earned/possible), or why it does not. */
  function classify(a, missingPolicy) {
    if (a.status === 'exempt' || a.status === 'excused') return { kind: 'excluded', why: 'exempt' };
    if (a.status === 'missing') {
      if (missingPolicy === 'ignore') return { kind: 'excluded', why: 'missing (ignored)' };
      if (!(finite(a.max) && a.max >= 0)) return { kind: 'excluded', why: 'no maximum' };
      return { kind: 'counted', earned: 0, possible: a.extraCredit ? 0 : a.max, missing: true };
    }
    if (!finite(a.score) || a.status === 'ungraded') return { kind: 'excluded', why: 'not graded' };
    if (!finite(a.max) || a.max < 0) return { kind: 'excluded', why: 'no maximum' };
    if (a.max === 0 && !a.extraCredit) return { kind: 'excluded', why: 'zero points possible' };
    return { kind: 'counted', earned: a.score, possible: a.extraCredit ? 0 : a.max };
  }

  /** Totals for one category: applies drops, returns earned, possible, which were dropped. */
  function categoryTotals(items, drop) {
    const counted = items.filter((x) => x.c.kind === 'counted');
    let dropped = [];
    const droppable = counted.filter((x) => x.c.possible > 0);
    const n = Math.min(Math.max(0, drop | 0), Math.max(0, droppable.length - 1));
    if (n > 0) {
      dropped = droppable
        .map((x, i) => ({ x, i, pct: x.c.earned / x.c.possible }))
        .sort((a, b) => a.pct - b.pct || a.i - b.i).slice(0, n).map((d) => d.x);
    }
    let earned = 0, possible = 0;
    for (const x of counted) { if (dropped.includes(x)) continue; earned += x.c.earned; possible += x.c.possible; }
    return { earned, possible, count: counted.length - dropped.length, dropped: dropped.map((d) => d.a.id) };
  }

  /**
   * One course (or one grading period) to a grade.
   * course: { model: 'points' | 'weighted', categories: [{ id, name, weight, dropLowest }], assignments: [...],
   *           missingPolicy: 'zero' | 'ignore', rounding: { mode, decimals }, scale, letterOn: 'rounded' | 'raw' }
   * assignment: { id, name, categoryId, score, max, status, extraCredit }
   */
  function compute(course) {
    const c = course || {};
    const model = c.model === 'weighted' ? 'weighted' : 'points';
    const cats = c.categories || [];
    const notes = [];
    const classified = (c.assignments || []).map((a) => ({ a, c: classify(a, c.missingPolicy || 'zero') }));
    const byCat = new Map();
    const uncategorised = [];
    for (const x of classified) {
      const cat = cats.find((k) => k.id === x.a.categoryId);
      if (!cat) { uncategorised.push(x); continue; }
      if (!byCat.has(cat.id)) byCat.set(cat.id, []);
      byCat.get(cat.id).push(x);
    }

    let percent = null, complete = true;
    const catResults = cats.map((cat) => {
      const t = categoryTotals(byCat.get(cat.id) || [], cat.dropLowest);
      return { id: cat.id, name: cat.name, weight: finite(cat.weight) ? cat.weight : null, ...t, percent: t.possible > 0 ? (t.earned / t.possible) * 100 : null };
    });

    if (model === 'points') {
      let earned = 0, possible = 0;
      for (const r of catResults) { earned += r.earned; possible += r.possible; }
      const rest = categoryTotals(uncategorised, 0);
      earned += rest.earned; possible += rest.possible;
      if (possible > 0) percent = (earned / possible) * 100;
      else notes.push('Nothing counts yet, so there’s no grade.');
    } else {
      if (uncategorised.some((x) => x.c.kind === 'counted')) {
        notes.push('Some work doesn’t have a category, so it’s not in the weighted grade.');
        complete = false;
      }
      const missingWeight = catResults.filter((r) => r.weight === null);
      if (missingWeight.length) { notes.push('A category has no weight set: ' + missingWeight.map((r) => r.name).join(', ') + '.'); complete = false; }
      const usable = catResults.filter((r) => r.weight !== null && r.percent !== null);
      const totalWeight = usable.reduce((s, r) => s + r.weight, 0);
      const declared = catResults.reduce((s, r) => s + (r.weight || 0), 0);
      if (Math.abs(declared - 100) > 0.01 && declared > 0) notes.push(`The category weights add up to ${Math.round(declared * 100) / 100}, not 100.`);
      if (usable.length < catResults.filter((r) => r.weight !== null).length) notes.push('Categories with nothing graded yet are left out, so the other weights are scaled up to 100%.');
      if (totalWeight > 0) {
        percent = usable.reduce((s, r) => s + r.percent * r.weight, 0) / totalWeight;
        for (const r of usable) r.weightUsed = (r.weight / totalWeight) * 100;
      } else notes.push('Nothing counts yet, so there’s no grade.');
    }

    const rounded = percent === null ? null : round(percent, c.rounding);
    const lettered = percent === null ? null : letterFor(c.letterOn === 'raw' ? percent : rounded, c.scale);
    return { percent, rounded, letter: lettered, categories: catResults, notes, complete, model };
  }

  /** Grading periods (terms, quarters…) with weights into one course grade. periods: [{ id, name, weight, course }] */
  function computePeriods(periods, options) {
    const o = options || {};
    const results = (periods || []).map((p) => ({ id: p.id, name: p.name, weight: finite(p.weight) ? p.weight : null, result: compute(p.course) }));
    const notes = [];
    const usable = results.filter((r) => r.weight !== null && r.result.percent !== null);
    const total = usable.reduce((s, r) => s + r.weight, 0);
    let percent = null;
    if (results.some((r) => r.weight === null)) notes.push('A grading period has no weight set.');
    if (usable.length < results.length) notes.push('Periods with no grade yet are left out and the other weights are scaled up.');
    if (total > 0) percent = usable.reduce((s, r) => s + r.result.percent * r.weight, 0) / total;
    const rounded = percent === null ? null : round(percent, o.rounding);
    return { percent, rounded, letter: percent === null ? null : letterFor(rounded, o.scale), periods: results, notes };
  }

  /** A final exam worth `weight` percent of the course; the rest comes from `base`. */
  function withFinal(basePercent, weight, examPercent, rounding, scale) {
    if (!finite(basePercent) || !finite(weight) || weight < 0 || weight > 100) return null;
    if (!finite(examPercent)) return null;
    const percent = basePercent * (1 - weight / 100) + examPercent * (weight / 100);
    const rounded = round(percent, rounding);
    return { percent, rounded, letter: letterFor(rounded, scale) };
  }

  /** What the exam must score (percent) to reach `target`, given the rest of the course. */
  function neededOnFinal(basePercent, weight, target, ceiling) {
    if (!finite(basePercent) || !finite(weight) || weight <= 0 || weight > 100 || !finite(target)) return { ok: false, reason: 'Needs the current grade, the exam weight and a target.' };
    const needed = (target - basePercent * (1 - weight / 100)) / (weight / 100);
    const max = finite(ceiling) ? ceiling : 100;
    return { ok: true, needed: Math.max(0, needed), alreadyThere: needed <= 0, achievable: needed <= max, ceiling: max,
      bestPossible: basePercent * (1 - weight / 100) + max * (weight / 100) };
  }

  const clone = (v) => JSON.parse(JSON.stringify(v));

  /**
   * Applies a what-if scenario to a copy. Nothing in `course` changes.
   * scenario: { changes: { [assignmentId]: { score?, max?, status?, extraCredit? } }, added: [assignment], removed: [id] }
   */
  function simulate(course, scenario) {
    const s = scenario || {};
    const copy = clone(course);
    const gone = new Set(s.removed || []);
    copy.assignments = (copy.assignments || []).filter((a) => !gone.has(a.id)).map((a) => {
      const change = (s.changes || {})[a.id];
      if (!change) return a;
      const next = { ...a };
      if ('score' in change) next.score = change.score;
      if ('max' in change) next.max = change.max;
      if ('extraCredit' in change) next.extraCredit = change.extraCredit;
      if ('status' in change) next.status = change.status;
      else if ('score' in change && finite(change.score) && (a.status === 'missing' || a.status === 'ungraded')) next.status = 'graded';
      next.hypothetical = true;
      return next;
    });
    for (const add of s.added || []) copy.assignments.push({ status: 'graded', ...clone(add), hypothetical: true });
    return copy;
  }

  /**
   * The lowest score on a new assignment worth `max` points in `categoryId` that reaches `target` percent.
   * Works for every model by searching, because dropped scores make the grade a step function of the score.
   */
  function neededScore(course, target, spec) {
    const sp = spec || {};
    const max = finite(sp.max) && sp.max > 0 ? sp.max : null;
    if (!finite(target) || max === null) return { ok: false, reason: 'Needs a target and the points the assignment is worth.' };
    const make = (score) => simulate(course, { added: [{ id: '__target__', name: 'Target', categoryId: sp.categoryId, score, max, status: 'graded', extraCredit: !!sp.extraCredit }] });
    const at = (score) => compute(make(score));
    const base = compute(course);
    const gradeAt = (score) => { const r = at(score); return r.percent === null ? -Infinity : (course.rounding && sp.useRounded ? r.rounded : r.percent); };
    if ((course.model === 'weighted') && !(course.categories || []).find((c) => c.id === sp.categoryId)) {
      return { ok: false, reason: 'Pick the category this assignment belongs to.' };
    }
    if ((course.model === 'weighted') && base.notes.some((n) => /no weight/.test(n))) {
      return { ok: false, reason: 'Every category needs a weight before a target can be worked out.' };
    }
    const top = gradeAt(max), bottom = gradeAt(0);
    const assumptions = ['Assumes the assignment is worth ' + max + ' points in this category.', 'This is if everything else stays how it is now.'];
    if (bottom >= target) return { ok: true, alreadyThere: true, needed: 0, percent: 0, achievable: true, best: top, assumptions };
    if (top < target) return { ok: true, achievable: false, needed: null, best: top, assumptions,
      reason: `Even full marks (${max}/${max}) gives ${Math.round(top * 100) / 100}%, below ${target}%.` };
    let lo = 0, hi = max;
    for (let i = 0; i < 60; i++) { const mid = (lo + hi) / 2; if (gradeAt(mid) >= target) hi = mid; else lo = mid; }
    const needed = Math.ceil(hi * 100 - 1e-6) / 100;
    return { ok: true, achievable: true, needed, percent: (needed / max) * 100, best: top, assumptions };
  }

  /** Compares the grade worked out here with the one the school shows. Never adjusts either. */
  function compareToOfficial(calculatedPercent, officialPercent, tolerance = 0.5) {
    if (!finite(calculatedPercent) || !finite(officialPercent)) return { known: false };
    const diff = calculatedPercent - officialPercent;
    return { known: true, diff, matches: Math.abs(diff) <= tolerance, tolerance };
  }

  /** Reads "18/20", "18 / 20", "18.5/20.0" into numbers. Anything else is unknown. */
  function parseScore(text) {
    const m = /^\s*(-?\d+(?:\.\d+)?)\s*\/\s*(\d+(?:\.\d+)?)\s*$/.exec(String(text ?? ''));
    return m ? { score: parseFloat(m[1]), max: parseFloat(m[2]) } : null;
  }

  root.NexusGrades = { DEFAULT_SCALE, round, letterFor, classify, compute, computePeriods, withFinal, neededOnFinal, simulate, neededScore, compareToOfficial, parseScore };
})(globalThis);
