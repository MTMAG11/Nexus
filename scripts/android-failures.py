#!/usr/bin/env python3
"""Names the tests that failed in the last run on Android, with the beginning of why: the next run writes over the report."""
import glob, os, sys, xml.etree.ElementTree as T
at = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "NexusAndroid/app/build/outputs/androidTest-results/connected")
for f in glob.glob(at + "/**/*.xml", recursive=True):
    for c in T.parse(f).iter("testcase"):
        bad = c.find("failure")
        if bad is not None: print(f"FAILED {c.get('classname', '').split('.')[-1]}.{c.get('name')}: {(bad.text or '')[:1200]}", file=sys.stderr)
