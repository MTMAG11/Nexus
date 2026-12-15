// Small building blocks. Everything is built with createElement and text nodes, never markup strings.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const A = () => root.NexusAssignments;

  const make = (doc) => {
    const h = (tag, attrs, ...kids) => U.h(doc, tag, attrs, ...kids);
    const btn = (label, onClick, opts = {}) => h('button', { type: 'button', class: 'btn ' + (opts.kind || ''), title: opts.title, 'aria-label': opts.aria, disabled: opts.disabled, on: { click: onClick } }, label);
    const chip = (label, pressed, onClick) => h('button', { type: 'button', class: 'chip', 'aria-pressed': pressed ? 'true' : 'false', on: { click: onClick } }, label);
    const field = (label, control, hint) => h('label', { class: 'field' }, h('span', {}, label), control, hint ? h('span', { class: 'small muted' }, hint) : null);
    const dot = (color) => h('span', { class: 'dot', style: { background: color || '#64748b' }, 'aria-hidden': 'true' });
    const badge = (text, kind) => h('span', { class: 'badge ' + (kind || '') }, text);
    const empty = (text) => h('p', { class: 'muted' }, text);
    const link = (text, url, opts = {}) => {
      const safe = U.safeUrl(url);
      return h('a', { href: safe || null, target: opts.same ? null : '_blank', rel: 'noopener noreferrer' }, text);
    };
    const tabs = (items, current, onPick, label) => h('div', { class: 'tabs', role: 'tablist', 'aria-label': label || '' },
      items.map(([id, text]) => h('button', { type: 'button', role: 'tab', 'aria-selected': id === current ? 'true' : 'false', on: { click: () => onPick(id) } }, text)));
    return { h, btn, chip, field, dot, badge, empty, link, tabs };
  };

  /** "Tue, Dec 16 at 1:00 PM" from a parsed due ({date,time}); never converts time zones. */
  function dueLabel(due) {
    if (!due) return 'No due date';
    const [y, m, d] = due.date.split('-').map(Number);
    const day = new Date(y, m - 1, d).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
    if (!due.time) return day;
    const [hh, mm] = due.time.split(':').map(Number);
    return day + ' at ' + new Date(2000, 0, 1, hh, mm).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
  }
  const ago = (at) => {
    if (!at) return 'never';
    const mins = Math.round((Date.now() - at) / 60000);
    if (mins < 1) return 'just now';
    if (mins < 60) return mins + ' min ago';
    if (mins < 1440) return Math.round(mins / 60) + ' h ago';
    return Math.round(mins / 1440) + ' days ago';
  };
  const pct = (v, d = 1) => (v === null || v === undefined || !Number.isFinite(v) ? '—' : (Math.round(v * 10 ** d) / 10 ** d) + '%');

  root.NexusKit = { make, dueLabel, ago, pct };
})(globalThis);
