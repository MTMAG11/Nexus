// Schoology page parser. Pure: reads a Document, returns data. No network, no extension APIs.
// Everything that knows about Schoology's markup is in SELECTORS and the functions below,
// so a layout change should only require editing this file (bump VERSION when you do).
(function (root) {
  'use strict';
  const VERSION = '1.5.0';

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
    // The assignment's own field first: a teacher's description may contain the same class name.
    classicDue: ['.assignment-details .due-date', 'p.due-date'],
    classicDescription: '.info-container .info-text, .info-container .info-body',
    // Assignment page, newer layout.
    newBody: '[data-sgy-component="content-box-body"]',
    newDescription: '#immersiveReaderLtiAssignmentContent, [class*="assignment-info-tab-description"]',
    attachments: '.attachments a[href], [class*="attachments-"] a[href]',
    // Assignment page extras.
    titleNoise: '.content-top-below-title, .visually-hidden, .discussion-unread-counter, button, script, style',
    category: '.grading-category',
    period: '.grading-period',
    grade: '.grading-grade',
    revisions: '#dropbox-revisions a.dropbox-view-link',
    submitLink: 'a.dropbox-submit',
    // My Courses.
    courseRow: 'li.course-item',
    courseName: '.course-title',
    courseCode: '.course-code',
    courseSection: '.section-item',
    // Course materials folders.
    folderTable: '#folder-contents-table',
    folderRow: 'tr',
    folderLink: '.folder-title a[href]',
    materialTitle: '.item-title a[href]',
    materialBody: '.item-body',
    // In order of preference: the date on its own, then the whole line under the title.
    materialDue: ['.item-subtitle .small.gray', '.item-subtitle'],
    // Course calendar.
    calendarEvent: '.upcoming-event',
    calendarDay: '.date-header',
    calendarTime: '.upcoming-time',
  };

  const MONTHS = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];
  // Text a reader would see: what a page's scripts and styles contain is code, never content.
  const HIDDEN = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE']);
  function visible(node) {
    let out = '';
    for (const child of node.childNodes) {
      if (child.nodeType === 3) out += child.nodeValue;
      else if (child.nodeType === 1 && !HIDDEN.has(child.tagName)) out += visible(child);
    }
    return out;
  }
  const text = (el) => (el ? visible(el).replace(/\s+/g, ' ').trim() : '');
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

  /**
   * The printed deadline as school-local time: "yyyy-MM-ddTHH:mm", or "yyyy-MM-dd" without a time.
   * The Mac converts it with the school's time zone; this code never guesses one.
   */
  function localFromParts(p) {
    if (!p) return null;
    const day = `${p.year}-${pad(p.month)}-${pad(p.day)}`;
    return p.hour === null ? day : `${day}T${pad(p.hour)}:${pad(p.minute)}`;
  }

  const dueFromTimestamp = (seconds) => new Date(seconds * 1000).toISOString().replace('.000Z', 'Z');

  /** Schoology routes outside links through /link?path=<real address>. */
  function cleanLink(href, base) {
    try {
      const url = new URL(href, base);
      if (url.pathname === '/link' && url.searchParams.get('path')) return cleanLink(url.searchParams.get('path'), base);
      if (url.username || url.password) return null; // "https://schoology.com@elsewhere" style links.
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

  const squash = (s) => String(s || '').replace(/\s+/g, '');
  /** What a description never holds: the page's own fields, files, hand-ins and comments. */
  const NOT_DESCRIBING = () => [...SELECTORS.classicDue, SELECTORS.category, SELECTORS.period, SELECTORS.grade, SELECTORS.revisions, SELECTORS.submitLink, SELECTORS.attachments, 'form', 'textarea', 'h1'].join(', ');
  /**
   * The whole description of an assignment whose page keeps it somewhere Nexus does not know, found by the beginning of it that the course's own
   * list shows. '' when the page does not have it. Found at a real school on 2026-12-26: every page there seemed to have none.
   */
  function describedBy(doc, preview) {
    const start = squash(String(preview || '').trim().replace(/(\u2026|\.{3})$/, ''));
    if (start.length < 12) return '';
    const body = doc.body?.cloneNode(true);
    if (!body) return '';
    body.querySelectorAll('script, style, noscript, template').forEach((n) => n.remove());
    const has = (el) => !!el && squash(el.textContent).includes(start);
    const root = [body.querySelector('#main-inner, #content-wrapper, #center-wrapper, main'), body].find(has);
    if (!root) return '';
    let el = root;
    for (let next = el; next; ) { el = next; next = [...el.children].find(has); }
    if (!squash(el.textContent).startsWith(start)) return '';
    // The first paragraph alone is not all of it: outwards, for as long as nothing else of the page comes in.
    while (el.parentElement && el.parentElement !== root && squash(el.parentElement.textContent).startsWith(start) && !el.parentElement.querySelector(NOT_DESCRIBING())) el = el.parentElement;
    return readableText(el);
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
        // The box it is listed in says whether Schoology still expects it.
        item.overdue = box.matches('.overdue-submissions');
        if (Number.isFinite(seconds) && seconds > 0) {
          item.due = dueFromTimestamp(seconds);
          item.dueExact = true;
          const printed = localFromParts(parseDateText(subtitles[0]));
          if (printed) {
            item.dueLocal = printed;
            item.dueText = subtitles[0];
          }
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

  /** Text of an element without icons, counters and buttons Schoology puts inside headings and links. */
  function cleanText(el) {
    if (!el) return '';
    const copy = el.cloneNode(true);
    copy.querySelectorAll(SELECTORS.titleNoise).forEach((n) => n.remove());
    return text(copy);
  }

  /** "Category: Major Assessment" -> "Major Assessment" */
  function parameter(doc, selector) {
    const el = doc.querySelector(selector);
    if (!el) return '';
    const copy = el.cloneNode(true);
    copy.querySelectorAll('.param-name').forEach((n) => n.remove());
    return text(copy).slice(0, 120);
  }

  /** What Schoology says about your own hand-in and grade. Anything unclear is left out. */
  function submissionInfo(doc) {
    const info = {};
    const revisions = [...doc.querySelectorAll(SELECTORS.revisions)];
    if (revisions.length) {
      const number = (a) => Number(/revision=(\d+)/.exec(a.getAttribute('href') || '')?.[1] || 0);
      const latest = revisions.sort((a, b) => number(a) - number(b))[revisions.length - 1];
      const status = latest.querySelector('.submission-status');
      info.submission = status && (status.classList.contains('late') || /\blate\b/i.test(text(status))) ? 'late' : 'submitted';
    } else if (doc.querySelector(SELECTORS.submitLink)) {
      info.submission = 'missing'; // There is an online drop box and nothing is in it.
    }
    // Only the score: the same block can carry the teacher's comment.
    const grade = doc.querySelector(SELECTORS.grade);
    const received = text(grade?.querySelector('.received-grade'));
    if (received) info.grade = (received + text(grade.querySelector('.max-points'))).slice(0, 40);
    return info;
  }

  function parseAssignment(doc, base, id, result) {
    const url = new URL(base);
    const title = cleanText(doc.querySelector('[class*="heading1-root"]')) || cleanText(doc.querySelector('#center-top h1, #center-top h2, .page-title, h1'));
    const courseLink = [...doc.querySelectorAll('a[href]')].find((a) =>
      /^\/course\/\d+\/?$/.test(a.getAttribute('href') || '') && a.closest('.course-title, [class*="breadcrumb"]'));
    // A description is written by a teacher and can contain anything, including markup that looks like the
    // page's own deadline, category or grade. Those are only read from the page with its description removed.
    const frame = doc.cloneNode(true);
    frame.querySelectorAll(`${SELECTORS.newDescription}, ${SELECTORS.classicDescription}`).forEach((n) => n.remove());
    // An empty element with the same class can remain, so take the first with text.
    let dueText = SELECTORS.classicDue.map((s) => [...frame.querySelectorAll(s)].map(text).find(Boolean)).find(Boolean) || '';
    if (!dueText) {
      frame.querySelectorAll(SELECTORS.newBody).forEach((body) => {
        const label = [...body.querySelectorAll('strong, p')].find((el) => /^Due:/i.test(text(el)));
        if (label && !dueText) dueText = text(label);
      });
    }
    // Here too an empty one can come first (found at a real school, 2026-12-26: most of its assignments seemed to have no description).
    const description = [SELECTORS.newDescription, SELECTORS.classicDescription].flatMap((s) => [...doc.querySelectorAll(s)]).map(readableText).find(Boolean) || '';
    if (!title) {
      result.warnings.push('The assignment title was not found.');
      return;
    }
    const due = localFromParts(parseDateText(dueText));
    if (dueText && !due) result.warnings.push('A due date was shown but could not be read.');
    const item = { schoologyId: id, title, courseName: text(courseLink), description, url: `${url.origin}/assignment/${id}`,
      resources: resources(doc.querySelector('#main-inner, #content-wrapper') || doc, base), ...submissionInfo(frame) };
    const category = parameter(frame, SELECTORS.category);
    const period = parameter(frame, SELECTORS.period);
    if (category) item.category = category;
    if (period) item.period = period;
    // Only a page whose description area was actually there gives the whole description.
    if (description || doc.querySelector('.info-container, ' + SELECTORS.newDescription)) item.descriptionComplete = true;
    if (due) {
      item.due = due;
      item.dueText = dueText;
    }
    // What a whole, normally drawn page leaves out has been removed, not just missed. The grading
    // fields only appear on such pages, so they are what makes missing attachments believable.
    if (item.descriptionComplete) {
      const absent = [];
      if (!description) absent.push('description');
      if (!item.resources.length && (category || period || item.submission)) absent.push('resources');
      if (absent.length) item.absent = absent;
      // The grading line was drawn (category or period beside it) and holds no grade.
      if (!item.grade && (category || period) && doc.querySelector(SELECTORS.grade)) item.gradeRemoved = true;
      // Likewise, a whole page that shows neither a drop box nor a hand-in.
      if (!item.submission && (category || period)) item.noDropbox = true;
    }
    result.items.push(item);
  }

  const truncated = (value) => /(\u2026|\.\.\.)$/.test(value.trim());

  /** The courses listed on My Courses, or null when the page is not that list. */
  function parseCourses(doc) {
    const rows = [...doc.querySelectorAll(SELECTORS.courseRow)];
    if (!rows.length) return null;
    const courses = [];
    for (const row of rows) {
      const name = text(row.querySelector(SELECTORS.courseName));
      row.querySelectorAll(SELECTORS.courseSection).forEach((section) => {
        const link = section.querySelector('a[href]');
        const id = /^\/course\/(\d+)\/?$/.exec(link?.getAttribute('href') || '')?.[1];
        if (!id || !name || courses.some((c) => c.id === id)) return;
        courses.push({ id, name, section: cleanText(section).slice(0, 120), code: text(row.querySelector(SELECTORS.courseCode)),
          parentId: /(\d{4,})$/.exec(row.id || '')?.[1] || '' });
      });
    }
    return courses;
  }

  const MATERIAL_KINDS = [[/\btype-assignment\b/, 'assignment'], [/\btype-(common-)?(assessment|quiz)\w*/, 'assessment'], [/\btype-discussion\b/, 'discussion']];

  /** One materials page: its sub-folders and the work listed in it. `found` is false for other layouts. */
  function parseFolder(doc, base) {
    const result = { found: false, folders: [], items: [], other: 0, login: !!doc.querySelector('input[type="password"]') };
    const table = doc.querySelector(SELECTORS.folderTable);
    if (!table) return result;
    result.found = true;
    const origin = new URL(base).origin;
    for (const row of table.querySelectorAll(SELECTORS.folderRow)) {
      if (row.closest('table') !== table) continue;
      if (row.classList.contains('material-row-folder')) {
        const link = row.querySelector(SELECTORS.folderLink);
        let url;
        try { url = new URL(link.getAttribute('href'), base); } catch (_) { continue; }
        const id = url.searchParams.get('f');
        if (url.origin !== origin || !/^\/course\/\d+\/materials$/.test(url.pathname) || !/^\d+$/.test(id || '')) continue;
        result.folders.push({ id, name: cleanText(link).slice(0, 200), url: `${origin}${url.pathname}?f=${id}` });
        continue;
      }
      const link = row.querySelector(SELECTORS.materialTitle);
      if (!link) continue;
      const href = link.getAttribute('href') || '';
      const kind = MATERIAL_KINDS.find(([pattern]) => pattern.test(row.className))?.[1];
      const id = assignmentId(href) || (kind === 'discussion' ? /\/discussion\/view\/(\d{4,})/.exec(href)?.[1] : null);
      const subtitle = text(SELECTORS.materialDue.map((s) => row.querySelector(s)).find(Boolean));
      const dueText = /^Due\b/i.test(subtitle) ? subtitle.replace(/\s*·.*$/, '') : '';
      const due = localFromParts(parseDateText(dueText));
      // Documents and pages aren't work to do, and a discussion only counts when it has a deadline.
      if (!id || !kind || (kind === 'discussion' && !due)) { result.other++; continue; }
      const url = cleanLink(href, base);
      if (!url || new URL(url).origin !== origin) continue;
      const item = { schoologyId: id, kind, title: cleanText(link).slice(0, 500), url };
      if (due) { item.due = due; item.dueText = dueText.slice(0, 200); }
      const body = row.querySelector(SELECTORS.materialBody);
      if (body) {
        const copy = body.cloneNode(true);
        copy.querySelectorAll('.attachments, [class*="attachments-"], script, style').forEach((n) => n.remove());
        const preview = readableText(copy);
        if (preview) { item.description = preview; item.truncated = truncated(preview); }
      }
      const files = resources(row, base);
      if (files.length) item.resources = files;
      result.items.push(item);
    }
    return result;
  }

  /**
   * The "upcoming" list a course's calendar returns. The timestamp is only trusted when it differs from
   * the printed time by a believable time-zone offset; otherwise the printed time is kept on its own.
   */
  function parseCalendar(doc, base) {
    const origin = new URL(base).origin;
    const result = { found: !!doc.querySelector('.upcoming-events, .upcoming-list'), items: [], warnings: [] };
    let day = '';
    for (const node of doc.querySelectorAll(`${SELECTORS.calendarDay}, ${SELECTORS.calendarEvent}`)) {
      if (node.matches(SELECTORS.calendarDay)) { day = text(node); continue; }
      const link = [...node.querySelectorAll('a[href]')].find((a) => assignmentId(a.getAttribute('href')));
      if (!link) continue;
      const id = assignmentId(link.getAttribute('href'));
      const item = { schoologyId: id, title: cleanText(link).slice(0, 500), url: `${origin}/assignment/${id}` };
      const time = text(node.querySelector(SELECTORS.calendarTime));
      const parts = parseDateText(time ? `${day} at ${time}` : day);
      const printed = localFromParts(parts);
      const seconds = Number(node.getAttribute('data-start'));
      const believable = Number.isFinite(seconds) && seconds > 946684800 && seconds < 4102444800;
      let offset = null;
      if (believable && printed && parts.hour !== null) {
        offset = Date.UTC(parts.year, parts.month - 1, parts.day, parts.hour, parts.minute) / 1000 - seconds;
        if (Math.abs(offset) > 14 * 3600 || offset % 900 !== 0) {
          result.warnings.push(`"${item.title.slice(0, 80)}" shows a time that doesn't match its timestamp.`);
          offset = null;
        }
      }
      if (offset !== null) {
        Object.assign(item, { due: dueFromTimestamp(seconds), dueExact: true, dueLocal: printed, dueText: `Due ${day} at ${time}`, offset });
      } else if (printed) {
        Object.assign(item, { due: printed, dueText: `Due ${day}${time ? ` at ${time}` : ''}` });
      }
      result.items.push(item);
    }
    // One school has one clock: an entry an hour or more from all the others is not trusted either.
    const offsets = result.items.map((i) => i.offset).filter((o) => o !== undefined).sort((a, b) => a - b);
    const usual = offsets[Math.floor(offsets.length / 2)];
    for (const item of result.items) {
      if (item.offset !== undefined && offsets.length > 2 && Math.abs(item.offset - usual) > 3600) {
        result.warnings.push(`"${item.title.slice(0, 80)}" has a timestamp that disagrees with its printed time.`);
        item.due = item.dueLocal;
        delete item.dueExact;
        delete item.dueLocal;
      }
      delete item.offset;
    }
    return result;
  }

  function parse(doc, pageUrl) {
    const url = new URL(pageUrl);
    const result = { parserVersion: VERSION, pageType: 'unsupported', course: '', items: [], warnings: [], hasMore: false };
    if (/^\/login/.test(url.pathname) || doc.querySelector('input[type="password"]')) {
      result.pageType = 'login';
      return result;
    }
    const id = /^\/assignments?\/(\d{4,})(?:\/info)?\/?$/.exec(url.pathname)?.[1];
    if (id) {
      result.pageType = 'assignment';
      parseAssignment(doc, pageUrl, id, result);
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
      const identity = (/\/discussion\/view\//.test(item.url || '') ? 'd' : 'a') + item.schoologyId;
      const previous = unique.get(identity) || {};
      for (const [k, v] of Object.entries(item)) {
        if (k === 'overdue') previous.overdue = previous.overdue || v;
        else if (v !== '' && !(Array.isArray(v) && !v.length)) previous[k] = v;
      }
      unique.set(identity, previous);
    }
    result.items = [...unique.values()];
    const linksExist = [...doc.querySelectorAll('a[href]')].some((a) => assignmentId(a.getAttribute('href')));
    if (!result.items.length && result.pageType !== 'unsupported' && (linksExist || result.pageType === 'assignment')) {
      result.warnings.push(`No assignments could be read. Schoology's layout may have changed (parser ${VERSION}).`);
    }
    return result;
  }

  root.NexusParser = { VERSION, SELECTORS, describedBy, parse, parseCourses, parseFolder, parseCalendar, parseDateText, localFromParts, assignmentId, cleanLink };
})(globalThis);
