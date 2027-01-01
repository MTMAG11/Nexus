#!/usr/bin/env python3
"""scripts/version.py on a copy of its files: what it must refuse, and that a new build reaches both apps."""
import json, os, shutil, subprocess, sys, tempfile
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.dirname(here); bad = 0
FILES = ['version.json', 'NexusExtension/manifest.json', 'NexusDesk/Config/Version.xcconfig', 'NexusMobile/Config/Version.xcconfig']
def case(name, change, want, *cmd):
    global bad
    with tempfile.TemporaryDirectory() as t:
        for f in FILES: os.makedirs(os.path.dirname(os.path.join(t, f)), exist_ok=True); shutil.copy(os.path.join(root, f), os.path.join(t, f))
        p = os.path.join(t, 'version.json'); v = json.load(open(p)); change(v); json.dump(v, open(p, 'w'))
        run = lambda *a: subprocess.run([sys.executable, '-I', here + '/version.py', *a], env=dict(os.environ, NEXUS_VERSION_ROOT=t), capture_output=True, text=True)
        for c in cmd: run(*c)
        r = run('check'); ok = want(r, t); bad += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ': ' + r.stdout))
fails = lambda w: lambda r, t: r.returncode == 1 and w in r.stdout
S = [('sync',)]
case('as it is', lambda v: None, lambda r, t: r.returncode == 0)
case('a second number for Chrome', lambda v: v['extension'].update(manifest='1.12.1'), fails('one number'), *S)
case('a new number before a public release', lambda v: (v['extension'].update(public='1.5.2'), v['milestones']['extension'].append({'version': '1.5.2'})), fails('stays 1.5.1 until the owner publishes'), *S)
case('the hold taken out while in development', lambda v: v['extension'].pop('hold'), fails('extension.hold is missing'), *S)
free = lambda v: (v['extension'].pop('hold'), v['extension'].update(stage='release'))      # as after an approved release
case('a number below the last release', lambda v: (v['extension'].update(public='1.4.3'), v['milestones']['extension'].append({'version': '1.4.3'})), fails('must be above the last release'), *S)
case('a number that goes back again', lambda v: (v['extension'].update(public='1.4.9'), v['milestones']['extension'].append({'version': '1.4.9'})), fails('milestones must rise'), *S)
case('a second restart', lambda v: (v['extension'].update(public='1.4.9'), v['milestones']['extension'].append({'version': '1.4.9', 'restart': True})), fails('restarted once'), *S)
case('the next number reaches Chrome whole', lambda v: (free(v), v['extension'].update(public='1.5.1.1'), v['milestones']['extension'].append({'version': '1.5.1.1'})), lambda r, t: r.returncode == 0 and [json.load(open(t + '/' + FILES[1]))[k] for k in ('version', 'version_name')] == ['1.5.1.1'] * 2, *S)
case('a build that goes back', lambda v: v['native'].update(build=22), fails('never reset'), *S)
case('a build nobody listed', lambda v: v['native'].update(build=99), fails('not the last one listed'), *S)
case('Mobile past the shared number', lambda v: (v['native'].update(mobile='1.6.0'), v['milestones']['mobile'].append({'version': '1.6.0'})), fails('past the native target'), *S)
case('a native release under two numbers', lambda v: v['native'].update(stage='release'), fails('one number'), *S)
case('a stale file', lambda v: (free(v), v['extension'].update(public='1.5.9'), v['milestones']['extension'].append({'version': '1.5.9'})), fails('out of date'))
case('four parts are a public update', lambda v: (free(v), v['native'].update(target='1.5.0.1'), v['extension'].update(public='.'.join(v['extension']['public'].split('.')[:3]) + '.99'), v['milestones']['extension'].append({'version': v['extension']['public']})),
     lambda r, t: r.returncode == 0 and 'MARKETING_VERSION = 1.5.0\n' in open(t + '/NexusDesk/Config/Version.xcconfig').read(), *S)
n = json.load(open(root + '/version.json'))['native']['build'] + 1
case('the next build reaches both apps', lambda v: None, lambda r, t: r.returncode == 0 and all('CURRENT_PROJECT_VERSION = %d\n' % n in open(t + '/' + f).read() for f in FILES[2:]), ('build', 'a test'))
sys.exit(1 if bad else 0)
