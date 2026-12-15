'use strict';
const $ = (id) => document.getElementById(id);
const send = (message) => chrome.runtime.sendMessage(message);
let items = [];
let statuses = {};
let failures = {};
let polling = 0;
let selected = new Set();
let touched = false;
let connected = false;
let scanComplete = true;
let warnings = [];
let unread = {};
let filter = 'all';

const FILTERS = {
  all: () => true,
  review: (i) => ['review', 'changed'].includes(statuses[i.schoologyId]),
  queued: (i) => ['approved', 'queued'].includes(statuses[i.schoologyId]),
  synced: (i) => ['imported', 'synced'].includes(statuses[i.schoologyId]),
  failed: (i) => statuses[i.schoologyId] === 'failed',
  incomplete: (i) => !!NexusShared.missing(i, unread),
};

async function activeTab() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  return tab;
}

const toTab = async (message) => chrome.tabs.sendMessage((await activeTab()).id, message);

function formatDue(due) {
  // A written time has no zone, so it is shown exactly as Schoology wrote it.
  const timed = due.includes('T');
  const date = new Date(timed ? due : `${due}T12:00`);
  return 'Due ' + date.toLocaleString(undefined, { weekday: 'short', month: 'short', day: 'numeric', ...(timed ? { hour: 'numeric', minute: '2-digit' } : {}) });
}

function showErrors(list) {
  $('errors').replaceChildren(...list.map((w) => Object.assign(document.createElement('li'), { textContent: w })));
}

/** Text is always set with textContent: page content never becomes markup here. */
function row(item) {
  const li = document.createElement('li');
  const box = Object.assign(document.createElement('input'), { type: 'checkbox', checked: selected.has(item.schoologyId) });
  box.addEventListener('change', () => {
    touched = true;
    box.checked ? selected.add(item.schoologyId) : selected.delete(item.schoologyId);
    updateButtons();
  });
  const body = Object.assign(document.createElement('details'), { className: 'body' });
  body.append(Object.assign(document.createElement('summary'), { textContent: item.title }));
  const meta = [item.courseName, NexusShared.schoolDue(item) ? formatDue(NexusShared.schoolDue(item)) : '', item.resources?.length ? `${item.resources.length} attachment(s)` : ''].filter(Boolean).join(' · ');
  const extra = Object.assign(document.createElement('div'), { className: 'desc', textContent: item.description || 'No description read yet.' });
  body.append(extra);
  if (/^https:\/\/([a-z0-9-]+\.)*schoology\.com\//i.test(item.url || '')) {
    body.append(Object.assign(document.createElement('a'), { href: item.url, textContent: 'Open in Schoology', target: '_blank', rel: 'noreferrer' }));
  }
  const wrap = Object.assign(document.createElement('div'), { className: 'body' });
  wrap.append(body, Object.assign(document.createElement('div'), { className: 'meta', textContent: meta }));
  const status = statuses[item.schoologyId] || 'review';
  const gap = NexusShared.missing(item, unread);
  if (gap) wrap.append(Object.assign(document.createElement('div'), { className: 'meta missing', textContent: gap }));
  if (status === 'deleted') wrap.append(Object.assign(document.createElement('div'), { className: 'meta', textContent: 'You deleted this in Nexus Desk, so it stays deleted.' }));
  if (status === 'failed') wrap.append(Object.assign(document.createElement('div'), { className: 'meta error', textContent: failures[item.schoologyId]?.error || '' }));
  li.append(box, wrap, Object.assign(document.createElement('span'), { className: `tag ${status}`, textContent: status }));
  return li;
}

const sendable = () => [...selected].filter((id) => !['queued', 'approved'].includes(statuses[id]));

/** Only the list follows the filter; what is ticked stays ticked. */
function showList() {
  const shown = items.filter(FILTERS[filter]);
  $('list').replaceChildren(...shown.map(row));
  for (const button of document.querySelectorAll('[data-filter]')) button.setAttribute('aria-pressed', String(button.dataset.filter === filter));
  $('empty').hidden = !!shown.length;
  $('empty').textContent = items.length ? 'Nothing in this group.' : 'Nothing collected yet. Open your Schoology home page or a course’s Assignments.';
  $('allRow').hidden = !shown.length;
}

function updateButtons() {
  const count = sendable().length;
  $('send').disabled = !connected || !count;
  $('send').textContent = count ? `Send ${count} to Nexus Desk` : 'Send to Nexus Desk';
  $('export').disabled = !selected.size;
  const shown = items.filter(FILTERS[filter]);
  $('all').checked = shown.length > 0 && shown.every((i) => selected.has(i.schoologyId));
}

function exportPayload() {
  const chosen = items.filter((i) => selected.has(i.schoologyId));
  return NexusShared.payload(chosen, chrome.runtime.getManifest().version, scanComplete, warnings.slice(0, 5));
}

async function refresh() {
  const ping = await send({ type: 'native', message: { type: 'ping' } });
  connected = !!ping.ok;
  $('connection').textContent = connected
    ? 'Connected to Nexus Desk'
    : ping.unavailable ? 'Not connected. In Nexus Desk: Settings › Schoology › Install Connection' : `Nexus Desk: ${ping.error}`;
  if (connected) await send({ type: 'reconcile' });

  const stored = await chrome.storage.local.get(['items', 'sent', 'pending', 'failed', 'unread', 'lastScan', 'autoSend', 'lastAutoSend']);
  $('auto').checked = !!stored.autoSend;
  $('autoStatus').textContent = stored.lastAutoSend
    ? `Last automatic update: ${stored.lastAutoSend.count} on ${new Date(stored.lastAutoSend.at).toLocaleString()}` : '';
  failures = stored.failed || {};
  unread = stored.unread || {};
  items = Object.values(stored.items || {}).sort((a, b) => (NexusShared.schoolDue(a) || '9999').localeCompare(NexusShared.schoolDue(b) || '9999'));

  let preview = [];
  if (connected && items.length) {
    const reply = await send({ type: 'native', message: { type: 'preview', payload: NexusShared.payload(items.slice(0, 2000), '1', true, []) } });
    if (reply.ok) preview = reply.statuses;
  }
  statuses = {};
  items.forEach((item, i) => (statuses[item.schoologyId] = NexusShared.status(item, stored, preview[i])));
  // Undated entries (old items in course lists) start unticked, as do things already handled.
  if (!touched) selected = new Set(items.filter((i) => i.due && ['review', 'changed', 'failed'].includes(statuses[i.schoologyId])).map((i) => i.schoologyId));

  const count = (...wanted) => Object.values(statuses).filter((v) => wanted.includes(v)).length;
  $('total').textContent = items.length;
  $('review').textContent = count('review', 'changed');
  $('queued').textContent = count('approved', 'queued');
  $('synced').textContent = count('imported', 'synced');
  $('failed').textContent = count('failed');
  const last = stored.lastScan;
  $('lastScan').textContent = last ? `Last scan ${new Date(last.at).toLocaleString()} · ${last.found} on ${last.pageType} · parser ${last.parserVersion}` : 'Nothing scanned yet';
  warnings = last?.warnings || [];
  showErrors(warnings.concat(last?.hasMore ? ['The last page had more assignments. Press “Scan page” to load them all.'] : []));
  const gaps = items.filter(FILTERS.incomplete).length;
  $('incomplete').hidden = !gaps;
  $('incomplete').textContent = `${gaps} could not be read completely. Show them`;
  if (filter === 'incomplete' && !gaps) filter = 'all';
  showList();
  updateButtons();

  // While something is waiting on the app, keep asking for a while.
  clearTimeout(polling);
  if (connected && count('queued') && refresh.tries++ < 15) polling = setTimeout(refresh, 2000);
}
refresh.tries = 0;

async function scan(loadAll) {
  $('message').textContent = 'Scanning…';
  $('scan').disabled = true;
  try {
    const reply = await toTab({ type: 'scan', loadAll });
    if (!reply?.ok) throw new Error(reply?.error || 'The page did not answer.');
    const r = reply.result;
    scanComplete = reply.complete;
    $('course').textContent = r.course ? `Course: ${r.course}` : '';
    if (r.pageType === 'login') {
      $('pageStatus').textContent = 'Sign in to Schoology first.';
      $('message').textContent = '';
    } else if (r.pageType === 'unsupported') {
      $('pageStatus').textContent = 'This Schoology page has no assignments to read.';
      $('message').textContent = 'Try your home page, a course’s Assignments filter, or an assignment.';
    } else {
      $('pageStatus').textContent = `Reading: ${r.pageType}`;
      $('message').textContent = r.items.length
        ? `Found ${r.items.length} on this page${reply.complete ? '' : ' (more remain on the page)'}.`
        : 'Nothing found on this page.';
    }
    await new Promise((done) => setTimeout(done, 150));
    await refresh();
  } catch (_) {
    $('pageStatus').textContent = 'No Schoology page detected in this tab.';
    $('message').textContent = 'Open Schoology (reload the tab if you just installed the extension).';
    await refresh();
  } finally {
    $('scan').disabled = false;
  }
}

$('scan').addEventListener('click', () => scan(true));

$('details').addEventListener('click', async () => {
  const urls = items.filter((i) => !i.due).map((i) => i.url);
  if (!urls.length) return void ($('message').textContent = 'Every assignment already has a due date.');
  $('details').disabled = true;
  $('message').textContent = `Reading ${Math.min(urls.length, 40)} assignment page(s)… keep this window open.`;
  try {
    const reply = await toTab({ type: 'details', urls });
    if (!reply?.ok) throw new Error(reply?.error || 'The page did not answer.');
    await send({ type: 'remember', items: reply.found });
    await send({ type: 'unread', ids: reply.failed.map((url) => url.split('/').pop()) });
    $('message').textContent = `Read ${reply.found.length}.` + (reply.failed.length ? ` ${reply.failed.length} must be opened in the browser to be read.` : '');
    await refresh();
  } catch (_) {
    $('message').textContent = 'Open a Schoology tab on the same site, then try again.';
  } finally {
    $('details').disabled = false;
  }
});

$('all').addEventListener('change', (e) => {
  touched = true;
  for (const item of items.filter(FILTERS[filter])) {
    if (e.target.checked) selected.add(item.schoologyId);
    else selected.delete(item.schoologyId);
  }
  showList();
  updateButtons();
});

$('send').addEventListener('click', async () => {
  $('send').disabled = true;
  const reply = await send({ type: 'send', ids: sendable(), parserVersion: chrome.runtime.getManifest().version,
    complete: scanComplete, warnings: warnings.slice(0, 5) });
  touched = false;
  $('message').textContent = reply.ok
    ? `Queued ${reply.queued}. They count as imported once Nexus Desk confirms; open it if it isn't running.` : `Not sent: ${reply.error}`;
  refresh.tries = 0;
  await refresh();
});

$('export').addEventListener('click', () => {
  const blob = new Blob([JSON.stringify(exportPayload(), null, 2)], { type: 'application/json' });
  const link = Object.assign(document.createElement('a'), { href: URL.createObjectURL(blob), download: `nexus-import-${new Date().toISOString().slice(0, 10)}.json` });
  link.click();
  URL.revokeObjectURL(link.href);
  $('message').textContent = 'Saved. In Nexus Desk: Settings › Schoology › Import File…';
});

$('auto').addEventListener('change', async (e) => {
  await send({ type: 'autoSend', on: e.target.checked });
  await refresh();
});

$('clear').addEventListener('click', async () => {
  await send({ type: 'clear' });
  touched = false;
  filter = 'all';
  $('message').textContent = 'List cleared.';
  await refresh();
});

for (const button of document.querySelectorAll('[data-filter]')) {
  button.addEventListener('click', () => {
    filter = filter === button.dataset.filter ? 'all' : button.dataset.filter;
    showList();
    updateButtons();
  });
}

scan(false);
