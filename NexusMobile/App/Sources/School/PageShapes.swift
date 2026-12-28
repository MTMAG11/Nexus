#if DEBUG
import WebKit
import NexusCore

/// For a developer's own phone: how the school builds its pages, so the readers can be written for what is there and not for what one remembers.
/// `nexus://shapes` asks for pages the student can open, one at a time, and writes elements, classes, kinds of address and lengths of text. The words
/// themselves are kept only from menus, table heads and labels. Nothing is opened that starts, sends, joins, signs out or marks anything as read.
@MainActor enum PageShapes {
    static var tab: (() -> WKWebView?)?
    private static var going = false
    static func survey(_ m: MobileModel, onlyTab: Bool = false, talk: String? = nil) async {
        guard !going, let a = m.book.current, let w = a.webSession, let s = a.school else { return }
        going = true; defer { going = false }
        let out = AccountBook.root.appendingPathComponent("page-survey.txt"), session = SchoolSession(site: SchoolSite(host: s.host), session: w)
        func write(_ t: String) { try? t.write(to: out, atomically: true, encoding: .utf8) }
        write("reading")
        var said = ""
        if let t = tab?(), let r = try? await t.evaluateJavaScript(Self.scrolls, in: nil, contentWorld: .defaultClient) as? String { said += "TAB " + r + "\n\n" }
        if let t = tab?(), let r = try? await t.evaluateJavaScript(Self.light, in: nil, contentWorld: .defaultClient) as? String { said += "LIGHT " + r + "\n\n" }
        if let t = tab?(), let r = try? await t.evaluateJavaScript(Self.boxes, in: nil, contentWorld: .defaultClient) as? String { said += "BOXES " + r + "\n\n" }
        if let t = tab?(), let r = try? await t.evaluateJavaScript(Self.icons, in: nil, contentWorld: .defaultClient) as? String { said += "ICONS " + r + "\n\n" }
        if let t = tab?(), let r = try? await t.callAsyncJavaScript(Self.knob, arguments: [:], in: nil, contentWorld: .page) as? String { said += "KNOB " + r + "\n\n" }
        if onlyTab { write(said); session.close(); return }
        do {
            try await session.arrive("home")
            let courses = m.data.courses.flatMap { $0.schoologyIDs ?? [] }, r = try await session.web.callAsyncJavaScript(talk != nil ? Self.tools + Self.talk : Self.tools + Self.script, arguments: talk != nil ? Self.talked(m, talk == "more") : ["courses": courses, "user": s.userId], in: nil, contentWorld: .defaultClient)
            said += r as? String ?? "nothing"
        } catch { said += "failed: \(error)" }
        write(said); session.close()
    }
    private static let scrolls = """
    (() => { const s = (e) => { const c = getComputedStyle(e); return e.tagName + '#' + e.id + ' ' + e.scrollHeight + '/' + e.clientHeight + ' overflow ' + c.overflowX + ' ' + c.overflowY + ' position ' + c.position + ' height ' + c.height + ' touch ' + c.touchAction; };
      return innerWidth + 'x' + innerHeight + ' ' + [document.documentElement, document.body, ...document.querySelectorAll('#body,#wrapper,#container,#main,#main-inner,#center-wrapper,#center-inner,#right-column,#sidebar-left,#course-profile-materials,#folder-contents-table')].map(s).join('\\n'); })()
    """
    /// What is still light on a dark page, and dark words on a dark ground: which elements, never what they say.
    private static let light = """
    (() => { const name = (e) => e.tagName.toLowerCase() + (e.id ? '#' + e.id.replace(/\\d+/g, '0') : '') + [...e.classList].slice(0, 5).map((c) => '.' + c.replace(/\\d{3,}/g, '0')).join('');
      const rgb = (c) => { const m = /rgba?\\(([\\d.]+), ([\\d.]+), ([\\d.]+)(?:, ([\\d.]+))?/.exec(c); return m && (m[4] === undefined || +m[4] > 0.5) ? (0.299 * m[1] + 0.587 * m[2] + 0.114 * m[3]) : null; }, out = new Set();
      for (const e of document.body.querySelectorAll('*')) { const b = e.getBoundingClientRect(); if (b.width < 8 || b.height < 6) continue; const c = getComputedStyle(e), g = rgb(c.backgroundColor), way = [e.parentElement?.parentElement, e.parentElement, e].filter(Boolean).map(name).join(' > '), size = ' ' + Math.round(b.width) + 'x' + Math.round(b.height);
        if (g !== null && g > 200) out.add('ground ' + way + size); if (/gradient|url/.test(c.backgroundImage) && !/^(img|svg)$/i.test(e.tagName)) out.add('picture ' + way + size + ' ' + c.backgroundImage.replace(/url\\([^)]*\\)/g, 'url').slice(0, 90));
        const t = rgb(c.color); if (t !== null && t < 70 && [...e.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim())) out.add('dark words ' + way + size);
        if (b.right > innerWidth + 4 || b.left < -4) out.add('off the side ' + way + ' ' + Math.round(b.left) + '..' + Math.round(b.right) + ' of ' + innerWidth); }
      return location.pathname.replace(/\\d+/g, '0') + '\\n' + [...out].slice(0, 140).join('\\n'); })()
    """
    /// How the pictures in Schoology's own header are drawn: elements, classes and colours.
    private static let icons = """
    (() => { const out = [], cls = (e) => [...e.classList].map((c) => '.' + c.replace(/\\d{3,}/g, '0')).join('');
      for (const e of document.querySelectorAll('#header svg, #header svg *, #header img, #header i, #header use')) { const c = getComputedStyle(e); out.push(e.tagName + cls(e) + ' in ' + e.parentElement.tagName + cls(e.parentElement) + ' [' + [...e.attributes].filter((a) => !/^(d|src|alt|title|aria-label|points)$/.test(a.name)).map((a) => a.name + '=' + a.value.replace(/\\d{3,}/g, '0').slice(0, 40)).join(' ') + '] fill ' + c.fill + ' stroke ' + c.stroke + ' colour ' + c.color + ' size ' + c.width + 'x' + c.height + ' filter ' + c.filter + ' ' + (c.backgroundImage === 'none' ? '' : 'picture')); }
      return out.slice(0, 80).join('\\n'); })()
    """
    /// Where the parts of a page stand and what room they take: elements, classes and measures, never words.
    private static let boxes = """
    (() => { const out = [], n0 = (v) => Math.round(parseFloat(v) || 0), four = (c, k) => ['Top', 'Right', 'Bottom', 'Left'].map((s) => n0(c[k + s])).join(' ');
      const walk = (e, n) => { if (out.length > 260 || n > 22 || /^(SCRIPT|STYLE|SVG|NOSCRIPT)$/i.test(e.tagName)) return; const c = getComputedStyle(e), b = e.getBoundingClientRect(); if (c.display === 'none') return;
        const kin = [...(e.parentElement?.children || [])].filter((k) => k.tagName === e.tagName && k.classList[0] === e.classList[0]); if (kin.indexOf(e) > 2) return;
        out.push(' '.repeat(n) + e.tagName.toLowerCase() + (e.id ? '#' + e.id.replace(/\\d+/g, '0') : '') + [...e.classList].slice(0, 6).map((k) => '.' + k.replace(/\\d{3,}/g, '0')).join('') + ' @' + [b.left, b.top + scrollY, b.width, b.height].map(Math.round).join(',') + ' ' + c.display + ' ' + c.position + (c.float !== 'none' ? ' float ' + c.float : '') + ' m ' + four(c, 'margin') + ' p ' + four(c, 'padding') + (/url/.test(c.backgroundImage) ? ' picture' : '') + (n0(c.borderTopWidth) ? ' border' : '') + ' ' + e.textContent.trim().length);
        for (const k of e.children) walk(k, n + 1); };
      const m = document.querySelector('#wrapper') || document.body; walk(m, 0); return location.pathname.replace(/\\d+/g, '0') + ' ' + innerWidth + '\\n' + out.join('\\n'); })()
    """
    /// What a course's own "Notifications" button is, and what a touch of it brings: elements and classes, never words. Nothing in it is changed.
    private static let knob = """
    const say = (e) => { const b = e.getBoundingClientRect(), c = getComputedStyle(e); return e.tagName.toLowerCase() + (e.id ? '#' + e.id.replace(/\\d+/g, '0') : '') + [...e.classList].map((k) => '.' + k.replace(/\\d{3,}/g, '0')).join('') + ' [' + [...e.attributes].map((a) => a.name).join(' ') + ']' + (e.getAttribute('href') ? ' ->' + e.getAttribute('href').replace(/\\d+/g, '0').slice(0, 90) : '') + ' @' + [b.left, b.top, b.width, b.height].map(Math.round).join(',') + ' ' + c.display + ' ' + c.position + ' ' + c.visibility + ' o' + c.opacity + ' z' + c.zIndex; };
    const all = [...document.querySelectorAll('.notification-settings')]; if (!all.length) return 'none';
    const way = []; for (let e = all[0]; e && e !== document.body; e = e.parentElement) way.push(say(e));
    const press = async () => { const out = new Set(), t0 = performance.now(); let threw = '';
      const mo = new MutationObserver((l) => { for (const m of l) { if (m.type === 'attributes') out.add('changed ' + m.attributeName + ' ' + say(m.target)); for (const n of m.addedNodes) if (n.nodeType === 1 && !/^(SCRIPT|STYLE|LINK)$/.test(n.tagName)) { out.add('added in ' + (m.target.id || m.target.className) + ': ' + say(n)); for (const k of [...n.querySelectorAll('*')].slice(0, 30)) out.add('  ' + say(k)); } } });
      const err = (e) => { threw += ' ' + String(e.message || e.reason).slice(0, 200); }; window.addEventListener('error', err); window.addEventListener('unhandledrejection', err);
      mo.observe(document.documentElement, { subtree: true, childList: true, attributes: true, attributeFilter: ['class', 'style', 'hidden', 'aria-hidden', 'open'] });
      all[0].click(); await new Promise((r) => setTimeout(r, 4000)); mo.disconnect(); window.removeEventListener('error', err); window.removeEventListener('unhandledrejection', err);
      return 'threw' + threw + '\\nasked ' + performance.getEntriesByType('resource').filter((e) => e.startTime >= t0).map((e) => new URL(e.name).pathname.replace(/\\d+/g, '0')).slice(0, 12).join(' ') + '\\n' + [...out].slice(0, 90).join('\\n'); };
    const code = Object.values(window.jQuery?._data?.(all[0], 'events') || window.jQuery?.(all[0]).data('events') || {}).flatMap((l) => [...l]).map((h) => String(h.handler).slice(0, 1500)).join('\\n~\\n');
    const a = await press(), html = document.documentElement; html.setAttribute('data-nexus-menu', ''); const b = await press();
    return way.join('\\n') + '\\nHANDLER ' + code + '\\nHIDDEN ' + a + '\\nSHOWN ' + b;
    """
    /// Pages already kept say where a discussion, something handed in and a rubric are.
    private static func talked(_ m: MobileModel, _ more: Bool) -> [String: Any] {
        guard let f = m.pages.shelf?.folder else { return ["topics": [String](), "works": [String](), "rubrics": [String](), "more": more, "user": m.book.current?.school?.userId ?? ""] }
        var topics: [String] = [], works: [String] = [], rubrics: [String] = []
        for u in (try? FileManager.default.contentsOfDirectory(at: f, includingPropertiesForKeys: nil)) ?? [] {
            guard let d = try? Data(contentsOf: u) else { continue }
            if let k = try? JSONDecoder().decode(PageShelf.Kept<MaterialPage>.self, from: d) { topics += k.page.items.filter { $0.kind == "discussion" }.map(\.url) }
            if let g = try? JSONDecoder().decode(PageShelf.Kept<GradePage>.self, from: d), let c = g.page.course {
                let all = c.periods.flatMap { $0.items + $0.categories.flatMap(\.items) }
                rubrics += all.filter { $0.rubric == true }.compactMap(\.assignmentId); works += all.filter { $0.handedIn == true }.compactMap(\.assignmentId)
            }
        }
        return ["topics": Array(Set(topics).sorted().prefix(4)), "works": Array(Set(works).sorted().suffix(4)), "rubrics": Array(Set(rubrics).sorted().suffix(3)), "more": more, "user": m.book.current?.school?.userId ?? ""]
    }
    /// `nexus://shapes/see-topic-0`, `see-rubric-1`, `see-work-2`: Nexus's own screen of one the school really has, found among the pages already kept.
    static func see(_ path: String, _ m: MobileModel) {
        let p = path.split(separator: "-").map(String.init); guard p.count == 3, let n = Int(p[2]) else { return }
        let all = talked(m, false)[["topic": "topics", "rubric": "rubrics", "work": "works"][p[1]] ?? ""] as? [String] ?? []; guard all.indices.contains(n) else { return }
        if p[1] == "topic" { m.visit = .talk(DiscussionPlace(url: all[n], title: "")) } else if let a = m.data.assignments.first(where: { $0.schoologyID == all[n] && $0.deletedAt == nil }) { m.visit = .work(.assignment(a.id)) }
    }
    /// Messages, notifications, a discussion, what was handed in and a rubric: how they are built. The first thread is one that has been read.
    private static let talk = """
    const plain = (t) => t.replace(/\\d{3,}/g, '0'), attrs = (e) => e.tagName.toLowerCase() + ' ' + [...e.attributes].map((a) => a.name + '=' + plain(a.value).slice(0, 160)).join(' ');
    const show = async (p, part) => { try { const g = await get(p); let d, extra = ''; if (/json/.test(g.type) || /^\\s*\\{/.test(g.text)) { let j = {}; try { j = JSON.parse(g.text); } catch {} extra = ' json ' + Object.keys(j).join(','); d = parse(Object.values(j).filter((v) => typeof v === 'string').sort((a, b) => b.length - a.length)[0] || ''); } else d = parse(g.text);
      out.push('=== ' + plain(p) + ' ' + g.status + ' -> ' + path(g.url) + ' ' + g.type + extra + ' ' + g.text.length + '\\n' + shape(part && d.querySelector(part) || d.querySelector('#main-content-wrapper, #main, #content-wrapper') || d.body)); return [d, g.text]; } catch (e) { out.push('=== ' + p + ' ' + e); return [parse(''), '']; } };
    if (more) {
      const [sent] = await show('/messages/sent'); const mine = sent.querySelector('a[href*="/messages/view/"]'); if (mine) await show(mine.getAttribute('href'));
      for (const w of rubrics) { const { text: t } = await get('/assignment/' + w + '/info'); for (const m of [...t.matchAll(/(rubricGrade|rubric_grade|s_grades_rubric|criteria_id|criterion|gradesRubric|"rubric)[^<]{0,700}/g)].slice(0, 8)) out.push('data ' + plain(m[0]).slice(0, 700)); }
      for (const w of works.slice(0, 2)) { const [d] = await show('/assignment/' + w + '/dropbox/view/' + user + '?revision=1'); }
      await show('/resources'); await show('/groups'); await show('/search/user?s=a');
      return out.join('\\n\\n');
    }
    const [box] = await show('/messages');
    const read = [...box.querySelectorAll('a[href*="/messages/view/"]')].find((a) => !/unread/.test(a.closest('tr')?.className || '')); if (read) await show(read.getAttribute('href'));
    await show('/home/notifications'); await show('/home/notifications?filter=all'); await show('/home/recent-activity');
    for (const p of ['/home/feed?page=0', '/home/upcoming_ajax', '/home/overdue_ajax', '/home/upcoming_submissions_ajax', '/home/overdue_submissions_ajax']) await show(p);
    for (const t of topics.slice(0, 3)) await show(new URL(t).pathname);
    for (const w of works.slice(0, 3)) { const [d] = await show('/assignment/' + w + '/info'); for (const a of [...d.querySelectorAll('#dropbox-revisions a[href], a.dropbox-view-link[href]')].slice(0, 2)) { out.push('link ' + attrs(a)); } }
    for (const w of rubrics.slice(0, 2)) { const [d, t] = await show('/assignment/' + w + '/info'); for (const e of [...d.querySelectorAll('[class*="rubric"], [id*="rubric"], [href*="rubric"], [data-rubric-id]')].slice(0, 12)) out.push('rubric ' + attrs(e));
      for (const m of [...t.matchAll(/.{0,300}rubric.{0,500}/gi)].slice(0, 6)) out.push('code ' + plain(m[0]).slice(0, 800)); }
    return out.join('\\n\\n');
    """
    private static let tools = """
    const parse = (t) => new DOMParser().parseFromString(t, 'text/html'), path = (u) => { try { const x = new URL(u, location.href); return (x.origin === location.origin ? '' : x.host) + x.pathname.replace(/\\d+/g, '0') + (x.search ? '?' + [...x.searchParams.keys()].join('&') : ''); } catch { return 'bad'; } };
    const words = (e) => /^(TH|LABEL|LEGEND)$/.test(e.tagName) || !!e.closest('#sidebar-left, #header nav, .tabs, thead');
    const shape = (root) => { const out = [], walk = (el, n) => {
      if (out.length > 420 || n > 26 || /^(SCRIPT|STYLE|SVG|HEAD|NOSCRIPT)$/i.test(el.tagName)) return;
      const size = el.textContent.replace(/\\s+/g, ' ').trim(), kin = [...el.parentElement?.children || []], same = kin.filter((k) => k.tagName === el.tagName && k.className === el.className).indexOf(el); if (same > 3) return;
      const data = [...el.attributes].filter((x) => /^data-|^role$|^aria-(label|expanded)$|^type$/.test(x.name)).map((x) => x.name + (x.value.length < 24 && !/\\d{3}/.test(x.value) && x.name !== 'aria-label' ? '=' + x.value : '')).slice(0, 6).join(' ');
      out.push(' '.repeat(n) + el.tagName.toLowerCase() + (el.id ? '#' + el.id.replace(/\\d+/g, '0') : '') + [...el.classList].map((c) => '.' + c.replace(/\\d{3,}/g, '0')).join('') + (data ? ' [' + data + ']' : '') + (el.getAttribute('href') ? ' ->' + path(el.getAttribute('href')) : '') + (el.getAttribute('src') ? ' src' : '') + ' ' + size.length + (words(el) && !el.children.length && size.length < 40 ? ' "' + size.replace(/\\d/g, '0') + '"' : ''));
      for (const c of el.children) walk(c, n + 1); }; if (root) walk(root, 0); return out.join('\\n'); };
    const never = /logout|login|launch|submit|delete|remove|leave|join|start|attempt|preview|edit|create|notifications|\\/messages\\/new|download|\\/assessments?\\/|external|popup\\/add|like/i;
    const get = async (p) => { await new Promise((r) => setTimeout(r, 250)); const r = await fetch(p, { credentials: 'same-origin', signal: AbortSignal.timeout(20000) }); return { status: r.status, url: r.url, type: r.headers.get('content-type') || '', text: await r.text() }; };
    const out = [], seen = new Set(), found = new Map();
    const look = async (p, part) => {
      const key = path(p); if (seen.has(p) || never.test(new URL(p, location.href).pathname) || out.length > 60) return null; seen.add(p);
      try { const g = await get(p); let d = null, extra = '';
        if (/json/.test(g.type)) { let j = JSON.parse(g.text); extra = ' json ' + Object.keys(j).join(','); d = parse(typeof j.output === 'string' ? j.output : ''); } else d = parse(g.text);
        out.push('=== ' + key + ' ' + g.status + ' ' + path(g.url) + ' ' + g.type + extra + ' ' + g.text.length + '\\n' + shape(part ? d.querySelector(part) || d.body : d.querySelector('#main-content-wrapper, #main, #content-wrapper') || d.body)); return d;
      } catch (e) { out.push('=== ' + key + ' ' + e); return null; } };
    """
    private static let script = """
    out.push('=== header here\\n' + shape(document.querySelector('#header')));
    for (const [n, id] of courses.entries()) {
      const d = await look('/course/' + id + '/materials'); if (!d) continue;
      out.push('--- side\\n' + shape(d.querySelector('#sidebar-left')));
      if (n > 1) continue;
      for (const a of d.querySelectorAll('#sidebar-left a[href^="/course/"]')) await look(a.getAttribute('href'));
    }
    for (const id of courses.slice(0, 3)) { const d = parse((await get('/course/' + id + '/materials')).text), folders = [...d.querySelectorAll('.material-row-folder .folder-title a[href], .folder-title a[href]')].slice(0, 3);
      for (const f of folders) { const x = parse((await get(f.getAttribute('href'))).text); const rows = [...x.querySelectorAll('#folder-contents-table > tbody > tr')];
        for (const r of rows) { const kind = r.className.replace(/\\d+/g, '0').replace(/\\b(odd|even|first|last)\\b/g, '').trim(); if (found.has(kind)) continue; found.set(kind, 1); out.push('--- row ' + kind + '\\n' + shape(r));
          const a = r.querySelector('.item-title a[href], .document-body-title a[href], .folder-title a[href]'); if (a && !a.getAttribute('href').startsWith('http')) await look(a.getAttribute('href')); }
        for (const e of x.querySelectorAll('.folder-expander, [href*="/materials?f="]')) { out.push('--- nested\\n' + shape(e.closest('tr') || e)); break; } } }
    for (const p of ['/courses', '/groups', '/messages', '/calendar', '/resources', '/grades/grades', '/user/' + user, '/user/' + user + '/info', '/home/recent-activity', '/home']) await look(p);
    return out.join('\\n\\n');
    """
}
#endif
