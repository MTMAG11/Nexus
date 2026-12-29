// What Nexus Desk needs that only the dashboard can work out, because it depends on how the extension itself resolves things:
// the official grade shown for each course (Schoology's report first, then a grade you typed), the colour a
// course has when you have not chosen one, and the school's time zone. Pure reading of the loaded view; nothing is stored here.
(function (root) {
  'use strict';

  /** The grade shown for each course, exactly as the extension shows it. */
  function officials(ctx) {
    const out = {};
    for (const v of ctx.courseViews || []) {
      if (!/^\d{4,20}$/.test(String(v.id))) continue;
      let o = null; try { o = root.NexusModel.officialOf(ctx, v.id); } catch (_) { o = null; }
      if (o && (o.letter || typeof o.percent === 'number')) out[v.id] = { letter: String(o.letter || ''), percent: typeof o.percent === 'number' ? o.percent : null, period: String(o.period || ''), at: Number(o.at) || 0, src: o.src === 'schoology' ? 'schoology' : 'entered' };
    }
    return out;
  }

  /** Each course's own colour. What it wears without a picture of its own is its world's, which every product works out for itself (Contracts/worlds.json). */
  function defaults(ctx) {
    const out = {};
    for (const v of ctx.courseViews || []) {
      if (!/^\d{4,20}$/.test(String(v.id))) continue;
      out[v.id] = { color: /^#[0-9a-fA-F]{6}$/.test(v.color || '') ? v.color.toLowerCase() : '', art: '' };
    }
    return out;
  }

  /** The school's time zone as a name, when it is known: the one chosen, or this computer's when every exact deadline agrees with it. */
  function timeZone(ctx) {
    const chosen = ctx.settings.sync && ctx.settings.sync.timeZone;
    if (chosen) return chosen;
    const off = root.NexusAssignments.schoolOffset(ctx.items);
    const here = -new Date(ctx.now || Date.now()).getTimezoneOffset() * 60000;
    if (off === null || off !== here) return '';
    try { return Intl.DateTimeFormat().resolvedOptions().timeZone || ''; } catch (_) { return ''; }
  }

  root.NexusDeskFacts = { officials, defaults, timeZone };
})(globalThis);
