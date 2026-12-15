// The only writer of the collected list, and the only code that talks to the Mac app.
importScripts('shared.js');
const HOST = 'com.nexusdesk.bridge';
let queue = Promise.resolve();

/** Serialises storage updates so two tabs can't overwrite each other. */
const locked = (work) => (queue = queue.then(work, work));

const state = async () => ({ items: {}, sent: {}, ...(await chrome.storage.local.get(['items', 'sent', 'lastScan', 'offsetMinutes'])) });

async function remember(found, extra = {}) {
  const { items } = await state();
  const now = Date.now();
  for (const item of found) items[item.schoologyId] = NexusShared.mergeItem(items[item.schoologyId], item, now);
  await chrome.storage.local.set({ items, ...extra });
}

function native(message) {
  return new Promise((resolve) => {
    chrome.runtime.sendNativeMessage(HOST, message, (response) => {
      if (chrome.runtime.lastError) resolve({ ok: false, unavailable: true, error: chrome.runtime.lastError.message });
      else resolve(response || { ok: false, error: 'Nexus Desk sent no reply.' });
    });
  });
}

/** Opt-in: keeps assignments you already approved up to date. New ones always wait for review. */
async function autoSend() {
  if (!(await chrome.storage.local.get('autoSend')).autoSend) return;
  const { items, sent } = await state();
  const changed = Object.keys(sent).filter((id) => items[id] && NexusShared.fingerprint(items[id]) !== sent[id]);
  if (!changed.length) return;
  const reply = await native({ type: 'import', payload: NexusShared.payload(changed.map((id) => items[id]), 'auto', true, []) });
  if (!reply.ok) return; // Left as "updated", so it is retried or can be sent by hand.
  for (const id of changed) sent[id] = NexusShared.fingerprint(items[id]);
  await chrome.storage.local.set({ sent, lastAutoSend: { at: Date.now(), count: changed.length } });
}

async function setBadge(tabId, count) {
  if (tabId === undefined) return;
  await chrome.action.setBadgeBackgroundColor({ color: '#5B5BD6' });
  await chrome.action.setBadgeText({ tabId, text: count ? String(count) : '' });
}

chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (sender.id !== chrome.runtime.id) return;
  if (message.type === 'scanned') {
    const r = message.result;
    locked(async () => {
      const extra = {};
      if (r.pageType !== 'unsupported' && r.pageType !== 'login') {
        extra.lastScan = { at: Date.now(), pageType: r.pageType, course: r.course, found: r.items.length, warnings: r.warnings, parserVersion: r.parserVersion };
      }
      if (typeof r.offsetMinutes === 'number') extra.offsetMinutes = r.offsetMinutes;
      await remember(r.items, extra);
      await autoSend();
      await setBadge(sender.tab?.id, r.items.length);
    }).then(() => reply({ ok: true }));
  } else if (message.type === 'remember') {
    locked(async () => { await remember(message.items); await autoSend(); }).then(() => reply({ ok: true }));
  } else if (message.type === 'native') {
    native(message.message).then(reply);
  } else if (message.type === 'markSent') {
    locked(async () => {
      const { items, sent } = await state();
      for (const id of message.ids) if (items[id]) sent[id] = NexusShared.fingerprint(items[id]);
      await chrome.storage.local.set({ sent });
    }).then(() => reply({ ok: true }));
  } else if (message.type === 'autoSend') {
    locked(async () => { await chrome.storage.local.set({ autoSend: message.on }); await autoSend(); }).then(() => reply({ ok: true }));
  } else if (message.type === 'clear') {
    locked(() => chrome.storage.local.remove(['items', 'sent', 'lastScan', 'lastAutoSend'])).then(() => reply({ ok: true }));
  } else {
    return;
  }
  return true;
});
