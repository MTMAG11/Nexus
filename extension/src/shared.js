// Logic shared by the service worker and popup.
(function (root) {
  'use strict';

  const DUE_KEYS = ['due', 'dueExact', 'dueLocal', 'dueText'];

  /** Combines two sightings of one assignment. A missing value never erases a known one. */
  function mergeItem(old, item, now) {
    const merged = { ...(old || {}) };
    for (const [key, value] of Object.entries(item)) {
      if (DUE_KEYS.includes(key)) continue;
      if (value === undefined || value === '' || (Array.isArray(value) && !value.length)) continue;
      // Short list excerpts don't replace the full description from the assignment page.
      if (key === 'description' && merged.description && merged.description.length > value.length && merged.description.startsWith(value.slice(0, 40))) continue;
      merged[key] = value;
    }
    if (item.due) {
      // A printed time that says the same as an exact timestamp adds nothing. Anything else is newer and wins.
      const same = !item.dueExact && merged.dueExact && merged.dueLocal && merged.dueLocal.startsWith(item.due);
      if (!same) {
        merged.due = item.due;
        merged.dueExact = !!item.dueExact;
        merged.dueLocal = item.dueLocal;
      }
      merged.dueText = item.dueText || (same ? merged.dueText : undefined);
    }
    merged.seenAt = now;
    return merged;
  }

  /** The deadline in the school's local time when known. */
  const schoolDue = (i) => i.dueLocal || i.due || '';

  const fingerprint = (i) => JSON.stringify([i.title, i.courseName || '', schoolDue(i), i.description || '', (i.resources || []).map((r) => r.url)]);

  /**
   * Where one assignment stands. Only an acknowledgement from the app makes it "imported".
   * review: collected, not approved. approved: being sent. queued: waiting for the app.
   */
  function status(item, state, preview) {
    const id = item.schoologyId;
    const print = fingerprint(item);
    const pending = (state.pending || {})[id];
    if (pending && pending.fingerprint === print) return pending.batch ? 'queued' : 'approved';
    const failure = (state.failed || {})[id];
    if (failure && failure.fingerprint === print) return 'failed';
    const sent = (state.sent || {})[id];
    if (preview === 'deleted') return 'deleted';
    if (preview === 'synced') return sent === print ? 'imported' : 'synced';
    if (preview === 'updated') return 'changed';
    if (preview) return 'review';
    // Without the app there is nothing to compare with except what it has confirmed before.
    return !sent ? 'review' : sent === print ? 'imported' : 'changed';
  }

  /** The document Nexus Desk imports (docs/import-format.md). */
  function payload(items, parserVersion, complete, warnings) {
    return {
      format: 'nexusdesk-import', formatVersion: 1, parserVersion, complete, warnings,
      assignments: items.map((i) => ({
        schoologyId: i.schoologyId, title: i.title, courseName: i.courseName || undefined, due: i.due || undefined,
        dueLocal: i.dueExact ? i.dueLocal : undefined, dueText: i.dueText || undefined,
        description: i.description || undefined, url: i.url, resources: i.resources || [],
      })),
    };
  }

  root.NexusShared = { mergeItem, schoolDue, fingerprint, status, payload };
})(globalThis);
