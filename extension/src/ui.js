// Helpers shared by the popup and the review page. Text is always set with textContent.
(function (root) {
  'use strict';
  const el = (tag, props = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children.filter((c) => c !== null && c !== undefined && c !== ''));
    return node;
  };
  const when = (at) => (at ? new Date(at).toLocaleString(undefined, { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : 'never');
  const MODES = { full: 'Full sync', quick: 'Quick sync', current: 'Course sync', details: 'Details refresh', force: 'Forced refresh' };
  const ENDINGS = {
    done: 'finished',
    partial: 'finished with gaps',
    cancelled: 'was cancelled',
    interrupted: 'was interrupted. Sync again to continue where it stopped',
    login: 'stopped: sign in to Schoology, then sync again',
    'rate-limited': 'stopped: Schoology asked for fewer requests. Try again later',
    'no-courses': 'stopped: your course list could not be read',
    failed: 'failed',
  };

  /** One sentence about a finished sync. */
  function summary(sync) {
    if (!sync) return 'Not synced yet.';
    const counts = `${sync.new} new, ${sync.changed} changed, ${sync.unchanged} unchanged` + (sync.stats?.failed ? `, ${sync.stats.failed} page${sync.stats.failed === 1 ? '' : 's'} failed` : '')
      + (sync.stats?.limited ? `, ${sync.stats.limited} need opening in Schoology for full details` : '');
    return `${MODES[sync.mode] || 'Sync'} ${ENDINGS[sync.status] || sync.status} · ${when(sync.at)} · ${counts}`;
  }

  function progressText(progress) {
    if (!progress) return 'Starting…';
    if (progress.phase === 'details') return `Reading assignment pages: ${progress.details} of ${progress.detailsPlanned || '…'}`;
    if (progress.phase === 'folders') return `Reading folders: ${progress.folders} read, ${progress.assignments} assignments found`;
    return 'Finding your courses…';
  }

  root.NexusUI = { el, when, summary, progressText };
})(globalThis);
