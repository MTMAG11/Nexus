// Grades as people actually see them: a letter, a percentage, points, or a letter AND a percentage. Pure functions, no
// browser or Schoology code. Rules this file never breaks:
//  - a letter is never turned into a percentage (an "A" is not 95%),
//  - an unknown grade is never treated as zero or left out of a count silently,
//  - an official grade is stored as given and is never replaced by a calculated one,
//  - the scale that turns a percentage into a letter ("grading scale") and the scale that turns a letter into points
//    ("GPA scale") are separate things, each with its own source (preset, or typed in by the student).
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const finite = (v) => typeof v === 'number' && Number.isFinite(v);

  // ---------- reading one grade as text
  /**
   * "A-", "92%", "92.5", "18/20", "A (92%)", "92% A" -> { kind, letter, percent, score, max }.
   * kind: 'letter' | 'percent' | 'points' | 'both' | 'unknown'. Whether a letter is a real label is decided against a scale,
   * not here, because other schools use other labels.
   */
  function parseGradeText(text) {
    const t = String(text ?? '').trim().replace(/\s+/g, ' ');
    const num = '(\\d{1,3}(?:\\.\\d+)?)';
    let m;
    if ((m = new RegExp('^' + num + ' ?/ ?' + '(\\d+(?:\\.\\d+)?)$').exec(t))) {
      const score = parseFloat(m[1]), max = parseFloat(m[2]);
      return { kind: 'points', letter: '', percent: max > 0 ? (score / max) * 100 : null, score, max };
    }
    if ((m = new RegExp('^([A-Za-z]{1,2}[+-]?) ?[\\(\\[]? ?' + num + ' ?%? ?[\\)\\]]?$').exec(t))) return { kind: 'both', letter: m[1].toUpperCase(), percent: parseFloat(m[2]), score: null, max: null };
    if ((m = new RegExp('^' + num + ' ?%? ?[\\(\\[]? ?([A-Za-z]{1,2}[+-]?) ?[\\)\\]]?$').exec(t))) return { kind: 'both', letter: m[2].toUpperCase(), percent: parseFloat(m[1]), score: null, max: null };
    if ((m = new RegExp('^' + num + ' ?%$').exec(t)) || (m = new RegExp('^' + num + '$').exec(t))) return { kind: 'percent', letter: '', percent: parseFloat(m[1]), score: null, max: null };
    if (/^[A-Za-z]{1,2}[+-]?$/.test(t)) return { kind: 'letter', letter: t.toUpperCase(), percent: null, score: null, max: null };
    return { kind: 'unknown', letter: '', percent: null, score: null, max: null };
  }

  // ---------- scales
  /** Starting points only. Nothing here is a school's official policy, and the screens say so. */
  const GRADING_PRESETS = [
    { id: 'plus-minus', name: 'Common plus/minus scale (93 / 90 / 87 …)', rows: [
      { letter: 'A+', min: 97 }, { letter: 'A', min: 93 }, { letter: 'A-', min: 90 }, { letter: 'B+', min: 87 }, { letter: 'B', min: 83 }, { letter: 'B-', min: 80 },
      { letter: 'C+', min: 77 }, { letter: 'C', min: 73 }, { letter: 'C-', min: 70 }, { letter: 'D+', min: 67 }, { letter: 'D', min: 63 }, { letter: 'D-', min: 60 }, { letter: 'F', min: 0 }] },
    { id: 'whole-letter', name: 'Whole letters (90 / 80 / 70 / 60)', rows: [{ letter: 'A', min: 90 }, { letter: 'B', min: 80 }, { letter: 'C', min: 70 }, { letter: 'D', min: 60 }, { letter: 'F', min: 0 }] },
  ];
  const GPA_PRESETS = [
    { id: 'plus-minus-4', name: '4.0 with plus/minus (A = 4.0, A- = 3.7 …)', rows: [
      { letter: 'A+', points: 4.0 }, { letter: 'A', points: 4.0 }, { letter: 'A-', points: 3.7 }, { letter: 'B+', points: 3.3 }, { letter: 'B', points: 3.0 }, { letter: 'B-', points: 2.7 },
      { letter: 'C+', points: 2.3 }, { letter: 'C', points: 2.0 }, { letter: 'C-', points: 1.7 }, { letter: 'D+', points: 1.3 }, { letter: 'D', points: 1.0 }, { letter: 'D-', points: 0.7 }, { letter: 'F', points: 0 }] },
    { id: 'whole-4', name: '4.0 whole letters (A = 4, B = 3 …)', rows: [{ letter: 'A', points: 4 }, { letter: 'B', points: 3 }, { letter: 'C', points: 2 }, { letter: 'D', points: 1 }, { letter: 'F', points: 0 }] },
  ];
  const LABEL = /^[A-Za-z][A-Za-z0-9+\-]{0,5}$/;

  /** Rows: [{ letter, min }]. Returns { ok, errors: [plain sentences] }. */
  function validateGradingScale(rows) {
    const errors = [];
    if (!Array.isArray(rows) || !rows.length) return { ok: false, errors: ['Add at least one grade.'] };
    const labels = new Set(), mins = new Set();
    for (const r of rows) {
      const l = String((r && r.letter) ?? '').trim();
      if (!LABEL.test(l)) errors.push(`“${l || '(blank)'}” is not a usable grade label (letters, up to 6 characters).`);
      else if (labels.has(l.toLowerCase())) errors.push(`The label ${l} appears twice.`);
      else labels.add(l.toLowerCase());
      if (!finite(r && r.min) || r.min < 0 || r.min > 1000) errors.push(`${l || 'A grade'} needs a starting percentage between 0 and 1000.`);
      else if (mins.has(r.min)) errors.push(`Two grades start at ${r.min}%, so ${r.min}% would have two letters.`);
      else mins.add(r.min);
    }
    if (!errors.length && !mins.has(0)) errors.push('Nothing covers scores below the lowest grade. Make the lowest grade start at 0.');
    return { ok: !errors.length, errors };
  }

  /** Rows: [{ letter, points }]. */
  function validateGpaScale(rows) {
    const errors = [];
    if (!Array.isArray(rows) || !rows.length) return { ok: false, errors: ['Add at least one grade with its points.'] };
    const labels = new Set();
    for (const r of rows) {
      const l = String((r && r.letter) ?? '').trim();
      if (!LABEL.test(l)) errors.push(`“${l || '(blank)'}” is not a usable grade label.`);
      else if (labels.has(l.toLowerCase())) errors.push(`The label ${l} appears twice.`);
      else labels.add(l.toLowerCase());
      if (!finite(r && r.points) || r.points < 0 || r.points > 10) errors.push(`${l || 'A grade'} needs points between 0 and 10.`);
    }
    return { ok: !errors.length, errors };
  }

  const cleanRows = (rows, key) => (Array.isArray(rows) ? rows : []).slice(0, 30).filter(U.isObject)
    .map((r) => ({ letter: String(r.letter ?? '').trim().slice(0, 6), [key]: U.num(r[key]) === null ? null : r[key] }));

  /** The percentage-to-letter step, using a grading scale. Null when there is no scale or no percentage. */
  function letterFor(percent, scale) {
    if (!finite(percent) || !Array.isArray(scale) || !scale.length) return null;
    const rows = [...scale].sort((a, b) => b.min - a.min);
    return (rows.find((r) => percent >= r.min) || rows[rows.length - 1]).letter;
  }
  const pointsFor = (letter, scale) => {
    const row = (scale || []).find((r) => String(r.letter).toLowerCase() === String(letter || '').trim().toLowerCase());
    return row ? row.points : null;
  };

  // ---------- GPA settings (per account) and the migration from the older shape
  const DEFAULT_LEVELS = [{ id: 'regular', name: 'Regular', bonus: 0 }, { id: 'honors', name: 'Honors', bonus: 0.5 }, { id: 'ap', name: 'AP', bonus: 1 }, { id: 'ib', name: 'IB', bonus: 1 }];

  /**
   * What the GPA tool is configured to do. Weighting is OFF unless the student turned it on, or had already used levels
   * above Regular in a GPA list (an earlier version), so nobody loses a setup. The scale falls back to a labelled preset.
   * `legacyLevels` is the old settings.gpa.levels object, used only to keep a bonus the student had changed.
   */
  function gpaConfig(stored, courses, legacyLevels) {
    const s = U.isObject(stored) ? stored : {};
    const usedLevels = (courses || []).some((c) => c && c.level && c.level !== 'regular')
      || (U.isObject(legacyLevels) && Object.entries(legacyLevels).some(([k, v]) => !((k === 'honors' && v === 0.5) || (k === 'ap' && v === 1))));   // a bonus changed in an earlier version counts as having set weighting up
    let levels;
    if (Array.isArray(s.levels) && s.levels.length) levels = s.levels.slice(0, 12).filter(U.isObject).map((l) => ({ id: String(l.id || '').replace(/[^\w-]/g, '').slice(0, 20), name: String(l.name || '').slice(0, 30), bonus: finite(l.bonus) ? U.clamp(l.bonus, 0, 4) : 0 })).filter((l) => l.id && l.name);
    else {
      levels = DEFAULT_LEVELS.map((l) => ({ ...l }));
      if (U.isObject(legacyLevels)) for (const l of levels) if (l.id in legacyLevels && finite(legacyLevels[l.id])) l.bonus = U.clamp(legacyLevels[l.id], 0, 4);
    }
    if (!levels.some((l) => l.id === 'regular')) levels.unshift({ id: 'regular', name: 'Regular', bonus: 0 });
    const gpaPreset = GPA_PRESETS.find((p) => p.id === s.gpaPreset) || GPA_PRESETS[0];
    const gradingPreset = GRADING_PRESETS.find((p) => p.id === s.gradingPreset) || GRADING_PRESETS[0];
    const customGpa = s.gpaSource === 'custom' && validateGpaScale(cleanRows(s.gpaScale, 'points')).ok ? cleanRows(s.gpaScale, 'points') : null;
    const customGrading = s.gradingSource === 'custom' && validateGradingScale(cleanRows(s.gradingScale, 'min')).ok ? cleanRows(s.gradingScale, 'min') : null;
    return {
      weighted: typeof s.weighted === 'boolean' ? s.weighted : usedLevels,
      creditsOn: s.creditsOn === true,
      levels,
      gpaSource: customGpa ? 'custom' : 'preset', gpaPreset: gpaPreset.id, gpaScale: customGpa || gpaPreset.rows.map((r) => ({ ...r })),
      gradingSource: customGrading ? 'custom' : 'preset', gradingPreset: gradingPreset.id, gradingScale: customGrading || gradingPreset.rows.map((r) => ({ ...r })),
      scaleConfirmed: s.scaleConfirmed === true,      // the student said these scales match their school
      periods: (Array.isArray(s.periods) ? s.periods : []).filter((p) => typeof p === 'string' && p.trim()).map((p) => p.trim().slice(0, 30)).slice(0, 12),
      period: typeof s.period === 'string' ? s.period.slice(0, 30) : '',      // '' = all courses together
    };
  }

  /** Where a scale came from, in words, so nothing is passed off as the school's policy. */
  const scaleSource = (cfg, which) => (which === 'gpa'
    ? (cfg.gpaSource === 'custom' ? 'entered by you' : 'a starting preset, not necessarily your school’s')
    : (cfg.gradingSource === 'custom' ? 'entered by you' : 'a starting preset, not necessarily your school’s'));

  // ---------- GPA
  /**
   * courses: [{ id, name, grade: { letter, percent } | null, credits, level, period, include }]
   * Returns the numbers AND what was left out and why, so a partial GPA can never pass for a complete one.
   */
  function gpa(courses, cfg, opts) {
    const o = opts || {};
    const list = (courses || []).filter((c) => !o.period || (c.period || '') === o.period);
    let uSum = 0, wSum = 0, credits = 0, counted = 0;
    const excluded = [], used = [];
    const levels = new Map((cfg.levels || []).map((l) => [l.id, l.bonus]));
    for (const c of list) {
      if (c.include === false) { excluded.push({ id: c.id, name: c.name, why: 'left out by you', gap: false }); continue; }
      const g = c.grade || {};
      let letter = '', how = '';
      if (g.letter) {
        letter = g.letter;
        if (pointsFor(letter, cfg.gpaScale) === null) { excluded.push({ id: c.id, name: c.name, why: `“${g.letter}” is not in your GPA scale`, gap: true }); continue; }
        how = 'letter';
      } else if (finite(g.percent)) {
        letter = letterFor(g.percent, cfg.gradingScale);
        if (!letter || pointsFor(letter, cfg.gpaScale) === null) { excluded.push({ id: c.id, name: c.name, why: 'its percentage has no letter in your scales', gap: true }); continue; }
        how = 'percent';
      } else { excluded.push({ id: c.id, name: c.name, why: 'no grade known', gap: true }); continue; }
      const credit = cfg.creditsOn ? (finite(c.credits) ? c.credits : null) : 1;
      if (credit === null || credit <= 0) { excluded.push({ id: c.id, name: c.name, why: 'no credit value', gap: true }); continue; }
      const base = pointsFor(letter, cfg.gpaScale);
      const bonus = cfg.weighted && base > 0 ? (levels.get(c.level || 'regular') || 0) : 0;
      uSum += base * credit; wSum += (base + bonus) * credit; credits += credit; counted++;
      used.push({ id: c.id, name: c.name, letter, points: base, how, credit });
    }
    const r = (v) => Math.round(v * 1000) / 1000;
    const assumptions = [];
    if (!cfg.creditsOn) assumptions.push('Every course counts the same (no credit values).');
    if (cfg.gpaSource !== 'custom' && !cfg.scaleConfirmed) assumptions.push('The GPA scale is a starting preset. Check it against your school’s.');
    if (used.some((u) => u.how === 'percent')) assumptions.push('Courses with only a percentage use the grading scale ' + (cfg.gradingSource === 'custom' ? 'you entered.' : 'preset (not necessarily your school’s).'));
    return {
      unweighted: credits ? r(uSum / credits) : null, weighted: cfg.weighted && credits ? r(wSum / credits) : null,
      counted, eligible: list.filter((c) => c.include !== false).length, credits, excluded, used, incomplete: excluded.some((e) => e.gap), assumptions,
    };
  }

  // ---------- observed grade history (course level)
  const sameGrade = (a, b) => (a.l || '') === (b.l || '') && (a.pct ?? null) === (b.pct ?? null) && !!a.gap === !!b.gap;
  /**
   * history: [{ c, p, l, pct, at, src, gap }]. Adds an observation only when it differs from the previous one for that course
   * and period, so refreshing does not fill storage. A moment with no grade is recorded once as a gap (never as zero).
   */
  function observe(history, obs, opts) {
    const o = opts || {};
    const list = Array.isArray(history) ? history : [];
    const entry = { c: String(obs.courseId), p: String(obs.period || ''), l: String(obs.letter || '').slice(0, 6), pct: finite(obs.percent) ? Math.round(obs.percent * 100) / 100 : null, at: obs.at || Date.now(), src: obs.src === 'schoology' ? 'schoology' : 'entered' };
    if (!entry.l && entry.pct === null) entry.gap = true;
    const prev = [...list].reverse().find((e) => e.c === entry.c && e.p === entry.p);
    if (prev && sameGrade(prev, entry)) return list;
    if (!prev && entry.gap) return list;         // nothing was ever recorded, so a gap says nothing
    // History is never thinned to make room. When it is full, nothing further is recorded, and the History tab says so.
    if (list.length >= (o.total || HISTORY_MAX)) return list;
    return [...list, entry];
  }
  const HISTORY_MAX = 20000;

  /** What a graph may draw: the recorded points, a kind, and when tracking began. Nothing is filled in between. */
  function series(history, courseId, opts) {
    const o = opts || {};
    const pts = (history || []).filter((e) => e.c === String(courseId) && (o.period === undefined || e.p === o.period) && (!o.from || e.at >= o.from) && (!o.to || e.at <= o.to)).sort((a, b) => a.at - b.at);
    const real = pts.filter((e) => !e.gap);
    const numeric = real.filter((e) => finite(e.pct)).length, lettered = real.filter((e) => e.l).length;
    const kind = !real.length ? 'empty' : numeric === real.length ? 'numeric' : numeric === 0 ? 'letter' : 'mixed';
    return { kind, points: pts.map((e) => ({ at: e.at, percent: e.pct, letter: e.l, gap: !!e.gap, src: e.src })), startedAt: pts.length ? pts[0].at : null, numeric, lettered };
  }

  /** Position of a letter on a GPA scale, best first, for drawing letter-only courses without inventing percentages. */
  function ordinal(letter, gpaScale) {
    const rows = [...(gpaScale || [])].sort((a, b) => b.points - a.points);
    const labels = []; for (const r of rows) if (!labels.includes(r.letter)) labels.push(r.letter);
    const i = labels.findIndex((l) => l.toLowerCase() === String(letter).toLowerCase());
    return { index: i, labels };
  }

  /** The official grade of a course as stored, including the older single-number form. */
  function officialOf(data, courseId) {
    const g = data.officialGrades && data.officialGrades[courseId];
    if (g) return g;
    const legacy = data.official && data.official[courseId];
    return finite(legacy) ? { letter: '', percent: legacy, period: '', at: 0, src: 'entered', legacy: true } : null;
  }

  /** Short text for a grade of any kind, or an honest unknown. */
  /** A minus sign set as one, for display only: "A-" reads "A−". Never used to compare or store. */
  const typeset = (letter) => String(letter || '').replace(/-$/, '\u2212');
  function describe(g) {
    if (!g || (!g.letter && !finite(g.percent))) return 'Not available';
    // A grade read from Schoology keeps the digits it was shown with.
    const n = g.percentShown || (finite(g.percent) ? `${Math.round(g.percent * 100) / 100}%` : '');
    return g.letter && n ? `${n} \u2013 ${typeset(g.letter)}` : g.letter ? typeset(g.letter) : n;
  }

  // ---------- how a grade is shown (never what is stored, and never what the GPA is computed from)
  // 'original' is the default and shows both together where it can; 'both' is the same, kept so earlier choices still work.
  const DISPLAYS = [['original', 'Percentage and letter'], ['percent', 'Percentage only'], ['letter', 'Letter only']];
  /** A scale may turn a percentage into a letter on screen only once you have entered it or said it matches your school. */
  const scaleIsYours = (cfg) => !!cfg && (cfg.gradingSource === 'custom' || cfg.scaleConfirmed === true);
  /** The percentages a letter covers on your scale, in words, or ''. */
  function rangeOf(letter, cfg) {
    if (!scaleIsYours(cfg)) return '';
    const rows = [...cfg.gradingScale].sort((a, b) => b.min - a.min);
    const i = rows.findIndex((r) => r.letter.toLowerCase() === String(letter).toLowerCase());
    if (i < 0) return '';
    return i === 0 ? `${rows[0].min}% and above` : rows[i].min > 0 ? `${rows[i].min}% to under ${rows[i - 1].min}%` : `under ${rows[i - 1].min}%`;
  }
  /**
   * One grade in the chosen form: { text, note }. A letter worked out from your scale sets `converted`. A letter is
   * never given a percentage; at most the range your scale gives it is mentioned.
   */
  function show(g, mode, cfg) {
    if (!g || (!g.letter && !finite(g.percent))) return { text: 'Not available', note: '' };
    if (!mode || mode === 'original' || mode === 'both') { const p = pair(g, 'original', cfg); return { text: p.text, note: p.assumed ? p.note : '', converted: p.derived }; }
    const number = g.percentShown || (finite(g.percent) ? `${Math.round(g.percent * 100) / 100}%` : '');
    const converted = !g.letter && number && scaleIsYours(cfg) ? letterFor(g.percent, cfg.gradingScale) : '';
    const letter = g.letter || converted || '';
    const range = !number && g.letter ? rangeOf(g.letter, cfg) : '';
    const note = range ? `Equivalent range on your scale: ${range}` : !letter && mode !== 'percent' ? 'Confirm your grading scale to see a letter.' : '';
    // `converted` says the letter shown is not Schoology's: screens mention it where the detail is, not beside every grade.
    const out = (text) => (converted && mode !== 'percent' ? { text, note, converted: true } : { text, note });
    if (mode === 'percent') return out(number || g.letter);
    if (mode === 'letter') return out(letter || number);
    return out([number, letter && typeset(letter)].filter(Boolean).join(' \u2013 '));
  }

  /**
   * The compact summary of one grade: "97% – A", "93.9%" or, for a letter-only grade, "B+". The percentage is only ever
   * Schoology's own; a letter is Schoology's when it reported one, otherwise worked out from your confirmed grading scale
   * (`derived`). A letter never produces a percentage. Honours an explicit "Percentage" or "Letter" choice of display.
   * Returns { text, percent, letter, derived, note }.
   */
  function pair(g, mode, cfg) {
    if (!g || (!g.letter && !finite(g.percent))) return { text: 'Not available', percent: '', letter: '', derived: false, note: '' };
    const percent = g.percentShown || (finite(g.percent) ? `${Math.round(g.percent * 100) / 100}%` : '');
    // A percentage always gets a letter. Your confirmed scale is used when there is one; until then the standard preset
    // the settings start from stands in (`assumed`), and the note says so and where to change it.
    const scale = cfg && Array.isArray(cfg.gradingScale) && cfg.gradingScale.length ? cfg.gradingScale : null;
    const derivedLetter = !g.letter && finite(g.percent) && scale ? letterFor(g.percent, scale) : '';
    const letter = g.letter || derivedLetter || '';
    const derived = !g.letter && !!derivedLetter;
    const assumed = derived && !scaleIsYours(cfg);
    const note = assumed ? 'Letter estimated from a standard grading scale; Schoology did not report one. Set your school\u2019s scale in Grades.' : derived ? 'Letter from your grading scale; Schoology did not report one.' : '';
    let parts = [percent, letter && typeset(letter)];
    if (mode === 'percent') parts = [percent || typeset(letter)]; else if (mode === 'letter') parts = [letter ? typeset(letter) : percent];
    return { text: parts.filter(Boolean).join(' \u2013 '), percent, letter, derived, assumed, note };
  }

  root.NexusGradebook = { DISPLAYS, show, pair, typeset, rangeOf, scaleIsYours, parseGradeText, GRADING_PRESETS, GPA_PRESETS, DEFAULT_LEVELS, validateGradingScale, validateGpaScale, cleanRows, letterFor, pointsFor, gpaConfig, scaleSource, gpa, observe, HISTORY_MAX, series, ordinal, officialOf, describe };
})(globalThis);
