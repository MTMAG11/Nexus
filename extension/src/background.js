// The only writer of the collected list, and the only code that talks to the Mac app.
importScripts('shared.js');
const HOST = 'com.nexusdesk.bridge';
let queue = Promise.resolve();

/** Serialises storage updates so two tabs can't overwrite each other. */
const locked = (work) => (queue = queue.then(work, work));

const state = async () => ({
  items: {}, sent: {}, pending: {}, failed: {}, unread: {},
  ...(await chrome.storage.local.get(['items', 'sent', 'pending', 'failed', 'unread', 'lastScan'])),
});

/** Chrome gives an extension limited storage, so the list keeps the most recently seen. */
const KEEP = 1500;

async function remember(found, extra = {}) {
  const { items, sent, pending, failed, unread } = await state();
  const now = Date.now();
  for (const item of found) {
    items[item.schoologyId] = NexusShared.mergeItem(items[item.schoologyId], item, now);
    if (item.due || item.description) delete unread[item.schoologyId];
  }
  const stale = Object.keys(items).sort((a, b) => items[b].seenAt - items[a].seenAt).slice(KEEP);
  for (const id of stale) for (const map of [items, sent, pending, failed, unread]) delete map[id];
  await chrome.storage.local.set({ items, sent, pending, failed, unread, ...extra });
}

function native(message) {
  return new Promise((resolve) => {
    chrome.runtime.sendNativeMessage(HOST, message, (response) => {
      if (chrome.runtime.lastError) resolve({ ok: false, unavailable: true, error: chrome.runtime.lastError.message });
      else resolve(response || { ok: false, error: 'Nexus Desk sent no reply.' });
    });
  });
}

/**
 * Hands assignments to the app. They are "queued" until the app says what happened.
 * Callers hold the lock.
 */
async function deliver(ids, parserVersion, complete, warnings) {
  const { items, pending, failed } = await state();
  // Something already on its way isn't sent twice.
  const chosen = ids.filter((id) => items[id] && pending[id]?.fingerprint !== NexusShared.fingerprint(items[id])).slice(0, 2000);
  if (!chosen.length) return { ok: true, queued: 0 };
  const list = chosen.map((id) => items[id]);
  for (const item of list) {
    pending[item.schoologyId] = { batch: null, fingerprint: NexusShared.fingerprint(item), at: Date.now() };
    delete failed[item.schoologyId];
  }
  await chrome.storage.local.set({ pending, failed });

  const reply = await native({ type: 'import', payload: NexusShared.payload(list, parserVersion, complete, warnings) });
  const error = !reply.ok ? reply.error
    : !reply.batch ? 'This copy of Nexus Desk is too old to confirm imports. Install the current app.' : null;
  for (const item of list) {
    const id = item.schoologyId;
    if (error) {
      failed[id] = { fingerprint: pending[id].fingerprint, error };
      delete pending[id];
    } else {
      pending[id].batch = reply.batch;
    }
  }
  await chrome.storage.local.set({ pending, failed });
  return error ? { ok: false, error, unavailable: reply.unavailable } : { ok: true, queued: chosen.length };
}

/** Asks the app what became of queued imports. Callers hold the lock. */
async function reconcile() {
  const { sent, pending, failed } = await state();
  const ids = Object.keys(pending);
  if (!ids.length) return;
  // Interrupted before the app answered: offer it for sending again.
  for (const id of ids) {
    if (!pending[id].batch && Date.now() - pending[id].at > 60000) {
      failed[id] = { fingerprint: pending[id].fingerprint, error: 'Sending was interrupted. Send it again.' };
      delete pending[id];
    }
  }
  const batches = [...new Set(Object.values(pending).map((p) => p.batch).filter(Boolean))];
  const reply = batches.length ? await native({ type: 'status', batches: batches.slice(0, 200) }) : null;
  if (reply?.ok) {
    for (const [id, entry] of Object.entries(pending)) {
      const receipt = reply.receipts?.[entry.batch];
      if (!receipt || receipt.status === 'queued') continue;
      if (receipt.status === 'imported' && !receipt.rejected?.includes(id)) {
        sent[id] = entry.fingerprint;
        delete failed[id];
      } else {
        failed[id] = {
          fingerprint: entry.fingerprint,
          error: receipt.status === 'unknown' ? 'Nexus Desk has no record of this import. Send it again.'
            : receipt.message || 'Nexus Desk could not import this.',
        };
      }
      delete pending[id];
    }
  }
  await chrome.storage.local.set({ sent, pending, failed });
}

/** Opt-in: keeps assignments you already approved up to date. New ones always wait for review. */
async function autoSend() {
  if (!(await chrome.storage.local.get('autoSend')).autoSend) return;
  const { items, sent, failed } = await state();
  const changed = Object.keys(sent).filter((id) => {
    if (!items[id]) return false;
    const print = NexusShared.fingerprint(items[id]);
    // A version the app already refused waits for you rather than being retried on every page.
    return print !== sent[id] && failed[id]?.fingerprint !== print;
  });
  if (!changed.length) return;
  const result = await deliver(changed, 'auto', true, []);
  if (result.unavailable) {
    // The app couldn't be reached at all, so try again next time.
    const later = (await state()).failed;
    for (const id of changed) delete later[id];
    await chrome.storage.local.set({ failed: later });
  } else if (result.queued) {
    await chrome.storage.local.set({ lastAutoSend: { at: Date.now(), count: result.queued } });
  }
}

async function setBadge(tabId, count) {
  if (tabId === undefined) return;
  await chrome.action.setBadgeBackgroundColor({ color: '#5B5BD6' });
  await chrome.action.setBadgeText({ tabId, text: count ? String(count) : '' });
}

const handlers = {
  async scanned({ result: r }, sender) {
    const extra = {};
    if (r.pageType !== 'unsupported' && r.pageType !== 'login') {
      extra.lastScan = { at: Date.now(), pageType: r.pageType, course: r.course, found: r.items.length, warnings: r.warnings,
        parserVersion: r.parserVersion, hasMore: !!r.hasMore };
    }
    await remember(r.items, extra);
    await reconcile();
    await autoSend();
    await setBadge(sender.tab?.id, r.items.length);
  },
  async remember({ items }) {
    await remember(items);
    await autoSend();
  },
  /** Pages that were opened for details and gave nothing back. */
  async unread({ ids }) {
    const { items, unread } = await state();
    for (const id of ids) if (items[id]) unread[id] = Date.now();
    await chrome.storage.local.set({ unread });
  },
  send: ({ ids, parserVersion, complete, warnings }) => deliver(ids, parserVersion, complete, warnings),
  reconcile,
  async autoSend({ on }) {
    await chrome.storage.local.set({ autoSend: on });
    await autoSend();
  },
  clear: () => chrome.storage.local.remove(['items', 'sent', 'pending', 'failed', 'unread', 'lastScan', 'lastAutoSend']),
};

chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (sender.id !== chrome.runtime.id) return;
  // Pages' content scripts may only report what they saw; everything else comes from the popup.
  if (sender.tab && message.type !== 'scanned') return;
  if (message.type === 'native') {
    if (!['ping', 'preview'].includes(message.message?.type)) return;
    native(message.message).then(reply);
  } else if (Object.hasOwn(handlers, message.type)) {
    locked(() => handlers[message.type](message, sender)).then(
      (result) => reply(result || { ok: true }),
      (error) => reply({ ok: false, error: String(error?.message || error) }));
  } else {
    return;
  }
  return true;
});
