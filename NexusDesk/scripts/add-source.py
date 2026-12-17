#!/usr/bin/env python3
"""Adds Swift files under App/Sources/<Group>/ to the Xcode project's app target (the project lists files explicitly).
Usage: scripts/add-source.py Views/NewThing.swift Services/Other.swift   (idempotent; paths relative to App/Sources)"""
import hashlib, re, sys, os
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
p = os.path.join(root, 'NexusDesk.xcodeproj', 'project.pbxproj')
s = open(p).read()
ident = lambda tag: hashlib.md5(tag.encode()).hexdigest()[:24].upper()
for rel in sys.argv[1:]:
    group, name = rel.split('/') if '/' in rel else (None, rel)
    if re.search(r'path = %s;' % re.escape(name), s): continue
    ref, build = ident('ref:' + rel), ident('build:' + rel)
    s = s.replace('/* End PBXBuildFile section */', f'\t\t{build} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};\n/* End PBXBuildFile section */')
    s = s.replace('/* End PBXFileReference section */', f'\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};\n/* End PBXFileReference section */')
    if group:
        m = re.search(r'/\* %s \*/ = \{\s*isa = PBXGroup;\s*children = \(\n' % re.escape(group), s)
        s = s[:m.end()] + f'\t\t\t\t{ref} /* {name} */,\n' + s[m.end():]
    # the app target's Sources phase is the one that lists NexusDeskApp.swift
    m = re.search(r'(\t\t\t\t[0-9A-F]{24} /\* NexusDeskApp\.swift in Sources \*/,\n)', s)
    s = s[:m.start()] + f'\t\t\t\t{build} /* {name} in Sources */,\n' + s[m.start():]
open(p, 'w').write(s)
