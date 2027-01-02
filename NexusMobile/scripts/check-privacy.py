#!/usr/bin/env python3
"""Compares Config/PrivacyInfo.xcprivacy with the code: python3 -I NexusMobile/scripts/check-privacy.py [built .app]...
Apple refuses an app that uses one of these families of functions without saying why, and a reason nothing needs is a false statement. With a built app it
also looks that the app and each extension in it carry the file. The families are Apple's: "Describing use of required reason API"."""
import os, plistlib, re, sys
M = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); R = os.path.dirname(M)
FAMILIES = {
    'UserDefaults': r'\bUserDefaults\b|@AppStorage|NSUserDefaults',
    'FileTimestamp': r'creationDate(Key)?\b.*(resource|attribute)|[cC]ontentModificationDate|\.modificationDate\b|fileModificationDate|attributesOfItem|\bf?l?stat(at)?\(|getattrlist|fgetattrlist',
    'SystemBootTime': r'systemUptime|mach_absolute_time|mach_continuous_time',
    'DiskSpace': r'volumeAvailableCapacity|volumeTotalCapacity|systemFreeSize|systemSize\b|\bf?statv?fs\(',
    'ActiveKeyboards': r'activeInputModes'}
M_ = plistlib.load(open(M + '/Config/PrivacyInfo.xcprivacy', 'rb')); sent = {t['NSPrivacyCollectedDataType'].replace('NSPrivacyCollectedDataType', '') for t in M_['NSPrivacyCollectedDataTypes']}
# What the app can send to us has to be said too: words and an address with feedback.
SENDS = {'CustomerSupport': r'"/v1/feedback"', 'EmailAddress': r'"contact"'}; sending = {}
said = {t['NSPrivacyAccessedAPIType'].replace('NSPrivacyAccessedAPICategory', ''): t['NSPrivacyAccessedAPITypeReasons'] for t in M_['NSPrivacyAccessedAPITypes']}
used = {}; group = []
for top in [M + '/' + x for x in ('App', 'Common', 'Glance', 'Widgets', 'One', 'Enhanced')] + [R + '/Shared/Sources', R + '/Shared/Widgets']:
    for d, dirs, fs in os.walk(top):
        dirs[:] = [x for x in dirs if x not in ('UITests', 'Built')]
        for f in fs:
            if not f.endswith('.swift'): continue
            for n, line in enumerate(open(os.path.join(d, f), encoding='utf8'), 1):
                code = line.split('// ')[0]; at = os.path.relpath(os.path.join(d, f), R) + ':%d' % n
                for k, rx in FAMILIES.items():
                    if re.search(rx, code): used.setdefault(k, at)
                if f == 'NexusCommunity.swift':
                    for k, rx in SENDS.items():
                        if re.search(rx, code): sending.setdefault(k, at)
                if 'UserDefaults(suiteName' in code: group.append(at)
bad = ['%s is used (%s) and not declared' % (k, a) for k, a in used.items() if k not in said] + ['%s is declared and nothing uses it' % k for k in said if k not in used] + ['%s is sent (%s) and not declared' % (k, a) for k, a in sending.items() if k not in sent] + ['%s is declared and nothing sends it' % k for k in sent if k not in sending]
if group and '1C8F.1' not in said.get('UserDefaults', []): bad.append('settings shared by the app group need 1C8F.1: ' + group[0])
for app in sys.argv[1:]:
    for b in [app] + [os.path.join(app, 'PlugIns', x) for x in sorted(os.listdir(app + '/PlugIns')) if x.endswith('.appex')]:
        if not os.path.exists(b + '/PrivacyInfo.xcprivacy'): bad.append('no PrivacyInfo.xcprivacy in ' + os.path.basename(b))
print('\n'.join(bad) or 'The privacy manifest matches the code: ' + ', '.join(sorted(said)) + ('; in every bundle' if sys.argv[1:] else '')); sys.exit(1 if bad else 0)
