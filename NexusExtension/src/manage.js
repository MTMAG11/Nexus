'use strict';
const $ = (id) => document.getElementById(id);
const { el } = NexusUI;
const send = (message) => chrome.runtime.sendMessage(message);
let items = [];
let statuses = {};
let state = {};
const selected = new Set();
let touched = false;
let connected = false;
let filter = 'all';

const GROUPS = {
  all: ['All', () => true],
  review: ['To send', (i) => ['review', 'changed'].includes(statuses[i.schoologyId])],
  queued: ['Waiting', (i) => ['approved', 'queued'].includes(statuses[i.schoologyId])],
  synced: ['In the app', (i) => ['imported', 'synced'].includes(statuses[i.schoologyId])],
  failed: ['Failed', (i) => statuses[i.schoologyId] === 'failed'],
  incomplete: ['Incomplete', (i) => !!NexusShared.missing(i, state.unread)],
};

const SUBMISSION = { missing: 'Not handed in', submitted: 'Handed in', late: 'Handed in late' };

function formatDue(due) {
  // A written time has no zone, so it is shown exactly as Schoology wrote it.
  const timed = due.includes('T');
  const date = new Date(timed ? due : `${due}T12:00`);
  return 'Due ' + date.toLocaleString(undefined, { weekday: 'short', month: 'short', day: 'numeric', ...(timed ? { hour: 'numeric', minute: '2-digit' } : {}) });
}

const visible = () => {
  const words = $('search').value.trim().toLowerCase();
  return items.filter(GROUPS[filter][1]).filter((i) => !words || `${i.title} ${i.courseName} ${i.folder?.join(' ')}`.toLowerCase().includes(words));
};

function row(item) {
  const id = item.schoologyId;
  const box = el('input', { type: 'checkbox', checked: selected.has(id) });
  box.setAttribute('aria-label', `Select ${item.title}`);
  box.addEventListener('change', () => {
    touched = true;
    box.checked ? selected.add(id) : selected.delete(id);
    updateButtons();
  });
  const meta = [item.courseName, item.folder?.join(' › '), NexusShared.schoolDue(item) ? formatDue(NexusShared.schoolDue(item)) : '',
    item.category, SUBMISSION[item.submission], item.grade && !state['nx:settings']?.grades?.hidden ? `Grade ${item.grade}` : '',
    item.resources?.length ? `${item.resources.length} attachment(s)` : ''].filter(Boolean).join(' · ');
  const details = el('details', {}, el('summary', { textContent: item.title }),
    el('div', { className: 'desc', textContent: item.description || 'No description.' }),
    !item.descriptionComplete && item.description ? el('div', { className: 'meta', textContent: 'This is a preview. Refresh details for the full text.' }) : null);
  if (/^https:\/\/([a-z0-9-]+\.)*schoology\.com\//i.test(item.url || '')) {
    details.append(el('a', { href: item.url, textContent: 'Open in Schoology', target: '_blank', rel: 'noreferrer' }));
  }
  const status = statuses[id] || 'review';
  const gap = NexusShared.missing(item, state.unread);
  const wrap = el('div', { className: 'body' }, details, el('div', { className: 'meta', textContent: meta }),
    gap ? el('div', { className: 'meta missing', textContent: gap }) : null,
    status === 'deleted' ? el('div', { className: 'meta', textContent: 'You deleted this in Nexus Desk, so it stays deleted.' }) : null,
    status === 'failed' ? el('div', { className: 'meta error', textContent: state.failed?.[id]?.error || '' }) : null);
  return el('li', {}, box, wrap, el('span', { className: `tag ${status}`, textContent: status }));
}

const sendable = () => [...selected].filter((id) => !['queued', 'approved'].includes(statuses[id]));

function updateButtons() {
  const count = sendable().length;
  $('send').disabled = !connected || !count;
  $('send').textContent = count ? `Send ${count} to Nexus Desk` : 'Send to Nexus Desk';
  $('export').disabled = !selected.size;
  $('refresh').disabled = !selected.size || !!state.sync?.running;
  const shown = visible();
  $('all').checked = shown.length > 0 && shown.every((i) => selected.has(i.schoologyId));
}

function showList() {
  const shown = visible();
  $('list').replaceChildren(...shown.map(row));
  $('empty').hidden = !!shown.length;
  $('empty').textContent = items.length ? 'Nothing in this group.' : 'Nothing collected yet. Press Sync All Courses in the Nexus Desk popup.';
  $('filters').replaceChildren(...Object.entries(GROUPS).map(([key, [label, test]]) => {
    const button = el('button', { textContent: `${label} ${items.filter(test).length}` });
    button.setAttribute('aria-pressed', String(key === filter));
    button.addEventListener('click', () => { filter = key; showList(); updateButtons(); });
    return button;
  }));
}

function showCourses() {
  const courses = state.courses || [];
  $('courseList').replaceChildren(...courses.map((course) => {
    const box = el('input', { type: 'checkbox', checked: !course.excluded, disabled: course.listed === false });
    box.addEventListener('change', () => send({ type: 'course', id: course.id, excluded: !box.checked }));
    const note = course.listed === false ? 'No longer in My Courses'
      : course.lastSync ? `${course.count || 0} assignments · synced ${NexusUI.when(course.lastSync)}${course.complete ? '' : ' · incomplete'}` : 'Not synced yet';
    return el('li', {}, box, el('div', { className: 'body' },
      el('div', { textContent: course.name + (course.isNew ? '  (new)' : '') }),
      el('div', { className: 'meta', textContent: [course.section, note].filter(Boolean).join(' · ') }),
      ...(course.warnings || []).map((w) => el('div', { className: 'meta missing', textContent: w }))));
  }));
  if (!courses.length) $('courseList').append(el('li', { className: 'muted', textContent: 'Your courses appear after the first sync.' }));
}

function showReport() {
  const last = state.lastSync;
  $('summary').textContent = NexusUI.summary(last);
  const s = last?.stats;
  $('performance').textContent = s?.requests ? `${s.requests} pages, ${(s.bytes / 1e6).toFixed(1)} MB, ${s.seconds} seconds · ${s.folders} folders · ${s.details} assignment pages read, ${s.detailsSkipped} unchanged` : '';
  const cover = last?.coverage;
  $('coverage').textContent = cover ? `Courses ${cover.courses} · folders ${cover.folders} · assignment pages ${cover.details}${s?.detailsRemaining ? ` · ${s.detailsRemaining} left for next time` : ''}` : '';
  const note = state.storageNote;
  $('storage').textContent = !note ? '' : note.full ? 'The collected list is at its storage limit; clear it to make room.'
    : `To stay within Chrome's storage limit, ${note.dropped} older assignments already sent were dropped from this list. Nothing waiting to be sent was dropped.`;
  $('skipped').replaceChildren(...(last?.skipped || []).map((x) => el('li', { textContent: x.path ? `${x.reason} (${x.path})` : x.reason })));
}

async function load() {
  const who = await send({ type: 'nxWho' }).catch(() => null);
  if (!who || !(who.scope || who.none)) { $('connection').textContent = 'Nexus cannot tell who is signed in to Schoology. Open Schoology, then come back.'; return; }
  state = await chrome.storage.local.get(['items', 'sent', 'pending', 'failed', 'unread', 'courses', 'origin', 'lastSync', 'sync', 'settings', 'nx:settings', 'autoSend', 'storageNote']);
  items = Object.values(state.items || {}).sort((a, b) => (NexusShared.schoolDue(b) || '').localeCompare(NexusShared.schoolDue(a) || ''));
  const ping = await send({ type: 'native', message: { type: 'ping' } });
  connected = !!ping.ok;
  $('connection').textContent = connected ? 'Connected to Nexus Desk' : 'Not connected. In Nexus Desk: Settings › Schoology › Install Connection';
  if (connected) await send({ type: 'reconcile' });
  Object.assign(state, await chrome.storage.local.get(['sent', 'pending', 'failed']));
  const known = connected && items.length ? await send({ type: 'preview' }) : null;
  statuses = {};
  for (const item of items) statuses[item.schoologyId] = NexusShared.status(item, state, known?.ok ? known.answers[item.schoologyId] : undefined);
  if (!touched) {
    selected.clear();
    for (const i of items) if (i.due && ['review', 'changed', 'failed'].includes(statuses[i.schoologyId])) selected.add(i.schoologyId);
  }
  $('interval').value = String(state.settings?.interval || 0);
  $('autoImport').checked = !!state.settings?.autoImport;
  $('auto').checked = !!state.autoSend;
  $('school').textContent = state.origin ? `School: ${new URL(state.origin).host}` : 'No school yet: open your Schoology home page once.';
  showList();
  showCourses();
  showReport();
  updateButtons();
}

$('search').addEventListener('input', () => { showList(); updateButtons(); });
$('all').addEventListener('change', (e) => {
  touched = true;
  for (const item of visible()) e.target.checked ? selected.add(item.schoologyId) : selected.delete(item.schoologyId);
  showList();
  updateButtons();
});
$('send').addEventListener('click', async () => {
  $('send').disabled = true;
  const reply = await send({ type: 'send', ids: sendable(), parserVersion: chrome.runtime.getManifest().version,
    complete: state.lastSync?.status !== 'partial', warnings: [] });
  touched = false;
  $('message').textContent = reply.ok ? `Queued ${reply.queued}. They count as imported once Nexus Desk confirms.` : `Not sent: ${reply.error}`;
  await load();
  setTimeout(load, 3000);
});
$('refresh').addEventListener('click', async () => {
  const reply = await send({ type: 'startSync', mode: 'details', ids: [...selected] });
  $('message').textContent = reply.ok ? 'Reading the chosen assignment pages…' : reply.error;
});
$('force').addEventListener('click', async () => {
  if (!confirm('Read every assignment page again? This takes as long as a first sync.')) return;
  const reply = await send({ type: 'startSync', mode: 'force' });
  $('message').textContent = reply.ok ? 'Reading every assignment page again…' : reply.error;
});
$('export').addEventListener('click', () => {
  const data = NexusShared.payload(items.filter((i) => selected.has(i.schoologyId)), chrome.runtime.getManifest().version,
    state.lastSync?.status !== 'partial', [], { courses: state.courses, host: state.origin ? new URL(state.origin).host : undefined });
  const link = el('a', { href: URL.createObjectURL(new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' })),
    download: `nexus-import-${new Date().toISOString().slice(0, 10)}.json` });
  link.click();
  URL.revokeObjectURL(link.href);
  $('message').textContent = 'Saved. In Nexus Desk: Settings › Schoology › Import File…';
});
$('interval').addEventListener('change', (e) => send({ type: 'settings', values: { interval: Number(e.target.value) } }));
$('autoImport').addEventListener('change', (e) => send({ type: 'settings', values: { autoImport: e.target.checked } }));
$('auto').addEventListener('change', (e) => send({ type: 'autoSend', on: e.target.checked }));
$('clear').addEventListener('click', async () => {
  if (!confirm('Clear the collected list? Nothing in Nexus Desk or Schoology changes.')) return;
  await send({ type: 'clear' });
  touched = false;
  await load();
});

// Redraw when a sync finishes or your choices change, not on every progress tick.
let redraw = 0;
chrome.storage.onChanged.addListener((changes) => {
  if (!['lastSync', 'courses', 'sent', 'failed'].some((k) => k in changes)) return;
  clearTimeout(redraw);
  redraw = setTimeout(load, 500);
});
load();
// Left open, it stays readable only while the school names the same student.
{ let first = true; NexusStand.keep({ doc: document, host: document.body, send, type: 'nxWho', redraw: () => { if (!first) location.reload(); first = false; } }); }
