// Walks your own courses and reads them. Pure apart from what it is given: it can only reach the
// network through `fetchPage`, so tests drive it with made-up pages. It never changes anything on Schoology.
(function (root) {
  'use strict';
  const P = () => root.NexusParser;

  const LIMITS = {
    concurrency: 2,
    gap: 250,          // Pause between one worker's requests, in ms.
    maxPages: 600,     // Materials pages per run.
    maxDepth: 8,
    maxDetails: 600,
    maxBytes: 3_000_000,
    timeout: 20000,
    retries: 2,
  };

  const DAY = 86400000;
  const HOUR = 3600000;

  /**
   * How long a read of an assignment's own page is trusted, by how much it matters right now: due within a
   * week or just past (hot), within three weeks or a fortnight past (warm), or neither (cold). Teachers edit
   * instructions, attachments and grades without touching the folder listing, so nothing is trusted forever.
   */
  const MAX_AGE_HOURS = { hot: 6, warm: 24, cold: 168 };
  /** A full sync looks at old work more often than a quick one does. */
  const FULL_COLD_HOURS = 72;

  function tier(due, now) {
    if (!(due >= 0)) return 'warm';
    if (due >= now - 3 * DAY && due <= now + 7 * DAY) return 'hot';
    if (due >= now - 14 * DAY && due <= now + 21 * DAY) return 'warm';
    return 'cold';
  }

  /** The only addresses the scanner will ever request. */
  function allowed(url, origin) {
    let u;
    try { u = new URL(url); } catch (_) { return false; }
    if (u.origin !== origin || u.protocol !== 'https:' || u.username || u.password) return false;
    return /^\/courses(\/mycourses)?$/.test(u.pathname)
      || /^\/course\/\d+\/(materials|calendar_ajax)$/.test(u.pathname)
      || /^\/assignments?\/\d+(\/info)?$/.test(u.pathname)
      || /^\/assessments?\/\d+(\/info)?$/.test(u.pathname);
  }

  class Stop extends Error {
    constructor(reason) { super(reason); this.reason = reason; }
  }

  /** What a row looked like, so an unchanged one needn't have its page read again. */
  const rowPrint = (i) => [i.title, i.dueText || '', i.truncated === undefined ? '' : (i.description || '').slice(0, 200)].join('|');

  const dueTime = (item) => (item.due ? Date.parse(item.due.length === 10 ? `${item.due}T12:00` : item.due) : NaN);

  /** The longest a read stays fresh, in ms; 0 means always read again. */
  function maxAge(item, cached, mode, now) {
    if (mode === 'force') return 0;
    // Pages the scripts draw can't be read; trying again often would only repeat the failure.
    if (cached?.scriptDrawn) return MAX_AGE_HOURS.cold * HOUR;
    const level = tier(dueTime(item.due ? item : cached || {}), now);
    return (level === 'cold' && mode === 'full' ? FULL_COLD_HOURS : MAX_AGE_HOURS[level]) * HOUR;
  }

  /** Does this assignment's own page need reading? */
  function needsDetail(item, cached, mode, now, wanted) {
    if (item.kind === 'discussion') return false;
    if (wanted) return wanted.has(item.schoologyId);
    if (mode === 'force') return true;
    if (!cached?.checkedAt) {
      const level = tier(dueTime(item.due ? item : cached || {}), now);
      return mode !== 'quick' || level !== 'cold' || !cached;
    }
    if (cached.rowPrint && rowPrint(item) !== cached.rowPrint && item.fromFolder) return true;
    return now - cached.checkedAt >= maxAge(item, cached, mode, now);
  }

  async function run(options) {
    const limits = { ...LIMITS, ...(options.limits || {}) };
    const { origin, mode, fetchPage, parseHTML, cache = {} } = options;
    const now = options.now || Date.now;
    const sleep = options.sleep || ((ms) => new Promise((r) => setTimeout(r, ms)));
    const started = now();
    const stats = { requests: 0, bytes: 0, courses: 0, folders: 0, assignments: 0, details: 0, detailsSkipped: 0, detailsFailed: 0, detailsRemaining: 0, failed: 0, limited: 0 };
    const skipped = [];
    const items = new Map();
    const coursesOut = [];
    let listed = [];
    let listedFromPage = false;
    let stop = null;
    let throttled = 0;
    let phase = 'courses';
    let currentName = '';

    const progress = () => options.onProgress?.({ phase, course: currentName, ...stats, found: items.size });
    const skip = (url, reason, course) => {
      stats.failed++;
      if (skipped.length < 50) skipped.push({ path: new URL(url).pathname + new URL(url).search, reason });
      if (course) { course.complete = false; if (course.warnings.length < 5) course.warnings.push(reason); }
    };
    const check = () => {
      if (stop) throw new Stop(stop);
      if (options.isCancelled?.()) throw new Stop((stop = 'cancelled'));
    };

    /** One page, or null with the reason recorded. Signing out or persistent throttling stops everything. */
    async function get(url, course) {
      if (!allowed(url, origin)) { skip(url, 'An address outside your Schoology was ignored.', course); return null; }
      for (let attempt = 0; ; attempt++) {
        check();
        let reply;
        try {
          stats.requests++;
          reply = await fetchPage(url, { timeout: limits.timeout, maxBytes: limits.maxBytes });
        } catch (error) {
          if (error?.tooLarge) { skip(url, 'A page was too large to read.', course); return null; }
          reply = { status: 0 };
        }
        if (reply.status === 429) {
          if (++throttled >= 4) throw new Stop((stop = 'rate-limited'));
          await sleep(Math.min(60, reply.retryAfter || 10) * 1000);
          continue;
        }
        if ((reply.status === 0 || reply.status >= 500) && attempt < limits.retries) { await sleep(1000 * 3 ** attempt); continue; }
        if (reply.status === 0) { skip(url, 'Schoology could not be reached.', course); return null; }
        let landed;
        try { landed = new URL(reply.url || url); } catch (_) { landed = new URL(url); }
        if (landed.origin !== origin || /^\/(login|sso)\b/.test(landed.pathname) || reply.status === 401) throw new Stop((stop = 'login'));
        if (reply.status !== 200) {
          skip(url, reply.status === 403 ? 'Schoology did not allow access to a page.' : `A page returned error ${reply.status}.`, course);
          return null;
        }
        // A redirect to somewhere else (another assignment, an error page) must not be read as this one.
        if (!allowed(landed.href, origin) || !sameThing(new URL(url), landed)) { skip(url, 'A page redirected somewhere unexpected.', course); return null; }
        stats.bytes += reply.text.length;
        throttled = 0;
        await sleep(limits.gap);
        return { text: reply.text, url: landed.href };
      }
    }

    function sameThing(asked, got) {
      const id = (u) => /^\/(?:assignments?|assessments?)\/(\d+)/.exec(u.pathname)?.[1];
      if (id(asked)) return id(got) === id(asked);
      if (/\/materials$/.test(asked.pathname)) return /\/materials$/.test(got.pathname) && got.searchParams.get('f') === asked.searchParams.get('f');
      if (/^\/courses/.test(asked.pathname)) return /^\/courses/.test(got.pathname);
      return asked.pathname === got.pathname;
    }

    /** Runs queued jobs a few at a time; jobs may queue more. */
    async function drain(queue) {
      let next = 0, active = 0, failure = null;
      await new Promise((resolve) => {
        const pump = () => {
          while (!failure && active < limits.concurrency && next < queue.length) {
            const job = queue[next++];
            active++;
            job().catch((error) => { failure = failure || error; }).then(() => { active--; progress(); pump(); });
          }
          if (active === 0 && (failure || next >= queue.length)) resolve();
        };
        pump();
      });
      if (failure) throw failure;
    }

    function collect(item, course) {
      const known = items.get(item.schoologyId);
      if (!known) {
        const fresh = { ...item, courseName: course.name, courseId: course.id };
        items.set(item.schoologyId, fresh);
        stats.assignments = items.size;
        return fresh;
      }
      for (const [key, value] of Object.entries(item)) {
        if (value === undefined || value === '' || (Array.isArray(value) && !value.length)) continue;
        // A real timestamp from the calendar is better than the same time as text.
        if (['due', 'dueExact', 'dueText'].includes(key) && known.dueExact && !item.dueExact && known.dueLocal === item.due) continue;
        if (key === 'description' && known.descriptionComplete && !item.descriptionComplete) continue;
        known[key] = value;
      }
      if (item.dueExact === undefined && item.due && known.dueLocal && known.dueLocal !== item.due) { delete known.dueExact; delete known.dueLocal; }
      return known;
    }

    function folderJob(queue, course, url, path, seen) {
      const key = new URL(url).searchParams.get('f') || `root:${course.id}`;
      if (seen.has(key)) return;
      if (path.length > limits.maxDepth) { skip(url, 'Folders were nested too deeply.', course); return; }
      if (stats.folders + queue.pendingFolders >= limits.maxPages) { skip(url, 'The folder limit for one sync was reached.', course); return; }
      seen.add(key);
      if (path.length) course.seenFolders.add(key);
      queue.pendingFolders++;
      queue.push(async () => {
        queue.pendingFolders--;
        const page = await get(url, course);
        if (!page) return;
        const parsed = P().parseFolder(parseHTML(page.text), page.url);
        if (parsed.login) throw new Stop((stop = 'login'));
        if (!parsed.found) {
          // An empty course or folder has no list; say so rather than guess.
          course.warnings.length < 5 && course.warnings.push(path.length ? `No list was found in the folder "${path.at(-1)}".` : 'No materials list was found.');
          if (!path.length) course.complete = false;
          return;
        }
        stats.folders++;
        const folderId = new URL(url).searchParams.get('f') || '';
        for (const item of parsed.items) {
          const merged = collect({ ...item, folder: path.slice(), folderId, fromFolder: true }, course);
          merged.rowPrint = rowPrint(merged);
          course.count++;
        }
        for (const folder of parsed.folders) {
          if (mode === 'quick' && course.knownFolders.has(folder.id) && !course.activeFolders.has(folder.id)) continue;
          folderJob(queue, course, folder.url, [...path, folder.name], seen);
        }
      });
    }

    function calendarJob(queue, course) {
      queue.push(async () => {
        const url = `${origin}/course/${course.id}/calendar_ajax?original_q=course/${course.id}/materials`;
        const page = await get(url, null);
        if (!page) return;
        let html;
        try { html = JSON.parse(page.text); } catch (_) { html = null; }
        if (html && typeof html === 'object') html = html.html;
        if (typeof html !== 'string') { course.warnings.push('The course calendar was not in the expected form.'); return; }
        const parsed = P().parseCalendar(parseHTML(html), url);
        for (const item of parsed.items) collect(item, course);
        course.warnings.push(...parsed.warnings.slice(0, 3));
      });
    }

    function detailJob(queue, item) {
      queue.push(async () => {
        currentName = item.courseName;
        const page = await get(item.url, null);
        if (!page) { item.unreadable = true; stats.detailsFailed++; return; }
        const parsed = P().parse(parseHTML(page.text), page.url);
        if (parsed.pageType === 'login') throw new Stop((stop = 'login'));
        const detail = parsed.items[0];
        if (!detail || (!detail.due && !detail.descriptionComplete && !detail.category)) {
          // Schoology's newer assignment pages are drawn by scripts. What the folder listed is kept, and
          // opening the page yourself lets the extension read the rest.
          item.unreadable = true;
          item.scriptDrawn = true;
          item.checkedAt = now();
          stats.limited++;
          return;
        }
        // The course is the one being scanned; a linked section's name on the page must not move it.
        delete detail.courseName;
        for (const [key, value] of Object.entries(detail)) {
          if (value === undefined || value === '' || (Array.isArray(value) && !value.length)) continue;
          if (['due', 'dueText'].includes(key) && item.dueExact && item.dueLocal === detail.due) continue;
          if (key === 'due' && item.dueExact && item.dueLocal !== value) { delete item.dueExact; delete item.dueLocal; }
          if (key === 'url') continue;
          item[key] = value;
        }
        if (detail.descriptionComplete) { item.description = detail.description || ''; delete item.truncated; }
        item.checkedAt = now();
        item.scriptDrawn = false;
        stats.details++;
        if (stats.details % 20 === 0) options.onItems?.([...items.values()].filter((i) => i.checkedAt));
      });
    }

    let status = 'done';
    try {
      progress();
      // 1. Which courses there are.
      const page = await get(`${origin}/courses`, null);
      if (page) {
        const doc = parseHTML(page.text);
        if (doc.querySelector('input[type="password"]')) throw new Stop((stop = 'login'));
        listed = P().parseCourses(doc) || [];
        listedFromPage = listed.length > 0;
      }
      if (!listed.length) {
        // Fall back to the courses saved from an earlier sync.
        listed = options.courses || [];
        if (!listed.length) throw new Stop((stop = 'no-courses'));
        skipped.push({ path: '/courses', reason: 'The course list could not be read, so your saved courses were used.' });
      }
      const excluded = new Set(options.excluded || []);
      let chosen = listed.filter((c) => !excluded.has(c.id));
      if (options.only) chosen = listed.filter((c) => options.only.includes(c.id));

      const wanted = options.ids ? new Set(options.ids) : null;
      const work = [];
      work.pendingFolders = 0;
      const seen = new Set();
      if (wanted) {
        // Refreshing chosen assignments: no folders, just their pages.
        for (const id of wanted) if (cache[id]) items.set(id, { ...cache[id] });
      } else {
        phase = 'folders';
        for (const info of chosen) {
          const mine = Object.values(cache).filter((i) => i.courseId === info.id);
          const course = {
            ...info, complete: true, warnings: [], count: 0,
            knownFolders: new Set((options.folders?.[info.id]) || []),
            activeFolders: new Set(mine.filter((i) => dueTime(i) >= now() - 7 * DAY).map((i) => i.folderId)),
            seenFolders: new Set(),
          };
          coursesOut.push(course);
          stats.courses++;
          calendarJob(work, course);
          folderJob(work, course, `${origin}/course/${course.id}/materials`, [], seen);
          // Quick sync goes straight to folders that have had recent work.
          if (mode === 'quick') {
            for (const item of mine) {
              if (!item.folderId || !course.activeFolders.has(item.folderId)) continue;
              folderJob(work, course, `${origin}/course/${course.id}/materials?f=${item.folderId}`, item.folder || [], seen);
            }
          }
        }
        await drain(work);
      }

      // 2. The pages of the assignments that need them, soonest first.
      phase = 'details';
      options.onItems?.([...items.values()]);
      const todo = [];
      for (const item of items.values()) {
        if (needsDetail(item, cache[item.schoologyId], mode, now(), wanted)) todo.push(item);
        else stats.detailsSkipped++;
      }
      todo.sort((a, b) => Math.abs((dueTime(a) || 0) - now()) - Math.abs((dueTime(b) || 0) - now()));
      const details = [];
      todo.slice(0, limits.maxDetails).forEach((item) => detailJob(details, item));
      stats.detailsPlanned = details.length;
      // Work beyond the limit is not lost: it is still due for a read, so the next sync continues with it.
      stats.detailsRemaining = Math.max(0, todo.length - details.length);
      if (stats.detailsRemaining) skipped.push({ path: '', reason: `${stats.detailsRemaining} assignment pages are left for the next sync (the limit for one sync was reached).` });
      await drain(details);
    } catch (error) {
      if (error instanceof Stop) status = error.reason;
      else { status = 'failed'; skipped.push({ path: '', reason: String(error?.message || error).slice(0, 200) }); }
    }
    if (status === 'done' && (stats.failed || stats.detailsRemaining || coursesOut.some((c) => !c.complete))) status = 'partial';
    const complete = status === 'done';
    // What was and wasn't covered, separately, so "partial" says which part.
    const coverage = {
      courses: listedFromPage ? 'complete' : 'partial',
      folders: !coursesOut.length || coursesOut.every((c) => c.complete) && !['cancelled', 'login', 'rate-limited', 'failed'].includes(status) ? 'complete' : 'partial',
      details: stats.detailsRemaining || stats.detailsFailed || ['cancelled', 'login', 'rate-limited', 'failed'].includes(status) ? 'partial' : 'complete',
    };
    return {
      status, complete, mode, coverage, stats: { ...stats, seconds: Math.round((now() - started) / 1000) }, skipped,
      listed, items: [...items.values()],
      courses: coursesOut.map((c) => ({ id: c.id, name: c.name, section: c.section, code: c.code, count: c.count,
        complete: c.complete && !['cancelled', 'login', 'rate-limited', 'failed'].includes(status), warnings: [...new Set(c.warnings)].slice(0, 5), folders: [...c.seenFolders] })),
    };
  }

  root.NexusScanner = { run, allowed, needsDetail, maxAge, tier, rowPrint, LIMITS, MAX_AGE_HOURS };
})(globalThis);
