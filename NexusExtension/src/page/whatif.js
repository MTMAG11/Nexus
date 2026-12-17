// What-if mode on Schoology's own grade report (/grades/grades). Off, the page carries one small toggle and nothing else.
// On, every graded or ungraded row gets fields for a hypothetical score and maximum and an "exclude" box, and categories,
// grading periods and the course show what the grade would become. Hypothetical values live only in this page's memory:
// they are never sent to Schoology, never stored, and never become grade history. The arithmetic is the Nexus grade
// engine's (core/whatif.js); Schoology's own rounding, dropped-score and extra-credit rules are not known, so results are
// labelled as estimates.
(function (root) {
  'use strict';
  const W = () => root.NexusWhatIf, R = () => root.NexusReport, B = () => root.NexusGradebook, U = () => root.NexusUtil;
  const FLAG = 'nexus-whatif-on';
  const STYLE_ID = 'nexus-whatif-style';
  const CSS = `
.nx-wi-bar{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;margin:0 0 14px;padding:8px 12px;border:1px solid var(--nx-border,#c9d1dc);border-radius:8px;background:var(--nx-surface,#fff);color:var(--nx-text,#1f2937);font:13px/1.4 system-ui,sans-serif}
.nx-wi-bar button,.nx-wi-btn{font:inherit;padding:4px 10px;border:1px solid var(--nx-border,#9aa7b8);border-radius:6px;background:var(--nx-surface,#fff);color:inherit;cursor:pointer}
.nx-wi-bar button[aria-pressed=true]{background:var(--nx-accent,#2563eb);border-color:var(--nx-accent,#2563eb);color:var(--nx-on-accent,#fff);font-weight:600}
.nx-wi-note{flex:1 1 100%;margin:0;font-size:12px;color:var(--nx-text-muted,#475569)}
.nx-wi-edit{display:flex;flex-wrap:wrap;align-items:center;gap:4px 6px;margin-top:4px;font-size:12px}
.nx-wi-edit input[type=text]{width:64px;padding:2px 5px;border:1px dashed var(--nx-accent,#2563eb);border-radius:4px;background:var(--nx-surface,#fff);color:inherit;font:inherit}
.nx-wi-edit input[aria-invalid=true]{border-color:#b91c1c}
.nx-wi-edit label{display:inline-flex;gap:3px;align-items:center;cursor:pointer}
.nx-wi-edit button{font:inherit;font-size:12px;padding:1px 6px;border:1px solid var(--nx-border,#9aa7b8);border-radius:4px;background:transparent;color:inherit;cursor:pointer}
.nx-wi-warn{color:#b45309;font-size:12px}
.nx-wi-out{display:block;margin-top:3px;font-size:12px;font-weight:600;color:var(--nx-accent,#2563eb);font-style:italic}
.nx-wi-out small{font-weight:400;color:var(--nx-text-muted,#475569);font-style:normal}
.nx-wi-tag{display:inline-block;margin-right:4px;padding:0 5px;border:1px dashed var(--nx-accent,#2563eb);border-radius:3px;font-size:10px;font-style:normal;text-transform:uppercase;letter-spacing:.04em}
.nx-wi-changed>td{background-image:linear-gradient(90deg,color-mix(in srgb,var(--nx-accent,#2563eb) 10%,transparent),transparent)}
.nx-wi-excluded .title,.nx-wi-excluded td.title-column{text-decoration:line-through;opacity:.6}
.nx-wi-on tr.report-row.item-row.hidden{display:table-row!important}
.nx-wi-course-note{margin:4px 0 8px;font-size:12px;color:var(--nx-text-muted,#475569)}
@media (max-width:640px){.nx-wi-edit input[type=text]{width:54px}}
`;

  const num = (text) => { const t = String(text == null ? '' : text).trim().replace(',', '.'); if (t === '') return null; const n = Number(t); return Number.isFinite(n) ? n : NaN; };

  function mount(ctx, settings, doc) {
    const d = doc || root.document;
    let cur = { ctx, settings };
    const h = (tag, attrs, ...kids) => U().h(d, tag, attrs, ...kids);
    const style = d.createElement('style'); style.id = STYLE_ID; style.textContent = CSS;
    let on = false; try { on = root.sessionStorage.getItem(FLAG) === '1'; } catch (_) { /* private mode */ }
    let courses = [];                  // [{ el, report, periods: [{ id, name, weight, base }], entries: {} }]
    let bar = null, tries = 0, timer = 0, dead = false;

    const cfg = () => B().gpaConfig(cur.ctx.data && cur.ctx.data.gpaConfig, cur.ctx.data && cur.ctx.data.gpaCourses, cur.ctx.settings && cur.ctx.settings.gpa && cur.ctx.settings.gpa.levels);
    const scale = () => { const c = cfg(); return B().scaleIsYours(c) ? c.gradingScale : null; };
    const row = (course, id) => course.el.querySelector(`tr.report-row[data-id="${root.CSS && root.CSS.escape ? root.CSS.escape(id) : id}"]`);
    const cell = (tr) => tr && tr.querySelector('td.grade-column');

    function scan() {
      const els = [...d.querySelectorAll('.gradebook-course')];
      courses = [];
      for (const el of els) {
        const parsed = R().parse(el);
        if (!parsed.ok || !parsed.courses.length) continue;
        const report = parsed.courses[0];
        const periods = report.periods.filter((p) => p.items.length || p.categories.some((c) => c.items.length)).map((p) => ({ id: p.id, name: p.name, weight: typeof p.weight === 'number' ? p.weight : null, period: p }));
        if (periods.length) courses.push({ el, report, periods, entries: {} });
      }
      rebase();
    }
    function rebase() {
      for (const c of courses) for (const p of c.periods) p.base = W().baseOf(p.period, { decimals: 2, missingPolicy: 'ignore', scale: scale() });
    }

    // ---- building and removing the fields
    function clean() {
      for (const n of [...d.querySelectorAll('.nx-wi-edit,.nx-wi-out,.nx-wi-course-note,.nx-wi-course-reset')]) n.remove();
      for (const n of d.querySelectorAll('.nx-wi-changed,.nx-wi-excluded')) n.classList.remove('nx-wi-changed', 'nx-wi-excluded');
      d.documentElement.classList.remove('nx-wi-on');
    }
    function build() {
      clean();
      if (!on) return;
      d.documentElement.classList.add('nx-wi-on');
      for (const c of courses) {
        const title = c.el.querySelector('.gradebook-course-title');
        if (title) {
          title.append(h('span', { class: 'nx-wi-course-reset' }, ' ', h('button', { type: 'button', class: 'nx-wi-btn', on: { click: () => { c.entries = {}; build(); refresh(); } }, 'aria-label': 'Reset what-if scores for this course' }, 'Reset this course')));
          title.after(h('p', { class: 'nx-wi-course-note', 'data-nx-wi-note': '1' }));
        }
        for (const p of c.periods) for (const i of [...p.base.assignments]) {
          const tr = row(c, i.rowId), td = cell(tr);
          if (!tr || !td) continue;
          const e = c.entries[i.id] = c.entries[i.id] || { score: null, max: null, exclude: false, raw: { score: '', max: '' } };
          const score = h('input', { type: 'text', inputmode: 'decimal', value: e.raw.score, placeholder: 'what-if', 'aria-label': `What-if score for ${i.name}` });
          const max = h('input', { type: 'text', inputmode: 'decimal', value: e.raw.max, placeholder: i.max !== null && i.max !== undefined ? String(i.max) : 'max', 'aria-label': `Maximum points for ${i.name}${i.max == null ? ' (needed for a what-if score)' : ''}` });
          const ex = h('input', { type: 'checkbox', 'aria-label': `Leave ${i.name} out of the what-if` });
          ex.checked = !!e.exclude;
          const warn = h('span', { class: 'nx-wi-warn', role: 'status' });
          const read = () => {
            const s = num(score.value), m = num(max.value);
            score.setAttribute('aria-invalid', String(Number.isNaN(s))); max.setAttribute('aria-invalid', String(Number.isNaN(m) || (m !== null && m <= 0)));
            e.raw = { score: score.value, max: max.value };
            e.score = Number.isNaN(s) ? null : s; e.max = Number.isNaN(m) || (m !== null && m <= 0) ? null : m; e.exclude = ex.checked;
            refresh();
          };
          score.addEventListener('input', read); max.addEventListener('input', read); ex.addEventListener('change', read);
          const reset = h('button', { type: 'button', 'aria-label': `Reset what-if for ${i.name}`, on: { click: () => { c.entries[i.id] = { score: null, max: null, exclude: false, raw: { score: '', max: '' } }; build(); refresh(); } } }, 'Reset');
          e.nodes = { score, max, ex, warn, tr };
          td.append(h('div', { class: 'nx-wi-edit', 'data-nx-wi': 'item' }, score, ' / ', max, h('label', {}, ex, ' Exclude'), reset, warn));
        }
      }
    }

    // ---- the numbers
    const show = (r) => {
      if (!r || r.percent === null) return '';
      const g = { percent: r.rounded, percentShown: `${r.rounded}%` };
      return B().pair(g, 'original', cfg()).text;
    };
    const putOut = (tr, nodeText, was) => {
      const td = cell(tr); if (!td) return;
      let out = td.querySelector(':scope > .nx-wi-out');
      if (!nodeText) { if (out) out.remove(); return; }
      if (!out) { out = h('span', { class: 'nx-wi-out' }); td.append(out); }
      U().setChildren(out, h('span', { class: 'nx-wi-tag' }, 'What-if'), nodeText, was ? h('small', {}, ` (now ${was})`) : null);
    };
    function refresh() {
      if (!on) { updateBar(); return; }
      let total = 0;
      for (const c of courses) {
        const ev = W().evaluate(c.periods.map((p) => ({ id: p.id, name: p.name, weight: p.weight, base: p.base })), c.entries);
        total += ev.applied;
        for (const [pi, p] of c.periods.entries()) {
          const pr = ev.periods[pi];
          for (const a of p.base.assignments) {
            const e = c.entries[a.id]; const tr = e && e.nodes && e.nodes.tr; if (!tr) continue;
            const needs = ev.needsMax.includes(a.id);
            tr.classList.toggle('nx-wi-changed', !!(e.exclude || (Number.isFinite(e.score) && !needs)));
            tr.classList.toggle('nx-wi-excluded', !!e.exclude);
            e.nodes.warn.textContent = needs ? 'Enter the maximum points' : '';
          }
          // categories
          const catRows = new Map(pr.result.categories.map((k) => [k.id, k]));
          for (const k of pr.baseline.categories) {
            const tr = row(c, k.id), after = catRows.get(k.id);
            const changed = after && (after.percent !== k.percent);
            putOut(tr, changed ? `${after.percent === null ? '—' : Math.round(after.percent * 100) / 100 + '%'}` : '', changed && k.percent !== null ? Math.round(k.percent * 100) / 100 + '%' : '');
          }
          const trP = row(c, p.id);
          putOut(trP, pr.applied && pr.result.percent !== pr.baseline.percent ? show(pr.result) : '', pr.applied && pr.baseline.percent !== null ? show(pr.baseline) : '');
        }
        const trC = row(c, c.report.id);
        const o = ev.overall;
        putOut(trC, o && ev.applied && o.result.percent !== o.baseline.percent ? show(o.result) : '', o && o.baseline.percent !== null ? show(o.baseline) : '');
        // how far to trust it
        const note = c.el.querySelector('[data-nx-wi-note]');
        if (note) {
          const t = o ? W().trust(o.baseline.percent, c.report.grade && c.report.grade.percent) : 'unknown';
          note.textContent = !o ? 'Several grading periods with no weights: a course total is not calculated, only each period.'
            : t === 'matches' ? 'Estimate. This matches the grade Schoology shows now, but Schoology’s rules for rounding, dropped scores and extra credit are not known.'
            : t === 'differs' ? `Estimate. Nexus works out ${show(o.baseline) || 'no grade'} from these rows and Schoology shows ${c.report.grade && c.report.grade.percentShown ? c.report.grade.percentShown : 'another grade'}, so results here are approximate.`
            : 'Estimate. Schoology’s rules for rounding, dropped scores and extra credit are not known.';
        }
      }
      updateBar(total);
    }

    // ---- the toolbar
    function updateBar(total) {
      if (!bar) return;
      const toggle = bar.querySelector('.nx-wi-toggle'), count = bar.querySelector('.nx-wi-count'), all = bar.querySelector('.nx-wi-resetall'), note = bar.querySelector('.nx-wi-note');
      toggle.setAttribute('aria-pressed', String(on)); toggle.textContent = on ? 'What-if mode: on' : 'What-if mode';
      all.hidden = !on; count.hidden = !on; note.hidden = !on;
      count.textContent = total ? `${total} hypothetical change${total === 1 ? '' : 's'}` : on ? 'No changes yet' : '';
    }
    function setOn(v) {
      on = v; try { if (v) root.sessionStorage.setItem(FLAG, '1'); else root.sessionStorage.removeItem(FLAG); } catch (_) { /* private mode */ }
      build(); refresh();
    }
    function init() {
      if (dead) return;
      scan();
      if (!courses.length) { if (tries++ < 6) timer = root.setTimeout(init, 1500); return; }
      if (!d.getElementById(STYLE_ID)) (d.head || d.documentElement).append(style);
      if (!bar) {
        bar = h('div', { class: 'nx-wi-bar', role: 'region', 'aria-label': 'What-if grades', 'data-nx-wi': 'bar' },
          h('button', { type: 'button', class: 'nx-wi-toggle', 'aria-pressed': 'false', on: { click: () => setOn(!on) } }, 'What-if mode'),
          h('span', { class: 'nx-wi-count', 'aria-live': 'polite' }),
          h('button', { type: 'button', class: 'nx-wi-resetall', on: { click: () => { for (const c of courses) c.entries = {}; build(); refresh(); } } }, 'Reset all'),
          h('p', { class: 'nx-wi-note' }, 'Scores you type here are hypothetical. They stay in this tab, are never sent to Schoology and are not part of your grade history. Totals are estimates.'));
        courses[0].el.before(bar);
      }
      build(); refresh();
    }
    init();

    return {
      update(c, s) { cur = { ctx: c, settings: s }; if (courses.length) { rebase(); if (on) refresh(); } },
      destroy() { dead = true; root.clearTimeout(timer); clean(); if (bar) bar.remove(); const st = d.getElementById(STYLE_ID); if (st) st.remove(); },
    };
  }

  root.NexusWhatIfPage = { mount, CSS };
})(globalThis);
