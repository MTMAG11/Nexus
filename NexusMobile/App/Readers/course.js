// A course as Schoology arranges it: its materials in their own order, its sections and tools, its grades with what the teacher wrote, its updates and
// its members. Pure: given a page, returns data. Written for how pages were really built at a school on 2026-12-27 (PageShapes.swift); a row that is not
// understood is counted, never dropped in silence. Runs after the extension's own readers and uses them.
(function (root) {
  'use strict';
  const P = root.NexusParser;
  const HIDE = '.visually-hidden, .element-invisible, .infotip-content, .lesson-plan-wrapper, button, script, style, noscript, template';
  const words = (el, max = 300) => { if (!el) return ''; const c = el.cloneNode(true); c.querySelectorAll(HIDE).forEach((n) => n.remove()); return c.textContent.replace(/\s+/g, ' ').trim().slice(0, max); };
  /** Text with its paragraphs. */
  const prose = (el, max = 8000) => {
    if (!el) return ''; const c = el.cloneNode(true); c.querySelectorAll(HIDE + ', .attachments, [class*="attachments-"], form').forEach((n) => n.remove());
    c.querySelectorAll('br').forEach((b) => b.replaceWith('\n')); c.querySelectorAll('p, li, div, h1, h2, h3, h4, tr').forEach((b) => b.append('\n'));
    return c.textContent.replace(/[ \t\u00a0]+/g, ' ').replace(/ *\n */g, '\n').replace(/\n{3,}/g, '\n\n').trim().slice(0, max);
  };
  const at = (href, base) => { try { const u = new URL(href, base); return u.protocol === 'https:' || u.protocol === 'http:' ? u : null; } catch { return null; } };
  const isCut = (t) => /(\u2026|\.{3})$/.test(t);

  /** Files and links under something. `isFile`: Schoology's own copy, which opens here. */
  function files(scope, base) {
    const seen = new Set(), out = [];
    scope.querySelectorAll('.attachments a[href], [class*="attachments-"] a[href]').forEach((a) => {
      const url = P.cleanLink(a.getAttribute('href'), base), title = words(a, 200); if (!url || seen.has(url) || !title) return;
      seen.add(url); out.push({ title, url });
    });
    return out;
  }

  /** Links inside the text itself. Text keeps their words and loses where they lead. */
  function inline(el, base) {
    const seen = new Set(), out = [];
    for (const a of el ? el.querySelectorAll('a[href]') : []) {
      if (a.closest('.attachments, [class*="attachments-"], form')) continue;
      const url = P.cleanLink(a.getAttribute('href'), base); if (!url || seen.has(url) || /^\/user\/\d+/.test(new URL(url).pathname) || /^#/.test(a.getAttribute('href'))) continue;
      seen.add(url); out.push({ title: words(a, 200) || new URL(url).host, url });
    }
    return out;
  }
  const pictures = (el) => (el ? [...el.querySelectorAll('img[src]')].filter((i) => !i.closest('.attachments, a[href*="/user/"]') && !/emoji|emotic|spacer/i.test(i.className + i.getAttribute('src'))).length : 0);

  const KINDS = [[/\btype-assignment\b/, 'assignment'], [/\btype-(common-)?(assessment|quiz)\w*|\btype-course-assessment\b|\btype-assessment-v2\b/, 'assessment'], [/\btype-discussion\b/, 'discussion'],
    [/\btype-page\b/, 'page'], [/\btype-(media-)?album\b/, 'album'], [/\btype-(scorm|package|web)\w*/, 'package'], [/\btype-(external-tool|lti)\w*/, 'tool']];
  const ICONS = [[/external-?tool|lti/, 'tool'], [/link-icon/, 'link'], [/page-icon/, 'page'], [/album/, 'album'], [/discussion/, 'discussion'], [/assessment|quiz/, 'assessment'], [/assignment/, 'assignment']];

  /** One page of materials. found: false when it is not one. */
  function materials(doc, pageUrl) {
    const table = doc.querySelector('#folder-contents-table'), out = { found: !!table, items: [], unread: 0 };
    if (!table) { out.found = !!doc.querySelector('#course-profile-materials-folders, .s-js-materials-body'); return out; }       // a folder with nothing in it has no table
    for (const row of table.querySelectorAll('tr')) {
      if (row.closest('table') !== table || !row.id && !row.className) continue;
      const cls = row.className;
      if (row.classList.contains('material-row-folder')) {
        const a = row.querySelector('.folder-title a[href]'), u = a && at(a.getAttribute('href'), pageUrl), id = u && u.searchParams.get('f');
        if (!id) { out.unread++; continue; }
        const about = prose(row.querySelector('.folder-description, .item-body'), 1000);
        out.items.push({ id: 'f' + id, kind: 'folder', folder: id, title: words(a), url: u.origin + u.pathname + '?f=' + id, color: /folder-color-([a-z]+)/.exec(row.innerHTML)?.[1] || '', about, note: words(row.querySelector('.item-subtitle, .folder-subtitle'), 120) });
        continue;
      }
      const icon = [...row.querySelectorAll('.item-icon, .inline-icon')].map((e) => e.getAttribute('class')).join(' ');
      let kind = KINDS.find(([k]) => k.test(cls))?.[1];
      const main = row.querySelector('.item-title a[href], .document-body-title a[href]') || row.querySelector('.item-info a[href]');
      if (!main) { if (words(row)) out.unread++; continue; }
      const url = P.cleanLink(main.getAttribute('href'), pageUrl); if (!url) { out.unread++; continue; }
      if (!kind) kind = /\/link\/view\//.test(url) || main.closest('.attachments-link') ? 'link' : /\/external_tool\//.test(url) || main.closest('[class*="external-tool"]') ? 'tool' : ICONS.find(([k]) => k.test(icon))?.[1]
        || (main.closest('[class*="attachments-"]') || /\btype-document\b/.test(cls) ? 'file' : 'other');
      const body = prose(row.querySelector('.item-body'), 1200), title = words(main), sub = words(row.querySelector('.item-subtitle .small.gray') || row.querySelector('.item-subtitle'), 160);
      const extra = files(row, pageUrl).filter((f) => f.url !== url);
      const about = body === title ? '' : body;
      const item = { id: row.id || url, kind, title, url, about, cut: isCut(about), note: sub, files: extra };
      const work = P.assignmentId(url); if (work) item.work = work;
      if (/\b(unpublished|locked|not-available)\b/.test(cls) || row.querySelector('.locked, .lock-icon')) item.locked = true;
      if (row.querySelector('.completed-icon, .item-completed, .is-completed, .completion-status-complete')) item.done = true;
      out.items.push(item);
    }
    return out;
  }

  /** The course's own menu and tools, whatever this school has switched on. */
  function sections(doc, pageUrl) {
    const out = [], seen = new Set();
    const add = (key, title, href, isTool) => { const u = at(href, pageUrl); if (!u || !title || seen.has(u.href)) return; seen.add(u.href); out.push({ key, title, url: u.href, tool: !!isTool }); };
    doc.querySelectorAll('#left-nav #menu-s-main a[href]').forEach((a) => {
      const count = a.querySelector('#updates-count'), title = (() => { const c = a.cloneNode(true); c.querySelectorAll(HIDE + ', #updates-count, .materials-dropdown-arrow').forEach((n) => n.remove()); return c.textContent.replace(/\s+/g, ' ').trim().slice(0, 60); })();
      const path = a.getAttribute('href') || '', key = /course-templates/.test(path) ? 'template' : /(\w+)\/?(?:\?|$)/.exec(path.replace(/^.*\/course\/\d+\/?/, ''))?.[1] || 'profile';
      add(key, title, path); const n = parseInt(count?.textContent, 10); if (n > 0 && out.length) out[out.length - 1].count = n;
    });
    doc.querySelectorAll('#menu-s-apps a.app-link[href]').forEach((a) => add('app:' + words(a.querySelector('.app-title') || a, 60), words(a.querySelector('.app-title') || a, 60), a.getAttribute('href'), true));
    return out;
  }

  /** What the report says beside each number: the teacher's comment and the date. The numbers are read by report.js. */
  function report(doc) {
    const r = root.NexusReport.parse(doc); if (!r.ok) return r;
    const beside = new Map(); let course = '';
    doc.querySelectorAll('tr.report-row').forEach((row) => {
      const id = row.getAttribute('data-id') || ''; if (row.classList.contains('course-row')) { course = id; return; } if (!row.classList.contains('item-row')) return;
      const c = row.querySelector('.comment-column .comment'), comment = c ? prose(c, 4000).replace(/^No comment$/i, '') : '', due = words(row.querySelector('.due-date'), 80).replace(/^due\s*/i, '');
      const status = words(row.querySelector('.exception-text'), 40), hand = !!row.querySelector('.has-dropbox-icon');
      beside.set(course + ':' + id, { comment, due, status, hand });
    });
    for (const c of r.courses) for (const p of c.periods) for (const i of [...p.items, ...p.categories.flatMap((x) => x.items)]) {
      const b = beside.get(c.id + ':' + i.id) || {}; if (b.comment) i.comment = b.comment; if (b.due) i.due = b.due; if (b.hand) i.handedIn = true;
    }
    return r;
  }

  /** Updates of a course or of everything: the answer of a feed address, or a page. */
  function feed(doc, pageUrl) {
    const list = doc.querySelector('.s-edge-feed, ul') || doc, out = { found: !!doc.querySelector('.s-edge-feed, .edge-item, li'), items: [], unread: 0, more: '' };
    for (const li of doc.querySelectorAll('li')) {
      const item = li.querySelector(':scope .edge-item') || (li.id.startsWith('edge-') ? li : null); if (!item || li.parentElement.closest('li')) continue;
      const line = li.querySelector('.edge-sentence, .update-sentence-inner') || item, who = line.querySelector('a[href*="/user/"]') || item.querySelector('a[href*="/user/"]');
      const body = li.querySelector('.update-body, .edge-body, .s-rte'), links = inline(body, pageUrl), seen = pictures(body), text = prose(body || line, 6000);
      if (!text && !links.length && !seen) { out.unread++; continue; }
      const where = [...line.querySelectorAll('a[href*="/course/"], a[href*="/group/"]')].pop(), stamp = parseInt(li.getAttribute('timestamp'), 10), name = words(who, 120);
      const talk = [...li.querySelectorAll('a[href]')].map((a) => a.getAttribute('href')).find((h) => /\/(updates|update|edge)\/[\w/]*\d{4,}/.test(h));
      out.items.push({ id: li.id || String(out.items.length), who: name, place: where ? words(where, 120) : '', text: body ? text : text.replace(name, '').trim(), at: stamp > 1e9 ? stamp : null, when: words(li.querySelector('.edge-time, .created .small.gray, .created'), 80),
        files: [...links, ...files(li, pageUrl).filter((f) => !links.some((l) => l.url === f.url))], pictures: seen, comments: parseInt(words(li.querySelector('.s-comments-count, .feed-comment-toggle, .feed-comments-top'), 60).replace(/\D+/g, ''), 10) || 0, url: talk ? at(talk, pageUrl)?.href || '' : '', poll: !!li.querySelector('.s-polls-poll, .polls-results, [class*="poll-option"]') });
    }
    const more = doc.querySelector('.s-edge-feed-more-link a[href]'); if (more) out.more = at(more.getAttribute('href'), pageUrl)?.href || '';
    if (!out.items.length && list.textContent.trim() && !more && !/no (posts|updates|recent)|there are no/i.test(list.textContent)) out.unread++;
    return out;
  }

  function members(doc, pageUrl) {
    const out = { found: !!doc.querySelector('.enrollment-user-list, #roster-wrapper'), items: [], unread: 0, more: '' };
    doc.querySelectorAll('.enrollment-user-list tr').forEach((row) => {
      const a = row.querySelector('.user-name a[href]'), name = words(a, 120); if (!name) { if (words(row)) out.unread++; return; }
      const m = row.querySelector('.enrollment-message a[href]');
      out.items.push({ id: row.id || a.getAttribute('href'), name, admin: /\benrollment-admin\b/.test(row.className) || !!row.querySelector('.admin-icon'), url: at(a.getAttribute('href'), pageUrl)?.href || '', message: m ? at(m.getAttribute('href'), pageUrl)?.href || '' : '' });
    });
    const next = doc.querySelector('.enrollment-pager .next:not(.disabled) a[href], .pager .pager-next a[href], a.pager-next[href]'); if (next) out.more = at(next.getAttribute('href'), pageUrl)?.href || '';
    const total = /\bof\s+(\d+)/.exec(words(doc.querySelector('.enrollment-pager, .pager-count, .enrollment-view-wrapper > :last-child'), 80))?.[1]; if (total) out.total = +total;
    return out;
  }

  /** Where a link kept in the materials leads. */
  function target(doc, pageUrl) {
    const f = doc.querySelector('#main-inner iframe[src]'), a = doc.querySelector('#main-inner a[href*="/link?path="], #main-inner .attachments-link a[href]');
    return { url: P.cleanLink((f || a)?.getAttribute(f ? 'src' : 'href') || '', pageUrl) || '' };
  }

  /** One assignment's own page: all of its text, what was handed in, and whether handing in is open. `preview` is what is known of the text so far. */
  function assignment(doc, pageUrl, preview) {
    const box = [...doc.querySelectorAll('.info-container .info-body, .info-body.s-rte, .assignment-description, .info-container .info-text')].find((e) => prose(e)), whole = prose(box, 40000) || P.describedBy(doc, preview || '');
    const hand = doc.querySelector('a.dropbox-submit[href], .submit-assignment a[href]'), out = { found: !!doc.querySelector('.info-container, .assignment-details, #dropbox-revisions') || !!whole, text: whole, pictures: pictures(box), links: inline(box, pageUrl), submit: hand ? at(hand.getAttribute('href'), pageUrl)?.href || '' : '', mine: [] };
    doc.querySelectorAll('#dropbox-revisions a.dropbox-view-link[href]').forEach((a) => { const title = words(a, 160), u = at(a.getAttribute('href'), pageUrl); if (u && title) out.mine.push({ title, url: u.href }); });
    out.comments = doc.querySelectorAll('.comment-contents-container .comment').length;
    out.rubric = !!doc.querySelector('.s-grades-rubric-grading-launch-btn, .rubric-grade-value, .grading-rubric, a[href*="rubric"]');
    return out;
  }

  root.NexusCourse = { assignment, materials, sections, report, feed, members, target };
})(globalThis);
