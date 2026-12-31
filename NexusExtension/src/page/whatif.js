// What-if on Schoology's own grade report (/grades/grades). Always on: every graded or ungraded row shows its score as an
// editable number over the fixed maximum, with an "exclude" box, and a panel beside the report shows each course's grade and
// what it would become. Hypothetical values live only in this page's memory:
// they are never sent to Schoology, never stored, and never become grade history. The arithmetic is the Nexus grade
// engine's (core/whatif.js); Schoology's own rounding, dropped-score and extra-credit rules are not known, so results are
// labelled as estimates.
(function (root) {
  'use strict';
  const W = () => root.NexusWhatIf, R = () => root.NexusReport, B = () => root.NexusGradebook, U = () => root.NexusUtil;
  const STYLE_ID = 'nexus-whatif-style';
  const CSS = `
html:not([data-nexus-mode]){--nx-text:#1f2937;--nx-accent:#2563eb;--nx-border:#c9d1dc;--nx-surface:#fff;--nx-surface2:#f3f5f8;--nx-text-muted:#475569}
.nx-wi-course h3 small{display:block;margin-top:2px;font-weight:400;font-size:11.5px;color:var(--nx-text-muted)}
.nx-wi-bar{display:none;align-items:center;gap:12px;margin:0 0 14px;color:var(--nx-text,#1f2937);font:13px/1.4 system-ui,sans-serif}
.nx-wi-btn:focus-visible,.nx-wi-edit button:focus-visible,.nx-wi-aside button:focus-visible,.nx-wi-aside summary:focus-visible{outline:2px solid var(--nx-accent,#2563eb);outline-offset:2px}
.nx-wi-ws{display:block}
.nx-wi-on .nx-wi-ws{display:grid!important;grid-template-columns:minmax(0,1fr) clamp(300px,27%,400px);column-gap:24px;align-items:start;width:auto!important;max-width:none!important;float:none!important}
.nx-wi-main{min-width:0}
.nx-wi-main>*{max-width:none!important;width:auto!important;margin-left:0!important;margin-right:0!important;float:none!important}
.nx-wi-wide{max-width:none!important;margin-left:0!important;margin-right:0!important;overflow:visible!important}
.nx-wi-wide-auto{width:auto!important}
.nx-wi-aside{display:block!important;visibility:visible!important;opacity:1!important;float:none!important;position:sticky;top:12px;align-self:start;max-height:calc(100vh - 24px);overflow:auto;box-sizing:border-box;padding:22px 22px 24px;border:1px solid var(--nx-border,#c9d1dc);border-radius:14px;background:var(--nx-surface,#fff);color:var(--nx-text,#1f2937);font:13px/1.4 system-ui,sans-serif;box-shadow:0 2px 10px rgba(0,0,0,.08)}
.nx-wi-aside h2{margin:0;font:700 15px/1.2 system-ui,sans-serif;color:inherit}
.nx-wi-ahead{display:flex;align-items:center;gap:10px;margin-bottom:16px}.nx-wi-ahead .nx-wi-count{color:var(--nx-text-muted,#475569);flex:1}
.nx-wi-empty{margin:0 0 12px;line-height:1.55;color:var(--nx-text-muted,#475569)}
.nx-wi-course{padding:20px 0 18px;border-top:1px solid var(--nx-border,#d5dce6)}
.nx-wi-course h3{display:flex;align-items:center;gap:12px;margin:0 0 14px;line-height:1.35;font:700 13px/1.3 system-ui,sans-serif;color:inherit}.nx-wi-course h3 span{flex:1;min-width:0}
.nx-wi-grades{display:grid;grid-template-columns:auto 1fr;gap:8px 12px;margin:0 0 14px}.nx-wi-grades dt{color:var(--nx-text-muted,#475569)}.nx-wi-grades dd{margin:0;text-align:right;font-variant-numeric:tabular-nums}
.nx-wi-proj{display:flex;align-items:center;justify-content:space-between;gap:10px;margin:14px 0 6px}.nx-wi-proj strong{font-size:24px;line-height:1.1;color:var(--nx-accent,#2563eb);font-variant-numeric:tabular-nums}
.nx-wi-sub{margin:22px 0 8px;font:700 11px/1.2 system-ui,sans-serif;letter-spacing:.05em;text-transform:uppercase;color:var(--nx-text-muted,#475569)}
.nx-wi-list{margin:0;padding:0;list-style:none}.nx-wi-list li{display:flex;flex-wrap:wrap;align-items:baseline;gap:4px 10px;padding:9px 0}.nx-wi-list li>span{flex:1 0 100%;min-width:0;line-height:1.4}.nx-wi-list li button{margin-left:auto}
.nx-wi-cats li{flex-wrap:nowrap;padding:7px 0}.nx-wi-cats li>span{flex:1 1 0}.nx-wi-list em{font-style:normal;color:var(--nx-text-muted,#475569)}
.nx-wi-list button{border:0;background:transparent;color:var(--nx-accent,#2563eb);font:600 12px/1 system-ui,sans-serif;cursor:pointer;padding:2px 4px}
.nx-wi-caution{margin:8px 0 0;padding:8px 10px;border-radius:8px;background:color-mix(in srgb,#b45309 12%,transparent);color:inherit;font-size:12px}
.nx-wi-caution summary{cursor:pointer;font-weight:600}.nx-wi-caution ul{margin:6px 0 0;padding-left:16px}
.nx-wi-tog2{display:none;border:0;background:transparent;color:inherit;font:600 12px/1 system-ui,sans-serif;cursor:pointer}
@media (max-width:1100px){.nx-wi-bar{display:flex}.nx-wi-on .nx-wi-ws{display:flex!important;flex-direction:column}.nx-wi-aside{order:-1;position:static!important;max-height:none;margin-bottom:14px;align-self:stretch}.nx-wi-tog2,.nx-wi-open{display:inline-block!important}.nx-wi-aside[data-collapsed=true] .nx-wi-body{display:none}}
.nx-wi-open{display:none}
.nx-wi-on .nx-wi-ws.nx-wi-fixed{display:block!important;padding-right:344px}.nx-wi-fixed>.nx-wi-aside{position:fixed!important;top:12px;right:12px;width:320px;z-index:2147483000;margin:0}
.nx-wi-btn{font:600 12px/1 system-ui,sans-serif;padding:6px 11px;border:1px solid var(--nx-border,#9aa7b8);border-radius:7px;background:var(--nx-surface2,#f3f5f8);color:inherit;cursor:pointer}
.nx-wi-btn:hover:not(:disabled){border-color:var(--nx-accent,#2563eb)}
.nx-wi-btn:disabled{opacity:.45;cursor:default}
.nx-wi-edit{display:inline-flex;flex-wrap:nowrap;align-items:center;gap:6px 8px;margin:0 10px 0 0;white-space:nowrap;vertical-align:middle;font:12px/1.2 system-ui,sans-serif;color:var(--nx-text-muted,#475569)}
.nx-wi-edit input[type=text]{box-sizing:border-box;width:64px;height:28px;padding:0 8px;border:1px solid var(--nx-border,#b6c0cd);border-radius:7px;background:var(--nx-surface2,#f3f5f8);color:var(--nx-text,#1f2937);font:600 13px/1 system-ui,sans-serif;text-align:right}
.nx-wi-edit input[type=text]::placeholder{color:var(--nx-text-muted,#64748b);font-weight:400}
.nx-wi-edit input[type=text]:focus{outline:2px solid var(--nx-accent,#2563eb);outline-offset:0;border-color:var(--nx-accent,#2563eb);background:var(--nx-surface,#fff)}
.nx-wi-edit input[aria-invalid=true]{border-color:#b91c1c;outline-color:#b91c1c}
.nx-wi-edit .nx-wi-max{width:60px}
.nx-wi-edit .nx-wi-skip{opacity:0;transition:opacity .12s}.nx-wi-edit:hover .nx-wi-skip,.nx-wi-edit:focus-within .nx-wi-skip,.nx-wi-edit .nx-wi-skip:has(input:checked),tr:hover>td>.nx-wi-edit .nx-wi-skip{opacity:1}
.nx-wi-edit .nx-wi-den{font:600 13px/1 system-ui,sans-serif;color:var(--nx-text-muted,#475569);font-variant-numeric:tabular-nums}
.nx-wi-edit input.nx-wi-mod{border-color:var(--nx-accent,#2563eb);background:color-mix(in srgb,var(--nx-accent,#2563eb) 10%,var(--nx-surface,#fff))}
.nx-wi-hide-score .rounded-grade,.nx-wi-hide-max .max-grade{display:none!important}
.nx-wi-idle{padding:14px 0}.nx-wi-idle h3{margin:0}.nx-wi-big{font:700 14px/1.2 system-ui,sans-serif;font-variant-numeric:tabular-nums}
@media (hover:none){.nx-wi-edit .nx-wi-skip{opacity:1}}
.nx-wi-edit .nx-wi-skip{display:inline-flex;gap:4px;align-items:center;cursor:pointer;user-select:none}
.nx-wi-edit .nx-wi-skip input{margin:0;accent-color:var(--nx-accent,#2563eb)}
.nx-wi-warn{color:#b45309;font-weight:600}
.nx-wi-delta{display:inline-block;padding:1px 7px;border-radius:999px;font:700 12px/1.5 system-ui,sans-serif;font-variant-numeric:tabular-nums;border:1px solid currentColor}
.nx-wi-delta[data-dir=up]{color:#15803d}.nx-wi-delta[data-dir=down]{color:#b91c1c}.nx-wi-delta[data-dir=flat]{color:var(--nx-text-muted,#475569)}
html[data-nexus-dark] .nx-wi-delta[data-dir=up]{color:#4ade80}html[data-nexus-dark] .nx-wi-delta[data-dir=down]{color:#f87171}
.nx-wi-changed>td{background-image:linear-gradient(90deg,color-mix(in srgb,var(--nx-accent,#2563eb) 9%,transparent),transparent 70%)}
.nx-wi-excluded .title,.nx-wi-excluded td.title-column{text-decoration:line-through;opacity:.55}
@media (max-width:640px){.nx-wi-edit{margin-top:6px;display:flex}.nx-wi-edit input[type=text]{width:74px}}
`;

  const num = (text) => { const t = String(text == null ? '' : text).trim().replace(',', '.'); if (t === '') return null; const n = Number(t); return Number.isFinite(n) ? n : NaN; };

  function mount(ctx, settings, doc) {
    const d = doc || root.document;
    let cur = { ctx, settings };
    const h = (tag, attrs, ...kids) => U().h(d, tag, attrs, ...kids);
    const style = d.createElement('style'); style.id = STYLE_ID; style.textContent = CSS;
    let on = true;
    let courses = [];                  // [{ el, report, periods: [{ id, name, weight, base }], entries: {} }]
    /** The name Home gives a course. Which course it is comes from the same matching the grades use (report.js), never from the name shown. */
    let named = new Map();
    function nameCourses() {
      const c = cur.ctx, views = new Map((c.courseViews || []).map((v) => [v.id, v])), at = new Map(); named = new Map();
      const how = R().match({ courses: courses.map((x) => x.report) }, { courses: c.courses, items: Object.values(c.items || {}), links: c.data && c.data.reportLinks }).how;
      for (const [id, m] of Object.entries(how)) if (views.has(id)) at.set(m.reportId, views.get(id));
      for (const x of courses) {
        const v = at.get(x.report.id), a = x.el.querySelector('.gradebook-course-title a') || x.el.querySelector('.gradebook-course-title'), t = a ? a.cloneNode(true) : null; if (t) for (const e of t.querySelectorAll('.visually-hidden')) e.remove();
        const said = ((t && t.textContent) || '').replace(/\s+/g, ' ').trim() || 'Course', cut = said.match(/^(.+?)\s*:\s*([^:]*\d[^:]*)$/);      // "Biology: BIO 101-2" when it is a course Nexus does not know
        named.set(x, v ? { name: v.name, part: v.section } : cut ? { name: cut[1], part: cut[2] } : { name: said, part: '' });
      }
      const all = [...named.values()]; for (const n of all) n.twin = all.filter((m) => m.name === n.name).length > 1;      // two of the same name: the section tells them apart
    }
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
      nameCourses();
      for (const c of courses) for (const p of c.periods) p.base = W().baseOf(p.period, { decimals: 2, missingPolicy: 'ignore', scale: scale() });
    }

    // ---- building and removing the fields
    function clean() {
      for (const n of [...d.querySelectorAll('.nx-wi-edit')]) n.remove();
      for (const n of d.querySelectorAll('.nx-wi-changed,.nx-wi-excluded')) n.classList.remove('nx-wi-changed', 'nx-wi-excluded');
      for (const n of d.querySelectorAll('.nx-wi-hide-score,.nx-wi-hide-max')) n.classList.remove('nx-wi-hide-score', 'nx-wi-hide-max');
      d.documentElement.classList.remove('nx-wi-on');
    }
    const blank = () => ({ score: null, max: null, exclude: false, raw: { score: '', max: '' }, maxOpen: false });
    const touched = (e) => !!e && (e.exclude || e.raw.score !== '' || e.raw.max !== '');
    function build() {
      clean();
      if (!on) return;
      d.documentElement.classList.add('nx-wi-on');
      for (const c of courses) {
        for (const p of c.periods) for (const i of [...p.base.assignments]) {
          const tr = row(c, i.rowId), td = cell(tr);
          if (!tr || !td) continue;
          const e = c.entries[i.id] = c.entries[i.id] || blank();
          const known = i.max !== null && i.max !== undefined;
          const rec = known && i.score !== null && i.score !== undefined ? String(i.score) : '';
          const score = h('input', { type: 'text', inputmode: 'decimal', value: e.raw.score !== '' ? e.raw.score : rec, placeholder: '–', 'aria-label': `Score for ${i.name}${rec ? `, now ${rec}` : ''}` });
          const slot = h('span', { class: 'nx-wi-maxslot' });
          const ex = h('input', { type: 'checkbox', 'aria-label': `Leave ${i.name} out of the what-if` });
          ex.checked = !!e.exclude;
          const warn = h('span', { class: 'nx-wi-warn', role: 'status' });
          let max = null;
          // The score is the number you can change; it starts as the posted one. Typing the posted number again, or nothing, is no change.
          const read = () => {
            const t = score.value.trim();
            const same = t === '' || t === rec || (rec !== '' && num(t) === Number(rec));
            const sv = same ? null : num(score.value), mv = max ? num(max.value) : null;
            score.setAttribute('aria-invalid', String(Number.isNaN(sv)));
            score.classList.toggle('nx-wi-mod', !same);
            if (max) max.setAttribute('aria-invalid', String(Number.isNaN(mv) || (mv !== null && mv <= 0)));
            e.raw = { score: same ? '' : score.value, max: max ? max.value : '' };
            e.score = Number.isNaN(sv) ? null : sv; e.max = mv === null || Number.isNaN(mv) || mv <= 0 ? null : mv; e.exclude = ex.checked;
            refresh();
          };
          score.classList.toggle('nx-wi-mod', e.raw.score !== '');
          // The maximum is fixed by the teacher: plain text. Only where Schoology gives none is it a field.
          if (known) U().setChildren(slot, h('span', { class: 'nx-wi-den' }, `/ ${i.max}`));
          else {
            max = h('input', { type: 'text', inputmode: 'decimal', class: 'nx-wi-max', value: e.raw.max, placeholder: 'Out of', 'aria-label': `Maximum points for ${i.name} (needed for a what-if score)` });
            max.addEventListener('input', read); U().setChildren(slot, '/ ', max);
          }
          score.addEventListener('input', read); ex.addEventListener('change', read);
          score.addEventListener('change', () => { if (score.value.trim() === '' && rec) score.value = rec; });
          e.nodes = { score, ex, warn, tr };
          td.classList.toggle('nx-wi-hide-score', rec !== ''); td.classList.toggle('nx-wi-hide-max', known);
          td.prepend(h('span', { class: 'nx-wi-edit', 'data-nx-wi': 'item' }, score, slot, h('label', { class: 'nx-wi-skip', title: 'Leave this out of the what-if' }, ex, 'Skip'), warn));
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
    // A course counts as open when its rows are on screen. Once any course is open the panel speaks only of the open ones.
    const isOpen = (c) => { const g = c.el.querySelector('.gradebook-course-grades'); return !!g && g.getClientRects().length > 0 && g.getBoundingClientRect().height > 0; };
    let watch = null, watchTimers = [];
    const recheck = () => { for (const t of watchTimers) root.clearTimeout(t); watchTimers = [60, 450].map((ms) => root.setTimeout(() => { if (!dead && on) refresh(); }, ms)); };
    function observe() {
      if (watch || !d.defaultView) return;
      d.addEventListener('click', recheck, true);
      if (d.defaultView.MutationObserver) {
        watch = new d.defaultView.MutationObserver(recheck);
        for (const c of courses) { const g = c.el.querySelector('.gradebook-course-grades'); if (g) watch.observe(g, { attributes: true, attributeFilter: ['class', 'style', 'hidden'] }); watch.observe(c.el, { attributes: true, attributeFilter: ['class'] }); }
      } else watch = { disconnect() {} };
    }
    function refresh() {
      if (!on) { updateBar([]); return; }
      const summary = []; let total = 0;
      for (const c of courses) {
        const ev = W().evaluate(c.periods.map((p) => ({ id: p.id, name: p.name, weight: p.weight, base: p.base })), c.entries);
        total += ev.applied;
        for (const p of c.periods) {
          for (const a of p.base.assignments) {
            const e = c.entries[a.id]; const tr = e && e.nodes && e.nodes.tr; if (!tr) continue;
            const needs = ev.needsMax.includes(a.id);
            tr.classList.toggle('nx-wi-changed', !!(e.exclude || (Number.isFinite(e.score) && !needs)));
            tr.classList.toggle('nx-wi-excluded', !!e.exclude);
            e.nodes.warn.textContent = needs ? 'Add the maximum' : '';
          }
        }
        const o = ev.overall;
        {
          const cats = [];
          for (const [pi, p] of c.periods.entries()) {
            const pr = ev.periods[pi]; const after = new Map(pr.result.categories.map((k) => [k.id, k]));
            for (const k of pr.baseline.categories) { const a = after.get(k.id); if (a && a.percent !== k.percent) cats.push({ name: k.name, before: k.percent, after: a.percent }); }
          }
          const items = [];
          for (const p of c.periods) for (const a of p.base.assignments) {
            const e = c.entries[a.id]; if (!e || ev.needsMax.includes(a.id)) continue;
            if (!(e.exclude || Number.isFinite(e.score))) continue;
            const was = a.score !== null && a.max !== null ? `${a.score}/${a.max}` : a.gradeText || 'no score';
            items.push({ id: a.id, name: a.name, from: was, to: e.exclude ? 'left out' : `${e.score}/${Number.isFinite(e.max) ? e.max : a.max}` });
          }
          const rec = c.report.grade;
          const diag = W().diagnose(c.periods.map((p) => ({ id: p.id, name: p.name, weight: p.weight, base: p.base })), rec);
          summary.push({ c, key: c.report.id, name: (named.get(c) || {}).name || 'Course', part: (named.get(c) || {}).twin ? named.get(c).part : '', recorded: R().hasGrade(rec) ? B().pair(rec, 'original', cfg()).text : '', recordedPct: rec && typeof rec.percent === 'number' ? rec.percent : null,
            baseline: o ? show(o.baseline) : '', projected: o ? show(o.result) : '', a: o ? o.result.percent : null, b: o ? o.baseline.percent : null, cats, items, diag, hasTotal: !!o, changed: ev.applied > 0, open: isOpen(c) });
        }
      }
      updateBar(summary, total); rolled();
    }

    // ---- the inspector: what changed, per course
    let aside = null, collapsed = null, ws = null, main = null, wideEls = [], held = null;
    const undoItem = (c, id) => { c.entries[id] = blank(); build(); refresh(); };
    const shown = new Map();
    /** The projected grade rolls when it changes. */
    function rolled() { for (const el of aside ? aside.querySelectorAll('[data-nx-wi-course] .nx-wi-num') : []) { const id = el.closest('[data-nx-wi-course]').getAttribute('data-nx-wi-course'), now = parseFloat(el.textContent), was = shown.get(id); if (was !== undefined && was !== now) root.NexusKit.roll(el, now > was); shown.set(id, now); } }
    function updateBar(summary, total) {
      if (!bar) return;
      if (!aside) return;
      aside.hidden = !on;
      const open = bar.querySelector('.nx-wi-open'); open.hidden = !on;
      if (!on) return;
      const win = d.defaultView; if (collapsed === null) collapsed = !!(win && win.matchMedia && win.matchMedia('(max-width:1100px)').matches);
      aside.setAttribute('data-collapsed', String(collapsed));
      const body = aside.querySelector('.nx-wi-body');
      aside.querySelector('.nx-wi-count').textContent = total ? `${total} change${total === 1 ? '' : 's'}` : '';
      const toggle2 = aside.querySelector('.nx-wi-tog2'); toggle2.textContent = collapsed ? 'Show' : 'Hide'; toggle2.setAttribute('aria-expanded', String(!collapsed)); open.setAttribute('aria-expanded', String(!collapsed)); open.textContent = collapsed ? 'Show results panel' : 'Hide results panel';
      const all = aside.querySelector('.nx-wi-resetall'); all.hidden = !total;
      const num2 = (v) => (v === null || v === undefined ? '' : `${r2(v)}%`);
      U().setChildren(body, !summary.length ? h('p', { class: 'nx-wi-empty' }, 'No courses found on this page.') : [total ? null : h('p', { class: 'nx-wi-empty' }, 'Change a score next to any assignment to see what happens to your grade.'), ...(summary.some((g) => g.open) ? summary.filter((g) => g.open) : summary).map((g) => {
        if (!g.changed) return h('section', { class: 'nx-wi-course nx-wi-idle', 'data-nx-wi-course': g.key }, h('h3', {}, h('span', {}, g.name, g.part ? h('small', {}, g.part) : null), h('strong', { class: 'nx-wi-big' }, g.recorded || g.baseline || '—')));
        const dv = g.a !== null && g.b !== null ? r2(g.a - g.b) : null;
        const gap = g.diag && Number.isFinite(g.diag.gap) ? g.diag.gap : null;
        const differs = g.recorded && gap !== null && Math.abs(gap) > 0.5;
        return h('section', { class: 'nx-wi-course', 'data-nx-wi-course': g.key },
          h('h3', {}, h('span', {}, g.name, g.part ? h('small', {}, g.part) : null), h('button', { type: 'button', class: 'nx-wi-btn', on: { click: () => { g.c.entries = {}; build(); refresh(); } }, 'aria-label': `Reset what-if for ${g.name}` }, 'Reset')),
          h('dl', { class: 'nx-wi-grades' },
            g.recorded ? [h('dt', {}, 'Recorded'), h('dd', {}, g.recorded)] : null,
            g.hasTotal && g.baseline && (differs || !g.recorded || g.recordedPct === null) ? [h('dt', {}, 'Calculated'), h('dd', {}, g.baseline || '—')] : null),
          g.hasTotal ? h('div', { class: 'nx-wi-proj' }, h('strong', { class: 'nx-wi-num' }, g.projected || '—'), delta(g.a, g.b)) : h('p', { class: 'nx-wi-empty' }, 'Several grading periods without weights: see each period in the report.'),
          g.cats.length ? [h('p', { class: 'nx-wi-sub' }, 'Categories'), h('ul', { class: 'nx-wi-list nx-wi-cats' }, g.cats.map((k) => h('li', {}, h('span', {}, k.name), h('em', {}, num2(k.before) || '—'), '→', h('b', {}, num2(k.after) || '—'))))] : null,
          g.items.length ? [h('p', { class: 'nx-wi-sub' }, 'Assignments'), h('ul', { class: 'nx-wi-list' }, g.items.map((x) => h('li', {}, h('span', {}, x.name), h('em', {}, x.from), '→', h('b', {}, x.to), h('button', { type: 'button', on: { click: () => undoItem(g.c, x.id) }, 'aria-label': `Undo what-if for ${x.name}` }, 'Undo'))))] : null);
      })]);
    }
    // The page keeps its own narrow, clipped column; with what-if on, that column is let go of so the report and the panel can use the width.
    function layout() {
      for (const e of wideEls) e.classList.remove('nx-wi-wide', 'nx-wi-wide-auto');
      wideEls = [];
      if (ws) { ws.classList.remove('nx-wi-fixed'); ws.removeAttribute('data-nx-wi-layout'); }
      if (ws && held && !on && ws.isConnected) { ws.before(held); ws.remove(); }
      if (!on || !ws || !held) return;
      if (!ws.isConnected) { held.before(ws); main.append(held); ws.append(main, aside); }
      const win = d.defaultView;
      for (let e = ws.parentElement; e && e !== d.body && e !== d.documentElement; e = e.parentElement) {
        e.classList.add('nx-wi-wide');
        if (win && win.getComputedStyle(e).float === 'none') e.classList.add('nx-wi-wide-auto');
        wideEls.push(e);
      }
      verify();
    }
    // Trust what is rendered, not what was asked for: if the panel is not displayed beside the report, pin it to the window.
    function verify() {
      if (!on || !ws || !aside) return;
      const win = d.defaultView; if (!win) return;
      ws.setAttribute('data-nx-wi-layout', 'grid');
      if (win.matchMedia && win.matchMedia('(max-width:1100px)').matches) { ws.setAttribute('data-nx-wi-layout', 'stacked'); return; }
      const a = aside.getBoundingClientRect(), m = main.getBoundingClientRect();
      const ok = a.width >= 240 && a.height > 0 && a.left >= m.right - 1 && a.right <= win.innerWidth + 1;
      if (!ok) { ws.classList.add('nx-wi-fixed'); ws.setAttribute('data-nx-wi-layout', 'fixed'); }
    }
    function init() {
      if (dead) return;
      scan();
      if (!courses.length) { if (tries++ < 6) timer = root.setTimeout(init, 1500); return; }
      if (!d.getElementById(STYLE_ID)) (d.head || d.documentElement).append(style);
      // The smallest element that holds every course (Schoology may wrap each course separately), and the branch of it where the first course starts.
      let holder = courses[0].el.parentElement;
      while (holder && !courses.every((c) => holder.contains(c.el))) holder = holder.parentElement;
      if (!holder || holder === d.documentElement) holder = courses[0].el.parentElement;
      if (holder === d.body) { let top = courses[0].el; while (top.parentElement && top.parentElement !== d.body) top = top.parentElement; holder = top; }
      let first = courses[0].el; while (first.parentElement && first.parentElement !== holder) first = first.parentElement;
      if (!bar) {
        bar = h('div', { class: 'nx-wi-bar', role: 'region', 'aria-label': 'What-if grades', 'data-nx-wi': 'bar' },
          h('button', { type: 'button', class: 'nx-wi-btn nx-wi-open', hidden: true, 'aria-expanded': 'false', on: { click: () => { collapsed = !collapsed; refresh(); if (!collapsed && aside) aside.scrollIntoView({ block: 'start' }); } } }, 'Results panel'));
        (first.parentElement === holder ? first : courses[0].el).before(bar);
        aside = h('div', { class: 'nx-wi-aside', role: 'complementary', 'aria-label': 'What-if results', 'data-nx-wi': 'inspector', hidden: true },
          h('div', { class: 'nx-wi-ahead' }, h('h2', {}, 'What-if'), h('span', { class: 'nx-wi-count', 'aria-live': 'polite' }),
            h('button', { type: 'button', class: 'nx-wi-btn nx-wi-resetall', hidden: true, on: { click: () => { for (const c of courses) c.entries = {}; build(); refresh(); } } }, 'Reset all'),
            h('button', { type: 'button', class: 'nx-wi-tog2', 'aria-expanded': 'true', on: { click: () => { collapsed = !collapsed; refresh(); } } }, 'Hide')),
          h('div', { class: 'nx-wi-body' }));
        // Our own two-column workspace around the report, so nothing depends on how Schoology nests its report.
        ws = h('div', { class: 'nx-wi-ws', 'data-nx-wi': 'workspace' });
        main = h('div', { class: 'nx-wi-main' });
        held = holder || courses[0].el;      // joined with the report only while what-if is on, so "off" leaves Schoology's page exactly as it was
      }
      build(); refresh(); layout(); observe();
      if (!resizer && d.defaultView) { resizer = () => { if (on) layout(); }; d.defaultView.addEventListener('resize', resizer); }
    }
    let resizer = null;
    init();

    return {
      update(c, s) { cur = { ctx: c, settings: s }; if (courses.length) { rebase(); if (on) refresh(); } },
      destroy() { dead = true; root.clearTimeout(timer); for (const t of watchTimers) root.clearTimeout(t); if (watch) watch.disconnect(); d.removeEventListener('click', recheck, true); clean(); on = false; layout(); if (resizer && d.defaultView) d.defaultView.removeEventListener('resize', resizer);  if (bar) bar.remove(); if (aside) aside.remove(); const st = d.getElementById(STYLE_ID); if (st) st.remove(); },
    };
  }

  root.NexusWhatIfPage = { mount, CSS };
})(globalThis);
