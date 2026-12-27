"""The parts of an invented course that only Nexus Mobile's course page asks for, built the way real ones were found to be on 2026-12-27."""
import re
FOLDER = '<tr class="material-row-folder dr even" id="f-%s"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><div class="materials-folder item-info"><span class="inline-icon folder-icon folder-color-%s"><span class="visually-hidden">Folder</span></span><div class="folder-title"><a href="/course/7100/materials?f=%s">%s</a></div>%s</div></div></td></tr>'
ROW = '<tr class="dr type-%s odd" id="n-%s"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><span class="item-icon"><span class="visually-hidden">%s</span></span><div class="item-info">%s</div></div></td></tr>'
def titled(i, kind, title, url, body='', sub=''): return ROW % (kind, i, kind, f'<div class="item-title"><a href="{url}">{title}</a></div>' + (f'<div class="item-body"><p>{body}</p></div>' if body else '') + (f'<div class="item-subtitle"><span class="small gray">{sub}</span></div>' if sub else ''))
def document(i, cls, title, url, icon): return ROW % ('document', i, 'document', f'<span class="inline-icon {icon}"></span><div class="item-title"></div><div class="item-body"><span class="document-body-title"><div class="attachments"><div class="{cls}"><a class="gen-post-link" href="{url}">{title}</a></div></div></span></div>')
FRONT = (FOLDER % ('510', 'orange', '510', 'Unit 2: Rivers', '<div class="folder-description">Everything for the river project</div>')
    + document('611', 'attachments-file', 'River notes.pdf', '/attachment/5503/source/rivers.pdf', 'pdf-icon')
    + document('612', 'attachments-link', 'Interactive map', '/course/7100/materials/link/view/612', 'link-icon')
    + titled('613', 'page', 'How to cite sources', '/page/613') + titled('614', 'external-tool', 'Vocabulary practice', '/course/7100/external_tool/614/launch')
    + ROW % ('mystery', '615', 'something new', '<b>Something Schoology added last week</b>'))
DEEP = {'510': FOLDER % ('511', 'purple', '511', 'Primary sources', '') + titled('616', 'media-album', 'Field trip photos', '/album/616'),
        '511': FOLDER % ('512', '', '512', 'Letters', '') + document('617', 'attachments-file', 'Letter from 1874.pdf', '/attachment/5504/source/letter.pdf', 'pdf-icon'), '512': titled('618', 'page', 'Reading a letter', '/page/618', 'Look at who wrote it, and to whom...')}
# Seen on a phone on 2026-12-27: both buttons hang from the right edge, over the end of the course's name.
TOP = ('<div id="center-top" style="position:relative;padding:15px 0"><h1 class="page-title" style="width:240px;margin:0"><a href="/course/7100">World History: Section 1 with a long name</a></h1><div class="content-top"><div class="content-top-wrapper"><p class="school-name" style="margin:0"><a href="/school/1">Alder High School</a></p>'
    '<div class="realm-top-right" style="position:absolute;top:15px;right:-20px;width:132px"><div class="notification-settings-wrapper" style="float:right"><a class="link-btn notification-settings" href="/course/7100/notification_settings" style="border:1px solid #999;padding:5px 10px" onclick="document.getElementById(\'told\').hidden=false;return false"><span></span>Notifications</a><p id="told" hidden>Mail about this course</p></div>'
    '<div id="taught-courses-switcher" style="float:right"><a role="button" href="#" style="display:block;width:50px;height:26px;background:#ddd">Change course</a></div></div></div></div></div>')
MENU = ('<div id="wrapper"><div id="container"><div id="sidebar-left" style="float:left;width:220px"><nav id="left-nav"><div id="menu-s-main"><ul class="menu">' + ''.join(f'<li><div class="link-wrapper"><a role="tab" class="menu-7100 course-{k}-left-menu" href="{h}">{t}</a></div></li>' for k, h, t in (
    ('materials', '/course/7100/materials', 'Materials<span class="visually-hidden">selected</span>'), ('updates', '/course/7100/updates', 'Updates<span id="updates-count">3</span>'), ('student-grade', '/course/7100/student_grades', 'Grades'),
    ('student-competency', '/course/7100/student_mastery', 'Mastery'), ('member', '/course/7100/members', 'Members'))) + '</ul></div><div id="menu-s-apps"><div id="menu-s-apps-list"><div class="app-link-wrapper"><a class="app-link" href="/apps/77/run/course/7100"><span class="app-title">Drawing Board</span></a></div></div></div></nav></div>' + TOP)
def materials(page, folder):
    if folder is None: page = page.replace('</tbody>', FRONT + '</tbody>', 1).replace('<div id="main-inner">', MENU + '<div id="main-inner">')
    return page
def table(rows): return f'<html><body>{MENU}<div id="main-inner"><table id="folder-contents-table"><tbody>{rows}</tbody></table></div></body></html>'
def post(i, who, text, at, extra=''): return f'<li id="edge-assoc-{i}" timestamp="{at}"><div class="edge-item"><div class="edge-main-wrapper"><span class="edge-sentence"><div class="update-sentence-inner"><a href="/user/{i}">{who}</a> <span class="update-body s-rte"><p>{text}</p></span></div></span><div class="edge-footer"><div class="created"><span class="small gray edge-time">earlier</span></div></div>{extra}</div></div></li>'
FEED = [post(901, 'Dana Okafor', 'Bring your river map on Monday.</p><p>We will start with the tributaries.', 1797500000, '<div class="attachments"><a href="/attachment/5505/source/checklist.pdf">Checklist.pdf</a></div>')
    + post(902, 'Dana Okafor', 'The unit test moves to Friday. ' + 'Please read the whole chapter before then. ' * 14, 1797400000, '<div class="s-comments-count">2 comments</div>'), post(903, 'Dana Okafor', 'Welcome to World History.</p><p>Use the <a href="/link?path=https%3A%2F%2Fexample.org%2Fatlas">Old atlas</a>.</p><p><img class="sgy-upload" src="/system/files/legend.png">', 1787000000)]
def feed(n): return '<div class="item-list"><ul class="s-edge-feed">' + FEED[n] + ('<li class="s-edge-feed-more-link"><a href="/course/7100/feed?page=1">More</a></li>' if n == 0 else '') + '</ul></div>'
def members():
    row = lambda i, n, a: f'<tr id="{i}" class="{"enrollment-admin" if a else "odd"}"><td class="user-name"><a href="/user/{i}"><b>{n}</b></a>{"<span class=admin-icon></span>" if a else ""}</td><td><ul><li class="enrollment-message"><a href="/course/7100/message_user/{i}">Message</a></li></ul></td></tr>'
    return f'<html><body>{MENU}<div id="main-inner"><div id="roster-wrapper"><div class="enrollment-user-list"><table>' + row(21, 'Dana Okafor', 1) + row(22, 'Ari Invented', 0) + row(23, 'Sam Invented', 0) + '</table></div></div></div></body></html>'
def grades(report):
    """One course's own report: as the whole one, and with what the teacher wrote."""
    n = [0]
    def told(m): n[0] += 1; return m.group(0).replace('</tr>', '<td class="comment-column"><span class="comment">' + ('Strong thesis. Next time, name two sources.' if n[0] == 1 else '<span class="visually-hidden">No comment</span>') + '</span></td></tr>')
    return re.sub(r'<tr class="report-row item-row.*?</tr>', told, report, flags=re.S)
# As the real page is built (0.7.4): every line a row of columns, the course cut to 120 points.
def told(course, what): return f'<li style="padding:10px 0"><div class="notif-wrapper"><div class="left"><span class="notify-icon" style="float:left;width:16px;height:18px"></span><span class="edge-sentence" style="display:flex;padding-left:6px"><a href="/course/7100" style="display:block;width:120px;flex:none;overflow:hidden;white-space:nowrap;text-overflow:ellipsis">{course}</a> posted <span class="added-item" style="display:block"><a href="/assignment/8000001">{what}</a></span> <span class="edge-time" style="display:flex;margin-left:4px">Dec 14 at 11:54 am</span></span></div></div></li>'
NOTIF = ('<div id="wrapper"><div id="container"><div id="main-content-wrapper"><div id="center-wrapper"><div id="center-inner"><div id="center-top" style="padding:15px 0"><h1 class="page-title">Notifications</h1></div><div id="content-wrapper"><div class="notif-page-wrapper"><div id="center"><div id="main"><div id="main-inner"><div id="notif-filter-page-wrapper" style="position:absolute;top:17px;left:150px"><a href="#">All Notifications</a></div><div class="item-list" style="float:left;margin-top:15px"><ul class="s-notifications-mini" style="list-style:none;padding:0"><li class="notif-date-header">Monday, December 14, 2026</li>'
    + told('World History: Section 1 with a long name', 'Chapter 4 reading and two questions about the rivers') + '</ul></div></div></div></div></div></div></div></div></div></div></div>')
def answer(path, query, D):
    if path == '/home/notifications': return '<html><head><title>Notifications | Schoology</title></head><body>' + NOTIF + '</body></html>'
    f = (query.get('f') or [None])[0]
    if path == '/course/7100/materials' and f in DEEP: return table(DEEP[f])
    if path == '/course/7100/feed': return feed(min(int((query.get('page') or ['0'])[0]), 1))
    if path == '/course/7100/members': return members()
    if path == '/course/7100/student_grades': return grades(D['grades'])
    if path == '/course/7100/materials/link/view/612': return '<html><body><div id="main-inner"><iframe src="https://example.org/rivers"></iframe></div></body></html>'
    for p, t in (('/assignment/1/dropbox/', 'Hand in'), ('/page/', 'A page'), ('/album/', 'An album'), ('/course/7100/student_mastery', 'Mastery'), ('/apps/77/', 'Drawing Board'), ('/course/7100/updates', 'Updates'), ('/course/7100/external_tool/', 'Vocabulary practice'), ('/course/7100/message_user', 'New message'), ('/user/2', 'A person'),
                 ('/groups', 'Groups'), ('/resources', 'Resources'), ('/calendar', 'Calendar')):
        if path.startswith(p): return f'<html><head><title>{t} | Schoology</title></head><body>{MENU}<div id="main-inner" style="min-width:980px"><h1>{t}</h1></div></div></body></html>'
