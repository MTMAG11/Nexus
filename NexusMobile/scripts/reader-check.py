#!/usr/bin/env python3
"""Runs Mobile's page reader (App/Readers/reader.js with the extension's own readers) on invented pages in headless Chrome. Seconds, no phone.
Usage: python3 -I NexusMobile/scripts/reader-check.py"""
import json, os, subprocess, tempfile, html, sys
R = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..')) + '/'
pages = json.load(open(R + 'NexusMobile/lab/pages.json')); report = pages['grades']; pages = pages['pages']
bad = []
def check(name, ok, detail=''):
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> %s' % (detail,))); bad.append(name) if not ok else None
def read(report, **args):
    src = lambda n: open(R + 'NexusExtension/src/' + n).read()
    libs = ''.join('<script>%s</script>' % src(n) for n in ['core/util.js', 'core/grades.js', 'core/gpa.js', 'core/gradebook.js', 'core/report.js', 'core/scope.js', 'core/assignments.js', 'parser.js', 'scanner.js', 'shared.js']) + '<script>%s</script>' % open(R + 'NexusMobile/App/Readers/course.js').read()
    esc = lambda t: t.replace('</', '<\\/')
    args = {'origin': 'https://lab.schoology.com', 'mode': 'full', 'wantsGrades': True, **args}
    page = ('<html><body><script>window.siteNavigationUiProps = {"props":{"user":{"uid":4242}}};</script>' + libs + '<pre id=o></pre><script>const P=' + esc(json.dumps({**pages, '/grades/grades': report})) + ',asked=[];'
            'window.fetch=async(u)=>{u=new URL(u);asked.push(u.pathname);const t=P[u.pathname+u.search]||P[u.pathname];return{status:t?200:404,url:u.href,text:async()=>t||""}};'
            '(async(args)=>{' + esc(open(R + 'NexusMobile/App/Readers/reader.js').read()) + '})(' + json.dumps(args) + ').then(r=>o.textContent=JSON.stringify({asked,...JSON.parse(r)}),e=>o.textContent=JSON.stringify({error:String(e.stack)}))</script></body></html>')
    d = tempfile.mkdtemp(); open(d + '/a.html', 'w').write(page)
    chrome = os.environ.get('CHROME', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
    t = subprocess.run([chrome, '--headless=new', '--virtual-time-budget=120000', '--user-data-dir=' + d + '/p', '--dump-dom', 'file://' + d + '/a.html'], capture_output=True, text=True, timeout=60).stdout
    t = t[t.index('<pre id="o">') + 12:]; o = json.loads(html.unescape(t[:t.index('</pre>')]))
    if 'error' in o: sys.exit(o['error'])
    return o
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
print('RESULT: %d failures' % len(bad)); sys.exit(1 if bad else 0)
