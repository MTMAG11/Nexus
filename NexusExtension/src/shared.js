// Logic shared by the service worker and the extension pages.
(function (root) {
  'use strict';

  const DUE_KEYS = ['due', 'dueExact', 'dueLocal', 'dueText'];
  /** Facts about a scan, not about the assignment. */
  const TRANSIENT = ['fromFolder', 'unreadable', 'truncated', 'offset', 'gradeRemoved', 'noDropbox'];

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
    // Only the beginning is known, from a list. A page that seems to have no description may just keep it elsewhere: the beginning stays.
    const unproven = !!merged.description && !merged.descriptionComplete && !item.description && (item.absent || []).includes('description');
    if (item.descriptionComplete && unproven) {
      merged.absent = item.absent.filter((a) => a !== 'description');
      if (merged.absent.includes('resources')) merged.resources = [];
    } else if (item.descriptionComplete) {
      merged.descriptionComplete = true;
      // A whole page that shows no description, or no attachments, is evidence they are gone.
      // A listing or a page that could not be read says nothing either way.
      merged.absent = item.absent || [];
      if (merged.absent.includes('description') && !item.description) merged.description = '';
      if (merged.absent.includes('resources')) merged.resources = [];
    }
    // A whole assignment page with its grading line and no grade: the grade shown before has been taken back.
    if (item.gradeRemoved && !item.grade) delete merged.grade;
    // Seen to happen: the drop box was empty the last time Nexus looked, and now there is something in it. Only that is news (progress.js).
    if (old && old.submission === 'missing' && (item.submission === 'submitted' || item.submission === 'late')) merged.handedAt = now;
    else if (item.submission === 'missing') delete merged.handedAt;
    if (item.submission) { merged.submissionAt = now; delete merged.submissionUnseen; }
    // A whole page with no drop box and no hand-in. An empty box seen earlier no longer says anything; a hand-in seen
    // earlier is kept, and marked as no longer shown, because a missing part of a page is not proof it was withdrawn.
    else if (item.noDropbox && merged.submission === 'missing') { delete merged.submission; delete merged.submissionAt; }
    else if (item.noDropbox && merged.submission) merged.submissionUnseen = now;
    const dueBefore = merged.dueLocal || merged.due || '';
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
    // A deadline that has moved later makes an earlier "overdue" out of date.
    const dueAfter = merged.dueLocal || merged.due || '';
    if (dueBefore && dueAfter > dueBefore && dueAfter.slice(0, 10) > dueBefore.slice(0, 10) && item.overdue === undefined) merged.overdueAt = 0;
    // Only the Upcoming and Overdue boxes know this; other pages leave the last answer in place.
    if (item.overdue !== undefined) merged.overdueAt = item.overdue ? now : 0;
    merged.seenAt = now;
    return merged;
  }

  /** Schoology listed it under Overdue. That stands until something says otherwise: a hand-in, a grade or a later deadline. Time alone does not. */
  const isOverdue = (i) => !!i.overdueAt;

  /** The deadline in the school's local time when known. */
  const schoolDue = (i) => i.dueLocal || i.due || '';

  /** The fingerprint 1.2 stored, still recognised so an upgrade doesn't mark everything as changed. */
  const legacyFingerprint = (i) => JSON.stringify([i.title, i.courseName || '', schoolDue(i), i.description || '', (i.resources || []).map((r) => r.url)]
    .concat(i.overdueAt ? ['overdue'] : [],
      [i.category, i.grade, i.submission, i.folder?.join('/')].some(Boolean) ? [[i.category || '', i.grade || '', i.submission || '', i.folder?.join('/') || '']] : []));

  const squash = (v) => String(v ?? '').normalize('NFC').replace(/\s+/g, ' ').trim();

  /**
   * Everything about an assignment that is worth importing, in one fixed order and spelling. Anything
   * that is only a fact about the scan (when it was seen, whether a page was readable) is left out, and
   * so are differences in whitespace, so two readings of the same page give the same text.
   */
  function canonical(i) {
    return JSON.stringify([
      squash(i.title), squash(i.courseName), i.courseId || '', i.kind || '',
      schoolDue(i),
      squash(i.description), i.descriptionComplete ? 1 : 0,
      (i.resources || []).map((r) => `${squash(r.title)}\t${r.url}`).sort(),
      (i.folder || []).map(squash), squash(i.category), squash(i.period), squash(i.grade), i.submission || '',
      i.overdueAt ? 1 : 0, [...(i.absent || [])].sort(),
      // Only once a report has said it, so everything sent before stays "already sent".
      ...(i.reportedMissing === undefined ? [] : [i.reportedMissing ? 'missing' : 'not missing']),
      ...(i.reportedSettled === undefined ? [] : [i.reportedSettled ? 'settled' : 'not settled']),
    ]);
  }

  /** 53-bit hash (cyrb53), so thousands of fingerprints stay small in storage. */
  function hash(text) {
    let h1 = 0xdeadbeef, h2 = 0x41c6ce57;
    for (let k = 0; k < text.length; k++) {
      const ch = text.charCodeAt(k);
      h1 = Math.imul(h1 ^ ch, 2654435761);
      h2 = Math.imul(h2 ^ ch, 1597334677);
    }
    h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
    h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
    return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(36);
  }

  const fingerprint = (i) => 'v2:' + hash(canonical(i));
  /** Is a stored fingerprint (current or from 1.2) what this assignment looks like now? */
  const same = (stored, i) => !!stored && (stored === fingerprint(i) || stored === legacyFingerprint(i));

  /**
   * Where one assignment stands. Only an acknowledgement from the app makes it "imported".
   * review: collected, not approved. approved: being sent. queued: waiting for the app.
   */
  function status(item, state, preview) {
    const id = item.schoologyId;
    const pending = (state.pending || {})[id];
    if (same(pending?.fingerprint, item)) return pending.batch ? 'queued' : 'approved';
    const failure = (state.failed || {})[id];
    if (same(failure?.fingerprint, item)) return 'failed';
    const sent = (state.sent || {})[id];
    if (preview === 'deleted') return 'deleted';
    if (preview === 'synced') return same(sent, item) ? 'imported' : 'synced';
    if (preview === 'updated') return 'changed';
    if (preview) return 'review';
    // Without the app there is nothing to compare with except what it has confirmed before.
    return !sent ? 'review' : same(sent, item) ? 'imported' : 'changed';
  }

  /** What could not be read about an assignment, in words, or ''. */
  function missing(item, unread) {
    if (unread && unread[item.schoologyId]) return 'Only the folder listing was read. Open it once in Schoology for the full details.';
    if (!item.due) return 'No due date read yet.';
    return '';
  }

  const assignment = (i, host) => ({
    // Nexus Desk knows Schoology's number. It reads the same number from the address, so nothing is lost or new to it.
    schoologyId: root.NexusUtil.bareId(i.schoologyId), title: i.title, courseName: i.courseName || undefined, due: i.due || undefined,
    dueLocal: i.dueExact ? i.dueLocal : undefined, dueText: i.dueText || undefined,
    description: i.description || undefined, url: i.url, resources: i.resources || [],
    overdue: isOverdue(i) || undefined,
    kind: i.kind, courseId: i.courseId, host: host || undefined, folder: i.folder?.length ? i.folder : undefined,
    category: i.category, period: i.period, grade: i.grade, submission: i.submission, missing: i.reportedMissing, settled: i.reportedSettled,
    descriptionComplete: i.descriptionComplete || undefined,
    absent: i.absent?.length ? i.absent : undefined,
    checkedAt: i.checkedAt ? new Date(i.checkedAt).toISOString().replace(/\.\d+Z$/, 'Z') : undefined,
  });

  /** The document Nexus Desk imports (docs/import-format.md at the repository root). */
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

  root.NexusShared = { mergeItem, isOverdue, schoolDue, fingerprint, legacyFingerprint, same, canonical, status, payload, missing, chunks };
})(globalThis);
