// GPA calculation. Schools differ, so everything here is configuration: the scale, the extra points for honors or AP
// work, credits, and which courses count. A result is a calculation, never an official transcript figure.
(function (root) {
  'use strict';
  const finite = (v) => typeof v === 'number' && Number.isFinite(v);

  /** A common US scale as a starting point. The student can change every value. */
  const STANDARD_SCALE = [
    { letter: 'A+', points: 4.0 }, { letter: 'A', points: 4.0 }, { letter: 'A-', points: 3.7 }, { letter: 'B+', points: 3.3 },
    { letter: 'B', points: 3.0 }, { letter: 'B-', points: 2.7 }, { letter: 'C+', points: 2.3 }, { letter: 'C', points: 2.0 },
    { letter: 'C-', points: 1.7 }, { letter: 'D+', points: 1.3 }, { letter: 'D', points: 1.0 }, { letter: 'D-', points: 0.7 }, { letter: 'F', points: 0 },
  ];
  const DEFAULT_LEVELS = { regular: 0, honors: 0.5, ap: 1.0 };

  /** Grade points for a letter, or null when the scale has no such letter. */
  const pointsFor = (letter, scale) => {
    const row = (scale || STANDARD_SCALE).find((r) => r.letter.toLowerCase() === String(letter || '').trim().toLowerCase());
    return row ? row.points : null;
  };

  /**
   * courses: [{ id, name, letter, credits, level, term, include, manual }]
   * config: { scale, levels: { honors, ap, ...custom }, scaleCap: number|null }
   * Returns { weighted, unweighted, credits, counted, skipped: [{id, why}] } (GPA values are null with nothing to count).
   */
  function calculate(courses, config) {
    const cfg = config || {};
    const levels = { ...DEFAULT_LEVELS, ...(cfg.levels || {}) };
    let wSum = 0, uSum = 0, credits = 0, counted = 0;
    const skipped = [];
    for (const c of courses || []) {
      if (c.include === false) { skipped.push({ id: c.id, why: 'excluded' }); continue; }
      const credit = finite(c.credits) ? c.credits : 1;
      if (credit <= 0) { skipped.push({ id: c.id, why: 'no credit' }); continue; }
      const base = pointsFor(c.letter, cfg.scale);
      if (base === null) { skipped.push({ id: c.id, why: 'no grade' }); continue; }
      const bonus = base > 0 ? (levels[c.level || 'regular'] || 0) : 0; // extra points are not added to an F
      let weighted = base + bonus;
      if (finite(cfg.scaleCap)) weighted = Math.min(weighted, cfg.scaleCap);
      wSum += weighted * credit; uSum += base * credit; credits += credit; counted++;
    }
    const r = (v) => Math.round(v * 1000) / 1000;
    return { weighted: credits ? r(wSum / credits) : null, unweighted: credits ? r(uSum / credits) : null, credits, counted, skipped };
  }

  /** The same calculation for each term, and for everything together. */
  function byTerm(courses, config) {
    const terms = [...new Set((courses || []).map((c) => c.term || 'Unassigned'))];
    return {
      terms: terms.map((t) => ({ term: t, ...calculate((courses || []).filter((c) => (c.term || 'Unassigned') === t), config) })),
      cumulative: calculate(courses, config),
    };
  }

  root.NexusGPA = { STANDARD_SCALE, DEFAULT_LEVELS, pointsFor, calculate, byTerm };
})(globalThis);
