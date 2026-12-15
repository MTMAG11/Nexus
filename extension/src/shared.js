// Logic shared by the service worker and the extension pages.
(function (root) {
  'use strict';

  const DUE_KEYS = ['due', 'dueExact', 'dueLocal', 'dueText'];
  /** Facts about a scan, not about the assignment. */
  const TRANSIENT = ['fromFolder', 'unreadable', 'truncated', 'offset'];

  /** Combines two sightings of one assignment. A missing value never erases a known one. */
  function mergeItem(old, item, now) {
    const merged = { ...(old || {}) };
    for (const [key, value] of Object.entries(item)) {
      if (DUE_KEYS.includes(key) || TRANSIENT.includes(key) || key === 'overdue' || key === 'descriptionComplete' || key === 'description') continue;
      if (value === undefined || value === '' || (Array.isArray(value) && !value.length)) continue;
      merged[key] = value;
    }
    // A preview never replaces the whole description; the whole description replaces anything.
    if (item.description && (item.descriptionComplete || !merged.descriptionComplete)) {
      const shorter = !item.descriptionComplete && merged.description && merged.description.length > item.description.length
        && merged.description.startsWith(item.description.slice(0, 40));
      if (!shorter) merged.description = item.description;
    }
    if (item.descriptionComplete) merged.descriptionComplete = true;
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
    // Only the Upcoming and Overdue boxes know this; other pages leave the last answer in place.
    if (item.overdue !== undefined) merged.overdueAt = item.overdue ? now : 0;
    merged.seenAt = now;
    return merged;
  }

  /** Listed under Overdue recently enough to still be believed. */
  const isOverdue = (i, now) => !!i.overdueAt && (now === undefined ? Date.now() : now) - i.overdueAt < 7 * 86400000;

  /** The deadline in the school's local time when known. */
  const schoolDue = (i) => i.dueLocal || i.due || '';

  const fingerprint = (i) => JSON.stringify([i.title, i.courseName || '', schoolDue(i), i.description || '', (i.resources || []).map((r) => r.url)]
    .concat(i.overdueAt ? ['overdue'] : [],
      [i.category, i.grade, i.submission, i.folder?.join('/')].some(Boolean) ? [[i.category || '', i.grade || '', i.submission || '', i.folder?.join('/') || '']] : []));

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

  /** What could not be read about an assignment, in words, or ''. */
  function missing(item, unread) {
    if (unread && unread[item.schoologyId]) return 'Only the folder listing was read. Open it once in Schoology for the full details.';
    if (!item.due) return 'No due date read yet.';
    return '';
  }

  const assignment = (i, host) => ({
    schoologyId: i.schoologyId, title: i.title, courseName: i.courseName || undefined, due: i.due || undefined,
    dueLocal: i.dueExact ? i.dueLocal : undefined, dueText: i.dueText || undefined,
    description: i.description || undefined, url: i.url, resources: i.resources || [],
    overdue: isOverdue(i) || undefined,
    kind: i.kind, courseId: i.courseId, host: host || undefined, folder: i.folder?.length ? i.folder : undefined,
    category: i.category, period: i.period, grade: i.grade, submission: i.submission,
    descriptionComplete: i.descriptionComplete || undefined,
    checkedAt: i.checkedAt ? new Date(i.checkedAt).toISOString().replace(/\.\d+Z$/, 'Z') : undefined,
  });

  /** The document Nexus Desk imports (docs/import-format.md). */
  function payload(items, parserVersion, complete, warnings, extra = {}) {
    // Only the courses these assignments belong to are described.
    const ids = new Set(items.map((i) => i.courseId).filter(Boolean));
    const courses = (extra.courses || []).filter((c) => ids.has(c.id)).map((c) => ({
      id: c.id, name: c.name, section: c.section || undefined, complete: c.complete,
      scannedAt: c.lastSync ? new Date(c.lastSync).toISOString().replace(/\.\d+Z$/, 'Z') : undefined,
      warnings: c.warnings?.length ? c.warnings.slice(0, 5) : undefined,
    }));
    return {
      format: 'nexusdesk-import', formatVersion: 1, parserVersion, complete, warnings,
      courses: courses.length ? courses : undefined,
      assignments: items.map((i) => assignment(i, extra.host)),
    };
  }

  /** Splits a long list so no message to the app comes near its size limit. */
  function chunks(items, maxBytes = 2_500_000, maxItems = 500) {
    const out = [];
    let current = [], size = 0;
    for (const item of items) {
      const length = JSON.stringify(item).length * 2;
      if (current.length && (size + length > maxBytes || current.length >= maxItems)) { out.push(current); current = []; size = 0; }
      current.push(item);
      size += length;
    }
    if (current.length) out.push(current);
    return out;
  }

  root.NexusShared = { mergeItem, schoolDue, fingerprint, status, payload, missing, chunks };
})(globalThis);
