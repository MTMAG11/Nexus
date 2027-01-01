#!/usr/bin/env python3
"""Runs Mobile's page reader (Shared/School/Readers/reader.js with the extension's own readers) on invented pages in headless Chrome. Seconds, no phone.
Usage: python3 -I NexusMobile/scripts/reader-check.py"""
import json, os, subprocess, tempfile, html, sys
R = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..')) + '/'
pages = json.load(open(R + 'NexusMobile/lab/pages.json')); report = pages['grades']; pages = pages['pages']
bad = []
def check(name, ok, detail=''):
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> %s' % (detail,))); bad.append(name) if not ok else None
def read(report, script='reader.js', **args):
    src = lambda n: open(R + 'NexusExtension/src/' + n).read()
    libs = ''.join('<script>%s</script>' % src(n) for n in ['core/util.js', 'core/grades.js', 'core/gpa.js', 'core/gradebook.js', 'core/report.js', 'core/scope.js', 'core/assignments.js', 'parser.js', 'scanner.js', 'shared.js']) + '<script>%s</script>' % open(R + 'Shared/School/Readers/course.js').read()
    esc = lambda t: t.replace('</', '<\\/')
    args = {'origin': 'https://lab.schoology.com', 'mode': 'full', 'wantsGrades': True, **args}
    page = ('<html><body><script>window.siteNavigationUiProps = {"props":{"user":{"uid":4242}}};</script>' + libs + '<pre id=o></pre><script>const P=' + esc(json.dumps({**pages, '/grades/grades': report})) + ',asked=[];'
            'window.fetch=async(u)=>{u=new URL(u);asked.push(u.pathname);const t=P[u.pathname+u.search]||P[u.pathname];return{status:t?200:404,url:u.href,headers:{get:()=>t&&t[0]==="{"?"application/json":"text/html"},text:async()=>t||""}};'
            '(async(args)=>{' + esc(open(R + 'Shared/School/Readers/' + script).read()) + '})(' + json.dumps(args) + ').then(r=>o.textContent=JSON.stringify({asked,...JSON.parse(r)}),e=>o.textContent=JSON.stringify({error:String(e.stack)}))</script></body></html>')
    d = tempfile.mkdtemp(); open(d + '/a.html', 'w').write(page)
    chrome = os.environ.get('CHROME', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
    t = subprocess.run([chrome, '--headless=new', '--virtual-time-budget=120000', '--user-data-dir=' + d + '/p', '--dump-dom', 'file://' + d + '/a.html'], capture_output=True, text=True, timeout=60).stdout
    t = t[t.index('<pre id="o">') + 12:]; o = json.loads(html.unescape(t[:t.index('</pre>')]))
    if 'error' in o: sys.exit(o['error'])
    return o
sys.path.insert(0, R + 'NexusMobile/lab'); import course
def one(kind, path, html_, js=False):
    """One page, as page.js reads it."""
    pages[path] = '<script>window.siteNavigationUiProps = {"props":{"user":{"uid":4242}}};</script>' + html_ if not js else json.dumps({'output': html_}); pages['/home'] = '<script>window.siteNavigationUiProps = {"props":{"user":{"uid":4242}}};</script>'
    return read('', script='page.js', kind=kind, url='https://lab.schoology.com' + path, preview='', user='4242')
work = lambda o: {i['title']: i for i in o['payload']['assignments']}

o = read(report)
check('a course is found by its number', o['grades'].get('7100', {}).get('pct') == 95.39, o['grades'])
# Real reports number most courses differently from the course list (seen on a real phone, 2026-12-24: grades missing, graded work called late).
other = report.replace('data-id="7100"', 'data-id="99100"').replace('data-parent-id="7100"', 'data-parent-id="99100"').replace('/course/7100"', '/course/99100"')
named = other.replace('World History: Section 1', 'World History: HIST1-S1-A').replace('/assignment/8002"', '/assignment/8000003"')
o = read(named)
check('numbered differently, it is found by its name and section', o['grades'].get('7100', {}).get('pct') == 95.39, o['grades'])
check('work takes its score from the report', work(o)['Unit test'].get('grade') == '50 / 50', work(o)['Unit test'].get('grade'))
check('a course that could be anyone\'s is left out', '7100' not in read(other)['grades'])
check('grades not wanted, the report is not asked for', '/grades/grades' not in read(named, wantsGrades=False)['asked'])
soon = read(named, mode='discover')
check('what is coming up comes from calendars, without a walk through folders', not [a for a in soon['asked'] if a.endswith('/materials')] and soon['payload']['assignments'], soon['asked'])
import time; now = time.time() * 1000
o = read(named, known={i['schoologyId']: {'schoologyId': i['schoologyId'], 'checkedAt': now, 'due': i.get('due', '')} for i in work(o).values()})
check('pages read a moment ago are not asked for again', not [a for a in o['asked'] if a.startswith('/assignment/')], o['asked'])
# What people wrote (0.8.0).
C = '/course/7100/materials/discussion/view/'
d = one('discussion', C + '61001', course.TALK)
check('a discussion: the question, who asked and its link', d['found'] and d['title'] == 'Which river mattered most?' and 'Use one source' in d['text'] and 'Dana Okafor' in d['who'] and d['links'][0]['url'] == 'https://example.org/rivers', d)
check('every post stands under what it answers', [(p['who'], p['depth'], p['admin'], p['isNew']) for p in d['posts']] == [('Ari Invented', 0, False, False), ('Dana Okafor', 1, True, False), ('Ari Invented', 2, False, True)], d['posts'])
check('a time is said once', d['posts'][0]['when'] == 'Mon Dec 14, 2026 at 8:10 pm', d['posts'][0]['when'])
check('posts hidden until one has posted are said to be', one('discussion', C + '61002', course.SHUT)['hidden'] is True and d['hidden'] is False)
h = one('submission', '/assignment/1/dropbox/view/2', course.HANDED)
check('feedback on work handed in, without Schoology\'s own notes', [(i['who'], i['admin']) for i in h['items']] == [('Dana Okafor', True)] and h['status'] == 'On Time', h)
a = one('assignment', '/assignment/8000002', course.assigned(pages['/assignment/8000002']))
check('a rubric\'s levels', [(c['title'], len(c['levels'])) for c in a['criteria']] == [('Evidence', 3), ('Writing', 2)] and a['criteria'][0]['levels'][1] == {'title': '6', 'about': 'One source'}, a['criteria'])
check('comments under an assignment, and no score with them', a['talk'][0]['text'] == 'Is page 20 included?' and a['comments'] == 1 and '18' not in json.dumps(a['talk']) and 'private comment' not in json.dumps(a), a)
check('a piece handed in is named with its words apart', one('assignment', '/assignment/8000009', '<div class="info-container"></div><div id="dropbox-revisions"><ul><li><a class="dropbox-view-link" href="/x?revision=2"><span>Assignment submitted</span><span>1 item · <b>On time</b></span></a></li></ul></div>')['mine'][0]['title'] == '1 item · On time')
check('an assignment without them has none', one('assignment', '/assignment/8000001', pages['/assignment/8000001'])['criteria'] == [])
n = one('notifications', '/home/notifications', course.NOTIF)
check('a notification: what, when and where to', n['items'] and n['items'][0]['url'].endswith('/assignment/8000001') and n['items'][0]['when'].startswith('Dec 14') and 'Dec 14' not in n['items'][0]['text'] and n['items'][0]['day'].startswith('Monday'), n['items'][:1])
check('notifications that come as a part of a page', len(one('notifications', '/home/notifications2', course.NOTIF, True)['items']) == len(n['items']))
check('a notification apart: the thing, its course and what happened', n['items'][0]['title'] and 'long name' in n['items'][0]['place'] and n['items'][0]['course'] == '7100' and n['items'][0]['verb'] == 'posted', n['items'][:1])
f = one('feed', '/home/feed', course.feed(0) + course.FEED[1], True); u = [i for i in f['items'] if i['comments']][0]
check('a post has its comments and the way to the rest of it', u['talk'][0]['text'] == 'Which Friday?' and u['comments'] == 2 and u['whole'].endswith('/show_more/abc'), u)
w = one('whole', '/update_post/902/show_more/abc', course.answer('/update_post/902/show_more/abc', {}, {})[12:-16], True); check('all of a cut post', w['found'], w)
m = one('messages', '/messages', course.letters('alice'))
check('messages, and which are new', [(i['who'], i['title'], i['when'], i['isNew']) for i in m['items']] == [('Dana Okafor', 'Your map project', 'Dec 15', True), ('Sam Invented', 'Notes from Tuesday', 'Dec 8', False)], m['items'])
e = one('messages', '/messages', course.letters('bob')); check('an empty box is empty, not unreadable', e['found'] and not e['items'] and not e['unread'], e)
print('RESULT: %d failures' % len(bad)); sys.exit(1 if bad else 0)
