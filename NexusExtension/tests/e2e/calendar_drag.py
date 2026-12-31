#!/usr/bin/env python3
"""Drags on the calendar with a real pointer in real Chrome: move, resize, over midnight, Escape, drawing, a repeat, deadlines at their time.

Needs: macOS and Google Chrome. A temporary profile and synthetic events only; nothing is served and no account is used.
Usage: tests/e2e/calendar_drag.py <extension-folder> <screenshot-folder>
"""
import sys, os, json, time, tempfile
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
EXT, OUT = os.path.abspath(sys.argv[1]), sys.argv[2]
os.makedirs(OUT, exist_ok=True)
results = []
def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)
HOUR = 48
c = CDP(tempfile.mkdtemp()); c.vouch = True
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(1.5)
    url = 'chrome-extension://%s/src/app/app.html#calendar' % ext
    s = c.attach(c.send('Target.createTarget', {'url': url})['targetId']); c.send('Page.enable', session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': 1360, 'height': 900, 'deviceScaleFactor': 1, 'mobile': False}, s); time.sleep(1)
    ev = lambda x: c.ev(s, x)
    js = lambda x: json.loads(ev('JSON.stringify(%s)' % x) or 'null')
    ask = lambda m: json.loads(ev('chrome.runtime.sendMessage(%s).then(r=>JSON.stringify(r===undefined?null:r))' % json.dumps(m)))
    scope = 'test.schoology.com|12345'
    day = '2027-03-10'        # a Wednesday; the clocks change on the 14th in Los Angeles
    items = {'9001': {'schoologyId': '9001', 'title': 'Cell lab', 'courseId': '101', 'courseName': 'AP Biology', 'due': day + 'T14:00', 'url': 'https://test.schoology.com/assignment/9001', 'seenAt': 1},
             '9002': {'schoologyId': '9002', 'title': 'Essay', 'courseId': '101', 'courseName': 'AP Biology', 'due': day + 'T23:59', 'url': 'https://test.schoology.com/assignment/9002', 'seenAt': 1}}
    for i in range(4): items['91%d' % i] = dict(items['9001'], schoologyId='91%d' % i, title='Same minute %d' % i, due='2027-03-13T15:00')
    ev('chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'nx:settings': {'onboarded': True}, 'nx:scope': scope, 'origin': 'https://test.schoology.com', 'courses': [{'id': '101', 'name': 'AP Biology', 'listed': True}], 'items': items}))
    def add(title, start, end, **more):
        r = ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {'title': title, 'start': start, 'end': end, 'allDay': False, 'category': 'personal', **more}}})
        assert r and r.get('ok'), r
    add('Dentist', day + 'T09:00', day + 'T10:00')
    add('Late show', '2027-03-11T22:30', '2027-03-12T00:30')
    add('Club', '2027-03-02T15:00', '2027-03-02T16:00', recurrence={'frequency': 'weekly', 'interval': 1, 'weekdays': [3, 5]})
    def events(): return [e for e in json.loads(ev("chrome.storage.local.get('nx:cal:%s').then(r=>JSON.stringify(Object.values(r['nx:cal:%s'].events)))" % (scope, scope))) if not e.get('deletedAt')]
    def one(title): return next(e for e in events() if e['title'] == title)
    def times(title): e = one(title); return (e['start'], e['end'])
    def open_week(d=day):
        ev('location.hash=%s;1' % json.dumps('calendar?' + json.dumps({'view': 'week', 'date': d}, separators=(',', ':')).replace('{', '%7B').replace('}', '%7D').replace('"', '%22')))
        c.vouched(ext); ev('location.reload();1'); time.sleep(2.5)
    def box(sel, i=0):
        ev("document.querySelectorAll(%s)[%d]?.scrollIntoView({block:'center'});1" % (json.dumps(sel), i)); time.sleep(.2)
        return js("(()=>{const e=document.querySelectorAll(%s)[%d];if(!e)return null;const r=e.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height}})()" % (json.dumps(sel), i))
    def block(title): return js("(()=>{const e=[...document.querySelectorAll('.blockev')].find(x=>x.textContent.includes(%s));if(!e)return null;e.scrollIntoView({block:'center'});const r=e.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height}})()" % json.dumps(title))
    def mouse(kind, x, y, **more): c.send('Input.dispatchMouseEvent', {'type': kind, 'x': x, 'y': y, 'button': 'left', 'buttons': 0 if kind == 'mouseReleased' else 1, 'clickCount': 1, **more}, s)
    def drag(x, y, dx, dy, escape=False):
        c.send('Input.dispatchMouseEvent', {'type': 'mouseMoved', 'x': x, 'y': y}, s); mouse('mousePressed', x, y)
        for i in range(1, 9): mouse('mouseMoved', x + dx * i / 8, y + dy * i / 8); time.sleep(.02)
        if escape:
            for t in ('keyDown', 'keyUp'): c.send('Input.dispatchKeyEvent', {'type': t, 'key': 'Escape', 'code': 'Escape', 'windowsVirtualKeyCode': 27}, s)
        mouse('mouseReleased', x + dx, y + dy); time.sleep(1)
    open_week()
    column = js("(()=>{const a=[...document.querySelectorAll('.tgcol')].map(e=>e.getBoundingClientRect().x);return a[1]-a[0]})()")
    check('the week shows seven days and the events', js("document.querySelectorAll('.tgcol').length") == 7 and block('Dentist') is not None, column)

    b = block('Dentist'); drag(b['x'] + 40, b['y'] + 30, column, HOUR * 1.5)
    check('a move keeps the grabbed place, the length and lands on the next day', times('Dentist') == ('2027-03-11T10:30', '2027-03-11T11:30'), times('Dentist'))
    b = block('Dentist'); drag(b['x'] + 40, b['y'] + 20, -column, 100, escape=True)
    check('Escape leaves everything as it was', times('Dentist') == ('2027-03-11T10:30', '2027-03-11T11:30') and not js("!!document.querySelector('.quick')"), (times('Dentist'), 'or the new event box opened'))
    b = block('Dentist'); drag(b['x'] + 40, b['y'] + b['h'] - 2, 0, HOUR)
    check('dragging the end changes only the end', times('Dentist') == ('2027-03-11T10:30', '2027-03-11T12:30'), times('Dentist'))
    b = block('Late show'); drag(b['x'] + 40, b['y'] + 20, 0, HOUR / 2)
    check('an event over midnight moves whole', times('Late show') == ('2027-03-11T23:00', '2027-03-12T01:00'), times('Late show'))

    sat = '.tgcol[data-date="2027-03-13"] .dueat'
    many = js("[...document.querySelectorAll(%s)].map(e=>e.textContent)" % json.dumps(sat))
    check('much due at one minute shares one mark in the week', len(many) == 1 and '4 due' in many[0], many)
    due = js("[...document.querySelectorAll('.tgcol[data-date=\"%s\"] .dueat')].map(e=>e.textContent)" % day)
    check('work due at a time is drawn at it; work due at the end of the day only above', len(due) == 1 and 'Cell lab' in due[0] and js("document.querySelectorAll('.tghead a.due').length") >= 1, due)
    c.shot(s, OUT + '/calendar-drag-week.png')

    ev("document.querySelector(%s).click();1" % json.dumps(sat)); time.sleep(1)
    check('and opens the day, where each has its own', js("document.querySelectorAll('.tgcol').length") == 1 and js("document.querySelectorAll('.dueat').length") == 4, js("document.querySelectorAll('.dueat').length"))
    open_week()

    b = block('Club'); drag(b['x'] + 40, b['y'] + 10, 0, HOUR)
    asked = js("!!document.querySelector('.modal.scope')")
    ev("[...document.querySelectorAll('.modal.scope button')].find(b=>b.textContent.includes('This event'))?.click();1"); time.sleep(1)
    clubs = sorted((e['start'], bool(e.get('recurrence'))) for e in events() if e['title'] == 'Club')
    check('moving a repeat asks, and changes only that one', asked and clubs == [('2027-03-02T15:00', True), ('2027-03-09T16:00', False)], clubs)

    empty = js("(()=>{const e=document.querySelector('.tgcol[data-date=\"2027-03-08\"]').getBoundingClientRect(),b=document.querySelector('.tgbody').getBoundingClientRect();return {x:e.x,y:b.y+b.height/2}})()")
    drag(empty['x'] + 50, empty['y'], 0, HOUR * 2)
    ev("(()=>{const i=document.querySelector('.quick input');i.value='Drawn';i.dispatchEvent(new Event('input',{bubbles:true}));[...document.querySelectorAll('.quick button')].find(b=>b.textContent==='Add').click()})();1"); time.sleep(1)
    drawn = times('Drawn'); length = (int(drawn[1][11:13]) * 60 + int(drawn[1][14:])) - (int(drawn[0][11:13]) * 60 + int(drawn[0][14:]))
    check('drawing on empty time makes an event that long', drawn[0][:10] == '2027-03-08' and length in (120, 135), drawn)

    # The week the clocks change in Los Angeles: the page itself is in that zone.
    c.send('Emulation.setTimezoneOverride', {'timezoneId': 'America/Los_Angeles'}, s)
    add('Hike', '2027-03-14T10:00', '2027-03-14T12:00'); open_week('2027-03-15')
    b = block('Hike')
    drag(b['x'] + 40, b['y'] + 10, 0, -HOUR)
    check('on the day the clocks change an hour on screen is an hour on the clock', times('Hike') == ('2027-03-14T09:00', '2027-03-14T11:00'), times('Hike'))
    c.send('Emulation.setTimezoneOverride', {'timezoneId': 'Asia/Kolkata'}, s); open_week('2027-03-15')
    check('nothing moved when the computer changed zone', times('Hike') == ('2027-03-14T09:00', '2027-03-14T11:00') and '9' in js("[...document.querySelectorAll('.blockev')].find(x=>x.textContent.includes('Hike')).querySelector('small').textContent"), times('Hike'))
finally:
    c.close()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
