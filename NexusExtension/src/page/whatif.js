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
.nx-wi-bar{position:sticky;top:0;z-index:50;display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;margin:0 0 14px;padding:10px 14px;border:1px solid var(--nx-border,#c9d1dc);border-radius:10px;background:var(--nx-surface,#fff);color:var(--nx-text,#1f2937);font:13px/1.4 system-ui,sans-serif;box-shadow:0 2px 10px rgba(0,0,0,.08)}
.nx-wi-bar .nx-wi-tog{display:inline-flex;align-items:center;gap:8px;padding:5px 12px 5px 6px;border:1px solid var(--nx-border,#9aa7b8);border-radius:999px;background:var(--nx-surface2,#f3f5f8);color:inherit;font:600 13px/1 system-ui,sans-serif;cursor:pointer}
.nx-wi-bar .nx-wi-tog i{position:relative;width:30px;height:18px;border-radius:999px;background:var(--nx-border,#9aa7b8);transition:background .15s}
.nx-wi-bar .nx-wi-tog i::after{content:"";position:absolute;top:2px;left:2px;width:14px;height:14px;border-radius:50%;background:#fff;transition:transform .15s}
.nx-wi-bar .nx-wi-tog[aria-pressed=true]{border-color:var(--nx-accent,#2563eb)}
.nx-wi-bar .nx-wi-tog[aria-pressed=true] i{background:var(--nx-accent,#2563eb)}
.nx-wi-bar .nx-wi-tog[aria-pressed=true] i::after{transform:translateX(12px)}
.nx-wi-bar .nx-wi-tog:focus-visible,.nx-wi-btn:focus-visible,.nx-wi-edit button:focus-visible{outline:2px solid var(--nx-accent,#2563eb);outline-offset:2px}
.nx-wi-hint{margin:0;font-size:12px;color:var(--nx-text-muted,#475569)}
.nx-wi-sum{display:flex;flex-wrap:wrap;gap:6px 16px;flex:1 1 100%;margin:0;padding:0;list-style:none}
.nx-wi-sum li{display:flex;align-items:baseline;gap:6px;font-size:13px}
.nx-wi-sum b{font-weight:600}
.nx-wi-spacer{flex:1 1 auto}
.nx-wi-btn{font:600 12px/1 system-ui,sans-serif;padding:6px 11px;border:1px solid var(--nx-border,#9aa7b8);border-radius:7px;background:var(--nx-surface2,#f3f5f8);color:inherit;cursor:pointer}
.nx-wi-btn:hover:not(:disabled){border-color:var(--nx-accent,#2563eb)}
.nx-wi-btn:disabled{opacity:.45;cursor:default}
.nx-wi-edit{display:inline-flex;flex-wrap:wrap;align-items:center;gap:6px 8px;margin-left:12px;vertical-align:middle;font:12px/1.2 system-ui,sans-serif;color:var(--nx-text-muted,#475569)}
.nx-wi-edit input[type=text]{box-sizing:border-box;width:68px;height:28px;padding:0 8px;border:1px solid var(--nx-border,#b6c0cd);border-radius:7px;background:var(--nx-surface2,#f3f5f8);color:var(--nx-text,#1f2937);font:600 13px/1 system-ui,sans-serif;text-align:right}
.nx-wi-edit input[type=text]::placeholder{color:var(--nx-text-muted,#64748b);font-weight:400}
.nx-wi-edit input[type=text]:focus{outline:2px solid var(--nx-accent,#2563eb);outline-offset:0;border-color:var(--nx-accent,#2563eb);background:var(--nx-surface,#fff)}
.nx-wi-edit input[aria-invalid=true]{border-color:#b91c1c;outline-color:#b91c1c}
.nx-wi-edit .nx-wi-max{width:54px}
.nx-wi-edit .nx-wi-maxbtn,.nx-wi-edit .nx-wi-undo{padding:2px 4px;border:0;border-radius:5px;background:transparent;color:inherit;font:inherit;cursor:pointer;text-decoration:underline dotted;text-underline-offset:3px}
.nx-wi-edit .nx-wi-maxbtn:hover,.nx-wi-edit .nx-wi-undo:hover{color:var(--nx-accent,#2563eb)}
.nx-wi-edit .nx-wi-undo{text-decoration:none;font-weight:600;color:var(--nx-accent,#2563eb)}
.nx-wi-edit .nx-wi-skip{display:inline-flex;gap:4px;align-items:center;cursor:pointer;user-select:none}
.nx-wi-edit .nx-wi-skip input{margin:0;accent-color:var(--nx-accent,#2563eb)}
.nx-wi-warn{color:#b45309;font-weight:600}
.nx-wi-out{display:flex;flex-wrap:wrap;align-items:baseline;gap:2px 8px;margin-top:3px;font:12px/1.35 system-ui,sans-serif;color:var(--nx-text-muted,#475569)}
.nx-wi-out strong{font-size:14px;color:var(--nx-accent,#2563eb);font-weight:700}
.nx-wi-out.nx-wi-big strong{font-size:18px}
.nx-wi-tag{display:inline-block;padding:1px 6px;border-radius:4px;background:var(--nx-accent,#2563eb);color:var(--nx-on-accent,#fff);font:700 10px/1.4 system-ui,sans-serif;letter-spacing:.05em;text-transform:uppercase}
.nx-wi-delta{display:inline-block;padding:1px 7px;border-radius:999px;font:700 12px/1.5 system-ui,sans-serif;font-variant-numeric:tabular-nums;border:1px solid currentColor}
.nx-wi-delta[data-dir=up]{color:#15803d}.nx-wi-delta[data-dir=down]{color:#b91c1c}.nx-wi-delta[data-dir=flat]{color:var(--nx-text-muted,#475569)}
html[data-nexus-dark] .nx-wi-delta[data-dir=up]{color:#4ade80}html[data-nexus-dark] .nx-wi-delta[data-dir=down]{color:#f87171}
.nx-wi-changed>td{background-image:linear-gradient(90deg,color-mix(in srgb,var(--nx-accent,#2563eb) 9%,transparent),transparent 70%)}
.nx-wi-excluded .title,.nx-wi-excluded td.title-column{text-decoration:line-through;opacity:.55}
.nx-wi-on tr.report-row.item-row.hidden{display:table-row!important}
.nx-wi-course-note{margin:4px 0 8px;font-size:12px;color:var(--nx-text-muted,#475569)}
.nx-wi-course-reset{margin-left:10px;vertical-align:middle}
@media (max-width:640px){.nx-wi-edit{margin-left:0;margin-top:6px;display:flex}.nx-wi-edit input[type=text]{width:74px}}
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
    const blank = () => ({ score: null, max: null, exclude: false, raw: { score: '', max: '' }, maxOpen: false });
    const touched = (e) => !!e && (e.exclude || e.raw.score !== '' || e.raw.max !== '');
    function build() {
      clean();
      if (!on) return;
      d.documentElement.classList.add('nx-wi-on');
      for (const c of courses) {
        const title = c.el.querySelector('.gradebook-course-title');
        if (title) {
          const rb = h('button', { type: 'button', class: 'nx-wi-btn', hidden: true, on: { click: () => { c.entries = {}; build(); refresh(); } }, 'aria-label': 'Reset what-if scores for this course' }, 'Reset course');
          c.resetBtn = rb;
          title.append(h('span', { class: 'nx-wi-course-reset' }, rb));
          title.after(h('p', { class: 'nx-wi-course-note', 'data-nx-wi-note': '1', hidden: true }));
        }
        for (const p of c.periods) for (const i of [...p.base.assignments]) {
          const tr = row(c, i.rowId), td = cell(tr);
          if (!tr || !td) continue;
          const e = c.entries[i.id] = c.entries[i.id] || blank();
          const known = i.max !== null && i.max !== undefined;
          const score = h('input', { type: 'text', inputmode: 'decimal', value: e.raw.score, placeholder: 'What-if', 'aria-label': `What-if score for ${i.name}` });
          const slot = h('span', { class: 'nx-wi-maxslot' });
          const ex = h('input', { type: 'checkbox', 'aria-label': `Leave ${i.name} out of the what-if` });
          ex.checked = !!e.exclude;
          const warn = h('span', { class: 'nx-wi-warn', role: 'status' });
          const undo = h('button', { type: 'button', class: 'nx-wi-undo', hidden: !touched(e), 'aria-label': `Reset what-if for ${i.name}`, on: { click: () => { c.entries[i.id] = blank(); build(); refresh(); } } }, 'Reset');
          let max = null;
          const read = () => {
            const sv = num(score.value), mv = max ? num(max.value) : null;
            score.setAttribute('aria-invalid', String(Number.isNaN(sv)));
            if (max) max.setAttribute('aria-invalid', String(Number.isNaN(mv) || (mv !== null && mv <= 0)));
            e.raw = { score: score.value, max: max ? max.value : '' };
            e.score = Number.isNaN(sv) ? null : sv; e.max = mv === null || Number.isNaN(mv) || mv <= 0 ? null : mv; e.exclude = ex.checked;
            undo.hidden = !touched(e);
            refresh();
          };
          // The maximum is only an input where Schoology gives none, or when you ask to change the one it gives.
          const showMax = () => {
            max = h('input', { type: 'text', inputmode: 'decimal', class: 'nx-wi-max', value: e.raw.max, placeholder: known ? String(i.max) : 'Out of', 'aria-label': `Maximum points for ${i.name}${known ? '' : ' (needed for a what-if score)'}` });
            max.addEventListener('input', read); U().setChildren(slot, '/ ', max);
            return max;
          };
          if (!known || e.raw.max !== '') showMax();
          else U().setChildren(slot, h('button', { type: 'button', class: 'nx-wi-maxbtn', title: 'Change the maximum for this what-if', 'aria-label': `Change the maximum points for ${i.name}, now ${i.max}`, on: { click: () => { showMax().focus(); } } }, `/ ${i.max}`));
          score.addEventListener('input', read); ex.addEventListener('change', read);
          e.nodes = { score, ex, warn, tr, undo };
          td.append(h('span', { class: 'nx-wi-edit', 'data-nx-wi': 'item' }, score, slot, h('label', { class: 'nx-wi-skip', title: 'Leave this out of the what-if' }, ex, 'Skip'), undo, warn));
        }
      }
    }

    // ---- the numbers
    const r2 = (n) => Math.round(n * 100) / 100;
    const pct = (r) => (r && r.percent !== null ? `${r2(r.percent)}%` : '—');
    const show = (r) => {
      if (!r || r.percent === null) return '';
      return B().pair({ percent: r.rounded, percentShown: `${r.rounded}%` }, 'original', cfg()).text;
    };
    const delta = (after, before) => {
      if (after === null || before === null) return null;
      const dv = r2(after - before), dir = dv > 0 ? 'up' : dv < 0 ? 'down' : 'flat';
      return h('span', { class: 'nx-wi-delta', 'data-dir': dir, 'aria-label': `${dir === 'flat' ? 'no change' : (dir === 'up' ? 'up ' : 'down ') + Math.abs(dv) + ' percentage points'}` }, dir === 'flat' ? '0 pts' : `${dv > 0 ? '+' : '−'}${Math.abs(dv)} pts`);
    };
    // One result under a real grade: "WHAT-IF  93.92%  (was 95.38%)  −1.46 pts"
    const putOut = (tr, afterText, beforeText, a, b, big) => {
      const td = cell(tr); if (!td) return;
      let out = td.querySelector(':scope > .nx-wi-out');
      if (!afterText) { if (out) out.remove(); return; }
      if (!out) { out = h('div', { class: 'nx-wi-out' }); td.append(out); }
      out.classList.toggle('nx-wi-big', !!big);
      U().setChildren(out, h('span', { class: 'nx-wi-tag' }, 'What-if'), h('strong', {}, afterText), beforeText ? h('span', {}, `was ${beforeText}`) : null, delta(a, b));
    };
    function refresh() {
      if (!on) { updateBar([]); return; }
      const summary = []; let total = 0;
      for (const c of courses) {
        const ev = W().evaluate(c.periods.map((p) => ({ id: p.id, name: p.name, weight: p.weight, base: p.base })), c.entries);
        total += ev.applied;
        if (c.resetBtn) c.resetBtn.hidden = !ev.applied;
        for (const [pi, p] of c.periods.entries()) {
          const pr = ev.periods[pi];
          for (const a of p.base.assignments) {
            const e = c.entries[a.id]; const tr = e && e.nodes && e.nodes.tr; if (!tr) continue;
            const needs = ev.needsMax.includes(a.id);
            tr.classList.toggle('nx-wi-changed', !!(e.exclude || (Number.isFinite(e.score) && !needs)));
            tr.classList.toggle('nx-wi-excluded', !!e.exclude);
            e.nodes.warn.textContent = needs ? 'Add the maximum' : '';
          }
          const catRows = new Map(pr.result.categories.map((k) => [k.id, k]));
          for (const k of pr.baseline.categories) {
            const after = catRows.get(k.id), changed = after && after.percent !== k.percent;
            putOut(row(c, k.id), changed ? (after.percent === null ? '—' : r2(after.percent) + '%') : '', changed && k.percent !== null ? r2(k.percent) + '%' : '', changed ? after.percent : null, k.percent);
          }
          const ch = pr.applied && pr.result.percent !== pr.baseline.percent;
          putOut(row(c, p.id), ch ? show(pr.result) : '', ch && pr.baseline.percent !== null ? show(pr.baseline) : '', ch ? pr.result.percent : null, pr.baseline.percent);
        }
        const o = ev.overall, ch = !!(o && ev.applied && o.result.percent !== o.baseline.percent);
        putOut(row(c, c.report.id), ch ? show(o.result) : '', ch && o.baseline.percent !== null ? show(o.baseline) : '', ch ? o.result.percent : null, o && o.baseline.percent, true);
        if (ch) summary.push({ name: (c.el.querySelector('.gradebook-course-title') || {}).firstChild ? (c.el.querySelector('.gradebook-course-title a') || c.el.querySelector('.gradebook-course-title')).textContent.trim() : 'Course', before: show(o.baseline), after: show(o.result), a: o.result.percent, b: o.baseline.percent });
        // Only said when there is something to be careful about.
        const note = c.el.querySelector('[data-nx-wi-note]');
        if (note) {
          const t = o ? W().trust(o.baseline.percent, c.report.grade && c.report.grade.percent) : 'unknown';
          const msg = !o ? 'Several grading periods without weights: each period is estimated, the course total is not.'
            : t === 'differs' ? `Estimate: Nexus gets ${show(o.baseline) || 'no grade'} from these rows; Schoology shows ${c.report.grade && c.report.grade.percentShown ? c.report.grade.percentShown : 'another grade'}.`
            : c.report.grade && typeof c.report.grade.percent !== 'number' ? 'Letter-only course: estimates here use the scores on this page.' : '';
          note.textContent = msg; note.hidden = !msg;
        }
      }
      updateBar(summary, total);
    }

    // ---- the toolbar
    function updateBar(summary, total) {
      if (!bar) return;
      const toggle = bar.querySelector('.nx-wi-tog'), reset = bar.querySelector('.nx-wi-resetall'), hint = bar.querySelector('.nx-wi-hint'), count = bar.querySelector('.nx-wi-count'), sum = bar.querySelector('.nx-wi-sum');
      toggle.setAttribute('aria-pressed', String(on));
      reset.hidden = !on; hint.hidden = !on; count.hidden = !on; sum.hidden = !on || !summary.length;
      reset.disabled = !total;
      count.textContent = total ? `${total} change${total === 1 ? '' : 's'}` : on ? 'No changes yet' : '';
      U().setChildren(sum, summary.map((x) => h('li', {}, h('b', {}, x.name), h('span', {}, x.before + ' → '), h('strong', {}, x.after), delta(x.a, x.b))));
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
          h('button', { type: 'button', class: 'nx-wi-tog', 'aria-pressed': 'false', on: { click: () => setOn(!on) } }, h('i', { 'aria-hidden': 'true' }), 'What-if mode'),
          h('span', { class: 'nx-wi-count', 'aria-live': 'polite' }),
          h('span', { class: 'nx-wi-spacer' }),
          h('p', { class: 'nx-wi-hint' }, 'Hypothetical: stays in this tab, never sent to Schoology. Totals are estimates.'),
          h('button', { type: 'button', class: 'nx-wi-btn nx-wi-resetall', on: { click: () => { for (const c of courses) c.entries = {}; build(); refresh(); } } }, 'Reset all'),
          h('ul', { class: 'nx-wi-sum', 'aria-label': 'Projected course grades' }));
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
