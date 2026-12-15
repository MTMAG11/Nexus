// Logic shared by the service worker and popup.
(function (root) {
  'use strict';

  /** Combines two sightings of one assignment. A missing value never erases a known one. */
  function mergeItem(old, item, now) {
    const merged = { ...(old || {}) };
    for (const [key, value] of Object.entries(item)) {
      if (value === undefined || value === '' || (Array.isArray(value) && !value.length)) continue;
      // A printed date without a known time zone must not replace an exact timestamp.
      if (key === 'due' && merged.dueExact && !/Z$/.test(value)) continue;
      // Short list excerpts don't replace the full description from the assignment page.
      if (key === 'description' && merged.description && merged.description.length > value.length && merged.description.startsWith(value.slice(0, 40))) continue;
      merged[key] = value;
    }
    merged.seenAt = now;
    return merged;
  }

  const fingerprint = (i) => JSON.stringify([i.title, i.courseName || '', i.due || '', i.description || '', (i.resources || []).map((r) => r.url)]);

  /** The document Nexus Desk imports (docs/import-format.md). */
  function payload(items, parserVersion, complete, warnings) {
    return {
      format: 'nexusdesk-import', formatVersion: 1, parserVersion, complete, warnings,
      assignments: items.map((i) => ({
        schoologyId: i.schoologyId, title: i.title, courseName: i.courseName || undefined, due: i.due || undefined,
        description: i.description || undefined, url: i.url, resources: i.resources || [],
      })),
    };
  }

  root.NexusShared = { mergeItem, fingerprint, payload };
})(globalThis);
