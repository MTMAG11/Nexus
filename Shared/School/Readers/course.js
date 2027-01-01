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
      const said = talk(li.querySelector('#s_comments, .s_comments'), pageUrl), rest = li.querySelector('a.show-more-link[href]'), own = [...li.querySelectorAll('a[href]')].map((a) => a.getAttribute('href')).find((h) => /\/(updates|update|edge)\/[\w/]*\d{4,}/.test(h));
      out.items.push({ id: li.id || String(out.items.length), who: name, place: where ? words(where, 120) : '', text: body ? text : text.replace(name, '').trim(), at: stamp > 1e9 ? stamp : null, when: words(li.querySelector('.edge-time, .created .small.gray, .created'), 80),
        files: [...links, ...files(li, pageUrl).filter((f) => !links.some((l) => l.url === f.url))], pictures: seen, comments: Math.max(said.length, parseInt(words(li.querySelector('.s-comments-count, .feed-comment-toggle, .feed-comments-top'), 60).replace(/\D+/g, ''), 10) || 0), url: own ? at(own, pageUrl)?.href || '' : '', whole: rest ? at(rest.getAttribute('href'), pageUrl)?.href || '' : '', talk: said, poll: !!li.querySelector('.s-polls-poll, .polls-results, [class*="poll-option"]') });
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
    doc.querySelectorAll('#dropbox-revisions a.dropbox-view-link[href]').forEach((a) => { const c = a.cloneNode(true); c.querySelectorAll('*').forEach((n) => n.append(' ')); const title = words(c, 160).replace(/^Assignment submitted\s+(?=\S)/i, ''), u = at(a.getAttribute('href'), pageUrl); if (u && title) out.mine.push({ title, url: u.href }); });
    out.talk = talk(doc.querySelector('.comment-contents-container'), pageUrl); out.comments = out.talk.length; out.criteria = rubric(doc);
    out.rubric = !!doc.querySelector('.s-grades-rubric-grading-launch-btn, .rubric-grade-value, .grading-rubric, a[href*="rubric"]') || !!out.criteria.length;
    return out;
  }

  /** What people wrote under something, in the order and depth it stands in. Schoology's own notes ("Submitted revision 1") are not somebody's words. */
  function talk(scope, pageUrl) {
    const out = [];
    for (const c of scope ? scope.querySelectorAll('.comment[id^="comment-"]') : []) {
      const own = (sel) => [...c.querySelectorAll(sel)].find((e) => e.closest('.comment[id^="comment-"]') === c), body = own('.comment-body-wrapper');
      if (!body || body.querySelector('.revision-notification') && words(body) === words(body.querySelector('.revision-notification'))) continue;
      const links = inline(body, pageUrl), seen = pictures(body), text = prose(body, 8000), box = own('.comment-comment') || body; if (!text && !links.length && !seen && !files(box, pageUrl).length) continue;
      let depth = -1; for (let e = c.parentElement; e && e !== scope.parentElement; e = e.parentElement) if (e.classList.contains('s_comments_level')) depth++;
      out.push({ id: c.id, who: words(own('.comment-author'), 120), admin: !!c.querySelector(':scope > .comment_picture.is-admin'), when: words(own('.comment-time .small.gray') || own('.comment-time'), 80), text, depth: Math.min(6, Math.max(0, depth)),
        files: [...links, ...files(box, pageUrl).filter((f) => !links.some((l) => l.url === f.url))], pictures: seen, isNew: c.classList.contains('unread') });
    }
    return out;
  }

  /** A discussion: what was asked and what everybody wrote. Some show nothing until one has posted oneself; that is said, not taken for silence. */
  function discussion(doc, pageUrl) {
    const box = doc.querySelector('.course-discussion, .csm-discussion'), ask = doc.querySelector('.discussion-prompt'), all = doc.querySelector('.course-discussion #s_comments, .csm-discussion #s_comments');
    const title = doc.querySelector('h1.page-title'), out = { found: !!box, title: '', text: prose(ask, 40000), links: inline(ask, pageUrl), pictures: pictures(ask), who: '', posts: talk(all, pageUrl), hidden: false, canPost: !!doc.querySelector('.post-comment-form, .reply-comment'), files: [] };
    if (title) { const c = title.cloneNode(true); c.querySelectorAll('.content-top-below-title').forEach((n) => n.remove()); out.title = words(c); }
    out.who = words(doc.querySelector('.discussion-author'), 160); if (box) out.files = [...box.querySelectorAll('.attachments, [class*="attachments-"]')].filter((e) => !e.closest('.comment, form')).flatMap((e) => files(e.parentElement === box ? box.cloneNode(false).appendChild(e.cloneNode(true)).parentElement : e.parentElement, pageUrl)).filter((f, i, l) => l.findIndex((x) => x.url === f.url) === i);
    if (!out.posts.length && box && /(post|respond|reply|comment)[^.]{0,60}(before|to (see|view))|must (post|respond|reply)/i.test(words(doc.querySelector('.discussion-content') || box, 4000))) out.hidden = true;
    return out;
  }

  /** The levels a rubric has. Which one was given is not on this page; the score is. */
  function rubric(doc) {
    const cell = (e) => ({ title: words(e.querySelector('.input-top'), 200), about: words(e.querySelector('.input-bottom'), 1500) });
    return [...doc.querySelectorAll('.rubric-table tr.rubric-row')].map((r) => { const t = r.querySelector('.rubric-row-title'); return { ...cell(t || r), levels: [...r.querySelectorAll('.rating-item')].map(cell).filter((l) => l.title || l.about) }; }).filter((r) => r.title || r.levels.length);
  }

  /** One thing handed in, with what was said about it. */
  function submission(doc, pageUrl) {
    return { found: !!doc.querySelector('#dropbox-viewer-wrapper'), when: words(doc.querySelector('#dropbox-viewer-submitted-date'), 120), status: words(doc.querySelector('.submission-status'), 40), items: talk(doc.querySelector('#dropbox-viewer-comments #s_comments'), pageUrl) };
  }

  /** All of a post whose list shows only its beginning. */
  function whole(doc, pageUrl) { const b = doc.querySelector('.update-body, .s-rte') || doc.body, text = prose(b, 40000); return { found: !!text, text, links: inline(b, pageUrl) }; }

  /** Schoology's own notifications, newest first. */
  function notifications(doc, pageUrl) {
    const list = doc.querySelector('.s-notifications-mini'), out = { found: !!list || !!doc.querySelector('.notif-page-wrapper'), items: [], unread: 0, more: '' }; let day = '';
    for (const li of list ? list.children : []) {
      if (li.classList.contains('notif-date-header')) { day = words(li, 60); continue; }
      if (li.classList.contains('notif-more')) { const a = li.querySelector('a[href]'); if (a) out.more = at(a.getAttribute('href'), pageUrl)?.href || ''; continue; }
      const line = li.querySelector('.edge-sentence'); if (!line) { if (words(li)) out.unread++; continue; }
      const when = words(line.querySelector('.edge-time'), 60), c = line.cloneNode(true); c.querySelectorAll('.edge-time').forEach((n) => n.remove());
      const course = [...line.querySelectorAll('a[href]')].map((a) => [a, /^\/(?:course|group)\/(\d+)\/?$/.exec(at(a.getAttribute('href'), pageUrl)?.pathname || '')]).find((x) => x[1]), item = line.querySelector('.added-item'), text = words(c, 400), links = [...line.querySelectorAll('a[href]')].map((a) => at(a.getAttribute('href'), pageUrl)).filter((u) => u && u.host === new URL(pageUrl).host && !/^\/user\//.test(u.pathname));
      const thing = [...links].reverse().find((u) => !/^\/(course|group)\/\d+\/?$/.test(u.pathname)) || links[0]; if (!text) { out.unread++; continue; }
      const icon = (li.querySelector('.notify-icon')?.getAttribute('class') || '') + ' ' + (li.firstElementChild?.className || '');
      const c2 = c.cloneNode(true); let verb = ''; if (course && item) { [...c2.querySelectorAll('a[href]')].find((a) => a.getAttribute('href') === course[0].getAttribute('href'))?.remove(); c2.querySelectorAll('.added-item').forEach((n) => n.remove()); verb = words(c2, 80); }
      out.items.push({ title: course && item ? words(item, 300) : '', verb, place: course ? words(course[0], 160) : '', course: course ? course[1][1] : '', id: day + '|' + when + '|' + text.slice(0, 120), text, when, day, url: thing ? thing.href : '', kind: /grade/.test(icon) && !/materials/.test(icon) ? 'grade' : /comment|discussion|reply/.test(icon) ? 'talk' : /materials/.test(icon) ? 'materials' : /submi|dropbox/.test(icon) ? 'handin' : /member|enroll|invite|request/.test(icon) ? 'people' : 'other' });
    }
    return out;
  }

  /** The list of messages. Only the list: opening one is what marks it as read, and that is the student's to do. */
  function messages(doc, pageUrl) {
    const table = doc.querySelector('table.privatemsg-list'), out = { found: !!table || !!doc.querySelector('#privatemsg-list'), items: [], unread: 0, more: '' };
    for (const row of table ? table.querySelectorAll('tbody > tr') : []) {
      const a = row.querySelector('a.subject-link[href]'), u = a && at(a.getAttribute('href'), pageUrl); if (!u) { if (row.querySelector('td + td') && words(row)) out.unread++; continue; }
      const line = row.querySelector('.names-date'), when = words(line?.querySelector('.small.gray'), 80), c = line?.cloneNode(true); c?.querySelectorAll('.small.gray').forEach((n) => n.remove());
      out.items.push({ id: u.pathname, title: words(a, 300) || '(no subject)', text: words(row.querySelector('.privatemsg-list-body'), 300), who: words(c, 200).replace(/[\s,\u00b7]+$/, ''), when, url: u.href, isNew: row.classList.contains('privatemsg-unread') });
    }
    const next = doc.querySelector('.pager .pager-next a[href], a.pager-next[href]'); if (next) out.more = at(next.getAttribute('href'), pageUrl)?.href || '';
    return out;
  }

  root.NexusCourse = { assignment, materials, sections, report, feed, whole, members, target, discussion, submission, notifications, messages };
})(globalThis);
