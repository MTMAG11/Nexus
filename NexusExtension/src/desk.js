'use strict';
const $ = (id) => document.getElementById(id);
const send = (message) => chrome.runtime.sendMessage(message);
let connected = false;
let toSend = [];
let failedIds = [];
let polling = 0;
let tries = 0;

const open = (hash) => chrome.tabs.create({ url: chrome.runtime.getURL(`src/manage.html${hash}`) });

async function currentCourse() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  return /^https:\/\/[a-z0-9-]+\.schoology\.com\/course\/(\d+)/i.exec(tab?.url || '')?.[1] || null;
}

async function refresh() {
  const who = await send({ type: 'nxWho' }).catch(() => null);
  if (!who || !(who.scope || who.none)) { $('school').textContent = 'Nexus cannot tell who is signed in to Schoology. Open Schoology, then come back.'; return; }
  const stored = await chrome.storage.local.get(['items', 'sent', 'pending', 'failed', 'courses', 'origin', 'lastSync', 'sync', 'settings', 'needsLogin']);
  const running = !!stored.sync?.running && Date.now() - stored.sync.heartbeat < 90000;
  $('running').hidden = !running;
  $('idle').hidden = running;
  if (running) {
    $('progress').textContent = NexusUI.progressText(stored.sync.progress);
    const p = stored.sync.progress || {};
    if (p.phase === 'details' && p.detailsPlanned) Object.assign($('bar'), { max: p.detailsPlanned, value: p.details });
    else $('bar').removeAttribute('value');
  }
  const courses = (stored.courses || []).filter((c) => c.listed !== false && !c.excluded);
  $('school').textContent = !stored.origin ? 'Open your Schoology home page once to get started.'
    : `${new URL(stored.origin).host}${courses.length ? ` · ${courses.length} courses` : ''}${stored.needsLogin ? ' · signed out' : ''}`;
  $('last').textContent = NexusUI.summary(stored.lastSync);
  const alarm = await chrome.alarms.get('nexus-sync');
  $('next').hidden = !alarm;
  if (alarm) $('next').textContent = stored.needsLogin ? 'Automatic sync is paused until you sign in.' : `Next automatic sync: ${NexusUI.when(alarm.scheduledTime)}`;
  for (const id of ['full', 'quick']) $(id).disabled = !stored.origin;
  $('current').disabled = !stored.origin || !(await currentCourse());

  clearTimeout(polling);
  // While a sync runs only its progress changes, and asking the app each second would be wasteful.
  if (running) {
    $('send').disabled = true;
    polling = setTimeout(refresh, 1000);
    return;
  }

  const ping = await send({ type: 'native', message: { type: 'ping' } });
  connected = !!ping.ok;
  $('connection').textContent = connected ? 'Connected to Nexus Desk'
    : ping.unavailable ? 'Not connected. In Nexus Desk: Settings › Schoology' : `Nexus Desk: ${ping.error}`;
  if (connected) await send({ type: 'reconcile' });

  const state = await chrome.storage.local.get(['items', 'sent', 'pending', 'failed']);
  const items = Object.values(state.items || {});
  const known = connected && items.length ? await send({ type: 'preview' }) : null;
  const statuses = items.map((i) => [i, NexusShared.status(i, state, known?.ok ? known.answers[i.schoologyId] : undefined)]);
  const having = (...wanted) => statuses.filter(([, s]) => wanted.includes(s)).map(([i]) => i);
  toSend = having('review', 'changed').filter((i) => i.due).map((i) => i.schoologyId);
  failedIds = having('failed').map((i) => i.schoologyId);
  $('total').textContent = items.length;
  $('review').textContent = toSend.length;
  $('synced').textContent = having('imported', 'synced').length;
  $('failed').textContent = failedIds.length;
  $('send').disabled = !connected || !toSend.length;
  $('send').textContent = toSend.length ? `Send ${toSend.length} to Nexus Desk` : 'Send to Nexus Desk';
  $('retry').hidden = !failedIds.length;
  $('conflicts').hidden = !known?.conflicts;
  $('conflicts').textContent = known?.conflicts ? `${known.conflicts} assignment(s) need your review in Nexus Desk.` : '';

  if (connected && having('approved', 'queued').length && tries++ < 15) polling = setTimeout(refresh, 2000);
}

async function start(mode) {
  $('message').textContent = '';
  const only = mode === 'current' ? [await currentCourse()] : undefined;
  const reply = await send({ type: 'startSync', mode, only });
  if (!reply?.ok) $('message').textContent = reply?.error || 'The sync could not start.';
  await refresh();
}

async function deliver(ids) {
  const stored = await chrome.storage.local.get('lastSync');
  const reply = await send({ type: 'send', ids, parserVersion: chrome.runtime.getManifest().version,
    complete: stored.lastSync?.status !== 'partial', warnings: [] });
  $('message').textContent = reply.ok
    ? `Queued ${reply.queued}. They count as imported once Nexus Desk confirms; open it if it isn't running.` : `Not sent: ${reply.error}`;
  tries = 0;
  await refresh();
}

$('full').addEventListener('click', () => start('full'));
$('quick').addEventListener('click', () => start('quick'));
$('current').addEventListener('click', () => start('current'));
$('cancel').addEventListener('click', async () => { await send({ type: 'cancelSync' }); await refresh(); });
$('send').addEventListener('click', () => deliver(toSend));
$('retry').addEventListener('click', () => deliver(failedIds));
$('manage').addEventListener('click', () => open('#review'));
$('settings').addEventListener('click', () => open('#settings'));

refresh();
// Left open, it stays readable only while the school names the same student.
{ let first = true; NexusStand.keep({ doc: document, host: document.body, send, type: 'nxWho', redraw: () => { if (!first) location.reload(); first = false; } }); }
