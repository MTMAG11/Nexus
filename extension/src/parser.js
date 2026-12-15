// Schoology page parser. Pure: reads a Document, returns data. No network, no extension APIs.
// Everything that knows about Schoology's markup is in SELECTORS and the functions below,
// so a layout change should only require editing this file (bump VERSION when you do).
(function (root) {
  'use strict';
  const VERSION = '1.0.0';

  const SELECTORS = {
    // Home and course sidebars: "Upcoming" and "Overdue" boxes.
    sidebarBox: '.upcoming-submissions, .overdue-submissions',
    sidebarEvent: '.upcoming-event',
    sidebarSubtitle: '.event-subtitle',
    sidebarCourse: '[class*="realm-title-course"]',
    sidebarCourseName: '[class*="realm-main-titles"], [class*="realm-title-course-title"]',
    // Course materials filtered to assignments.
    listBody: '.s-js-filtered-view-list, .s-js-materials-body',
    listRow: '.filtered-view-list-row',
    listTitle: '.s-common-block_title a[href]',
    listDescription: '.s-common-block_copy',
    listMore: '.s-js-materials-filter-more-link',
    pageTitle: '#center-top h1.page-title, .page-title, #center-top h2, h1',
    // Assignment page, classic layout.
    classicDue: '.assignment-details .due-date, p.due-date',
    classicDescription: '.info-container .info-text, .info-container .info-body',
    // Assignment page, newer layout.
    newBody: '[data-sgy-component="content-box-body"]',
    newDescription: '#immersiveReaderLtiAssignmentContent, [class*="assignment-info-tab-description"]',
    attachments: '.attachments a[href], [class*="attachments-"] a[href]',
  };

  const MONTHS = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];
  const text = (el) => (el ? el.textContent.replace(/\s+/g, ' ').trim() : '');
  const pad = (n) => String(n).padStart(2, '0');

  function assignmentId(href) {
    const m = /\/(?:assignments?|assessments?)\/(\d{4,})/.exec(href || '');
    return m ? m[1] : null;
  }

  /** "Wednesday, December 16, 2026 at 1:00 pm" -> wall-clock parts, or null. */
  function parseDateText(value) {
    const m = /\b([A-Z][a-z]+)\.?\s+(\d{1,2}),\s*(\d{4})(?:\s+at\s+(\d{1,2}):(\d{2})\s*([ap])\.?m\.?)?/i.exec(value || '');
    if (!m) return null;
    const month = MONTHS.findIndex((name) => name.startsWith(m[1].toLowerCase())) + 1;
    if (!month) return null;
    const parts = { year: +m[3], month, day: +m[2], hour: null, minute: null };
    if (m[4]) {
      parts.hour = (+m[4] % 12) + (m[6].toLowerCase() === 'p' ? 12 : 0);
      parts.minute = +m[5];
    }
    return parts;
  }

  /** Text dates are in the Schoology account's time zone. When the offset is known, make them absolute. */
  function dueFromParts(p, offsetMinutes) {
    if (!p) return null;
    const day = `${p.year}-${pad(p.month)}-${pad(p.day)}`;
    if (p.hour === null) return day;
    if (typeof offsetMinutes !== 'number') return `${day}T${pad(p.hour)}:${pad(p.minute)}`;
    const utc = Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - offsetMinutes * 60000;
    return new Date(utc).toISOString().replace('.000Z', 'Z');
  }

  const dueFromTimestamp = (seconds) => new Date(seconds * 1000).toISOString().replace('.000Z', 'Z');

  /** Account time zone offset, learned where a timestamp and its printed date appear together. */
  function offsetFrom(parts, seconds) {
    if (!parts || parts.hour === null) return null;
    const wall = Date.UTC(parts.year, parts.month - 1, parts.day, parts.hour, parts.minute);
    const offset = Math.round((wall - seconds * 1000) / 60000 / 15) * 15;
    return Math.abs(offset) <= 14 * 60 ? offset : null;
  }

  /** Schoology routes outside links through /link?path=<real address>. */
  function cleanLink(href, base) {
    try {
      const url = new URL(href, base);
      if (url.pathname === '/link' && url.searchParams.get('path')) return cleanLink(url.searchParams.get('path'), base);
      return url.protocol === 'https:' || url.protocol === 'http:' ? url.href : null;
    } catch (_) {
      return null;
    }
  }

  function resources(scope, base) {
    const found = new Map();
    scope.querySelectorAll(SELECTORS.attachments).forEach((a) => {
      const url = cleanLink(a.getAttribute('href'), base);
      if (url && !found.has(url)) found.set(url, { title: text(a).slice(0, 200) || 'Attachment', url });
    });
    return [...found.values()].slice(0, 50);
  }

  function readableText(el) {
    if (!el) return '';
    const blocks = el.querySelectorAll('p, li, h1, h2, h3, h4, tr');
    const lines = blocks.length ? [...blocks].filter((b) => !b.querySelector('p, li')).map(text) : [text(el)];
    return lines.filter(Boolean).join('\n').slice(0, 20000);
  }

  function parseSidebar(doc, base, result) {
    const origin = new URL(base).origin;
    doc.querySelectorAll(SELECTORS.sidebarBox).forEach((box) => {
      box.querySelectorAll(SELECTORS.sidebarEvent).forEach((row) => {
        const link = [...row.querySelectorAll('a[href]')].find((a) => assignmentId(a.getAttribute('href')));
        if (!link) return; // Events that aren't assignments.
        const id = assignmentId(link.getAttribute('href'));
        const seconds = Number(row.getAttribute('data-start'));
        const subtitles = [...row.querySelectorAll(SELECTORS.sidebarSubtitle)].map(text);
        const course = row.querySelector(SELECTORS.sidebarCourse);
        const courseName = text(course && (course.querySelector(SELECTORS.sidebarCourseName) || course)) || subtitles[1] || '';
        const item = { schoologyId: id, title: text(link), courseName, url: `${origin}/assignment/${id}` };
        if (Number.isFinite(seconds) && seconds > 0) {
          item.due = dueFromTimestamp(seconds);
          item.dueExact = true;
          const offset = offsetFrom(parseDateText(subtitles[0]), seconds);
          if (offset !== null) result.offsetMinutes = offset;
        }
        result.items.push(item);
      });
    });
  }

  function parseList(doc, base, result) {
    const origin = new URL(base).origin;
    const courseName = text(doc.querySelector(SELECTORS.pageTitle));
    doc.querySelectorAll(SELECTORS.listRow).forEach((row) => {
      const link = row.querySelector(SELECTORS.listTitle);
      const id = link && assignmentId(link.getAttribute('href'));
      if (!id) return;
      const copy = row.querySelector(SELECTORS.listDescription);
      let description = '';
      if (copy) description = [...copy.querySelectorAll('p')].map(text).filter(Boolean).join('\n');
      result.items.push({ schoologyId: id, title: text(link), courseName, description, url: `${origin}/assignment/${id}`, resources: resources(row, base) });
    });
    result.hasMore = !!doc.querySelector(SELECTORS.listMore);
  }

  function parseAssignment(doc, base, id, result, offsetMinutes) {
    const url = new URL(base);
    const title = text(doc.querySelector('[class*="heading1-root"]')) || text(doc.querySelector('#center-top h1, #center-top h2, .page-title, h1'));
    const courseLink = [...doc.querySelectorAll('a[href]')].find((a) =>
      /^\/course\/\d+\/?$/.test(a.getAttribute('href') || '') && a.closest('.course-title, [class*="breadcrumb"]'));
    // The description can contain an empty element with the same class, so take the first with text.
    let dueText = [...doc.querySelectorAll(SELECTORS.classicDue)].map(text).find(Boolean) || '';
    if (!dueText) {
      doc.querySelectorAll(SELECTORS.newBody).forEach((body) => {
        const label = [...body.querySelectorAll('strong, p')].find((el) => /^Due:/i.test(text(el)));
        if (label && !dueText) dueText = text(label);
      });
    }
    const description = readableText(doc.querySelector(SELECTORS.newDescription) || doc.querySelector(SELECTORS.classicDescription));
    if (!title) {
      result.warnings.push('The assignment title was not found.');
      return;
    }
    const due = dueFromParts(parseDateText(dueText), offsetMinutes);
    if (dueText && !due) result.warnings.push('A due date was shown but could not be read.');
    const item = { schoologyId: id, title, courseName: text(courseLink), description, url: `${url.origin}/assignment/${id}`,
      resources: resources(doc.querySelector('#main-inner, #content-wrapper') || doc, base) };
    if (due) item.due = due;
    result.items.push(item);
  }

  function parse(doc, pageUrl, options = {}) {
    const url = new URL(pageUrl);
    const result = { parserVersion: VERSION, pageType: 'unsupported', course: '', items: [], warnings: [], hasMore: false, offsetMinutes: null };
    if (/^\/login/.test(url.pathname) || doc.querySelector('input[type="password"]')) {
      result.pageType = 'login';
      return result;
    }
    const id = /^\/assignments?\/(\d{4,})(?:\/info)?\/?$/.exec(url.pathname)?.[1];
    if (id) {
      result.pageType = 'assignment';
      parseAssignment(doc, pageUrl, id, result, options.offsetMinutes);
      result.course = result.items[0]?.courseName || '';
    } else {
      const inCourse = /^\/course\/\d+/.test(url.pathname);
      if (inCourse) result.course = text(doc.querySelector(SELECTORS.pageTitle));
      if (doc.querySelector(SELECTORS.listRow)) {
        result.pageType = 'course assignment list';
        parseList(doc, pageUrl, result);
      }
      if (doc.querySelector(SELECTORS.sidebarBox)) {
        if (result.pageType === 'unsupported') result.pageType = inCourse ? 'course page' : 'home';
        parseSidebar(doc, pageUrl, result);
      }
    }
    // Merge repeats of the same assignment on one page.
    const unique = new Map();
    for (const item of result.items) {
      if (!item.title) { result.warnings.push('An entry without a title was skipped.'); continue; }
      const previous = unique.get(item.schoologyId) || {};
      for (const [k, v] of Object.entries(item)) if (v !== '' && !(Array.isArray(v) && !v.length)) previous[k] = v;
      unique.set(item.schoologyId, previous);
    }
    result.items = [...unique.values()];
    const linksExist = [...doc.querySelectorAll('a[href]')].some((a) => assignmentId(a.getAttribute('href')));
    if (!result.items.length && result.pageType !== 'unsupported' && (linksExist || result.pageType === 'assignment')) {
      result.warnings.push(`No assignments could be read. Schoology's layout may have changed (parser ${VERSION}).`);
    }
    return result;
  }

  root.NexusParser = { VERSION, SELECTORS, parse, parseDateText, dueFromParts, offsetFrom, assignmentId, cleanLink };
})(globalThis);
