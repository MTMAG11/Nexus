'use strict';
const $ = (id) => document.getElementById(id);
const send = (message) => chrome.runtime.sendMessage(message);
let items = [];
let statuses = {};
let selected = new Set();
let touched = false;
let connected = false;
let scanComplete = true;
let warnings = [];

async function activeTab() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  return tab;
}

const toTab = async (message) => chrome.tabs.sendMessage((await activeTab()).id, message);

function formatDue(due) {
  if (!due) return 'No due date yet';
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
  const meta = [item.courseName, formatDue(item.due), item.resources?.length ? `${item.resources.length} attachment(s)` : ''].filter(Boolean).join(' · ');
  const extra = Object.assign(document.createElement('div'), { className: 'desc', textContent: item.description || 'No description read yet.' });
  const link = Object.assign(document.createElement('a'), { href: item.url, textContent: 'Open in Schoology', target: '_blank' });
  body.append(extra, link);
  const wrap = Object.assign(document.createElement('div'), { className: 'body' });
  wrap.append(body, Object.assign(document.createElement('div'), { className: 'meta', textContent: meta }));
  const status = statuses[item.schoologyId] || 'new';
  li.append(box, wrap, Object.assign(document.createElement('span'), { className: `tag ${status}`, textContent: status }));
  return li;
}

function updateButtons() {
  $('send').disabled = !connected || !selected.size;
  $('send').textContent = selected.size ? `Send ${selected.size} to Nexus Desk` : 'Send to Nexus Desk';
  $('export').disabled = !selected.size;
  $('all').checked = items.length > 0 && selected.size === items.length;
}

function exportPayload() {
  const chosen = items.filter((i) => selected.has(i.schoologyId));
  return NexusShared.payload(chosen, chrome.runtime.getManifest().version, scanComplete, warnings.slice(0, 5));
}

async function refresh() {
  const stored = await chrome.storage.local.get(['items', 'sent', 'lastScan', 'autoSend', 'lastAutoSend']);
  $('auto').checked = !!stored.autoSend;
  $('autoStatus').textContent = stored.lastAutoSend
    ? `Last automatic update: ${stored.lastAutoSend.count} on ${new Date(stored.lastAutoSend.at).toLocaleString()}` : '';
  items = Object.values(stored.items || {}).sort((a, b) => (a.due || '9999').localeCompare(b.due || '9999'));
  const ping = await send({ type: 'native', message: { type: 'ping' } });
  connected = !!ping.ok;
  $('connection').textContent = connected
    ? 'Connected to Nexus Desk'
    : ping.unavailable ? 'Not connected. In Nexus Desk: Settings › Schoology › Install Connection' : `Nexus Desk: ${ping.error}`;

  statuses = {};
  let compared = false;
  if (connected && items.length) {
    const reply = await send({ type: 'native', message: { type: 'preview', payload: NexusShared.payload(items.slice(0, 2000), '1', true, []) } });
    if (reply.ok) {
      items.forEach((item, i) => (statuses[item.schoologyId] = reply.statuses[i]));
      compared = true;
    }
  }
  if (!compared) {
    for (const item of items) {
      const before = (stored.sent || {})[item.schoologyId];
      statuses[item.schoologyId] = !before ? 'new' : before === NexusShared.fingerprint(item) ? 'synced' : 'updated';
    }
  }
  // Undated entries (old items in course lists) start unticked, as do things already imported.
  if (!touched) selected = new Set(items.filter((i) => i.due && ['new', 'updated'].includes(statuses[i.schoologyId])).map((i) => i.schoologyId));

  const count = (s) => Object.values(statuses).filter((v) => v === s).length;
  $('total').textContent = items.length;
  $('new').textContent = count('new');
  $('updated').textContent = count('updated');
  $('synced').textContent = count('synced');
  const last = stored.lastScan;
  $('lastScan').textContent = last ? `Last scan ${new Date(last.at).toLocaleString()} · ${last.found} on ${last.pageType} · parser ${last.parserVersion}` : 'Nothing scanned yet';
  warnings = last?.warnings || [];
  $('list').replaceChildren(...items.map(row));
  $('allRow').hidden = !items.length;
  updateButtons();
}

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
    showErrors(r.warnings);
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
  selected = new Set(e.target.checked ? items.map((i) => i.schoologyId) : []);
  $('list').replaceChildren(...items.map(row));
  updateButtons();
});

$('send').addEventListener('click', async () => {
  $('send').disabled = true;
  const ids = [...selected];
  const reply = await send({ type: 'native', message: { type: 'import', payload: exportPayload() } });
  if (reply.ok) {
    await send({ type: 'markSent', ids });
    touched = false;
    $('message').textContent = `Sent ${reply.queued}. Nexus Desk adds them within a few seconds (or when you next open it).`;
    setTimeout(refresh, 6500);
  } else {
    showErrors([`Not sent: ${reply.error}`]);
    updateButtons();
  }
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
  showErrors([]);
  $('message').textContent = 'List cleared.';
  await refresh();
});

scan(false);
