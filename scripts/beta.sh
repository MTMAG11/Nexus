#!/bin/bash
# One folder to give to a tester: Nexus for Windows as GitHub built and tested it, Nexus for Android as this Mac built and signed it, checksums, and the guide. It is made locally and sent to nobody.
#   scripts/beta.sh <id of a green "Nexus for Windows" run>      The APK comes from scripts/android-app.sh beta, run before.
set -euo pipefail; cd "$(dirname "$0")/.."; run="${1:?the id of the Windows run}"; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
head="$(git rev-parse HEAD)"; [ -z "$(git status --porcelain)" ] || { echo "There are changes that are not committed."; exit 1; }
read -r sha ok < <(gh run view "$run" --json headSha,conclusion -q '.headSha + " " + .conclusion'); [ "$ok" = success ] || { echo "That run ended with: $ok"; exit 1; }
git diff --quiet "$sha" "$head" -- NexusWindows Shared/Sources NexusExtension/src NexusExtension/manifest.json || { echo "The Windows program has changed since that run."; exit 1; }
win="$(sed -n 's/.*<Version>\(.*\)<\/Version>.*/\1/p' NexusWindows/version.props | cut -d. -f1-3)"; droid="$(sed -n 's/^name=//p' NexusAndroid/version.properties)"; [ "$win" = "$droid" ] || { echo "Windows is $win and Android $droid."; exit 1; }
to="beta-builds/Nexus-Beta-$win"; [ ! -e "$to" ] || { echo "$to exists already. A package is never replaced: raise the number."; exit 1; }
apk=NexusAndroid/app/build/outputs/apk/release/app-release.apk; eval "$(scripts/android-tools.sh env)"; tools="$(ls -d "$ANDROID_HOME"/build-tools/* | tail -1)"; want="$(sed -n 's/^signer=//p' NexusAndroid/version.properties)"
certs="$("$tools/apksigner" verify --print-certs "$apk" 2>/dev/null)"; [[ "$certs" == *"SHA-256 digest: $want"* ]] || { echo "The APK is not signed with the key of the betas: scripts/android-app.sh beta"; exit 1; }
badge="$("$tools/aapt2" dump badging "$apk")"; [[ "$badge" == *"versionName='$droid'"* ]] || { echo "The APK is of another version."; exit 1; }
gh run download "$run" -n Nexus-for-Windows -D "$tmp/win"; mkdir -p "$tmp/out"; mv "$tmp/win/Nexus-Windows-$win-setup.exe" "$tmp/win/Nexus-Windows-$win.zip" "$tmp/out/"; cp "$apk" "$tmp/out/Nexus-Android-$droid.apk"
python3 -I - "$tmp/out" "$win" <<'P'
import html, re, sys
out, v = sys.argv[1:]; t = open('docs/beta/guide.md').read()
for k, x in dict(version=v, apk=f'Nexus-Android-{v}.apk', setup=f'Nexus-Windows-{v}-setup.exe', zip=f'Nexus-Windows-{v}.zip').items(): t = t.replace('{' + k + '}', x)
def line(s): return re.sub(r'`([^`]+)`', r'<code>\1</code>', re.sub(r'\*\*([^*]+)\*\*', r'<b>\1</b>', html.escape(s, False)))
body, kind = [], None
for l in t.splitlines():
    m = re.match(r'(#+|-|\d+\.) (.*)', l); now = {'-': 'ul'}.get(m[1], None if m[1][0] == '#' else 'ol') if m else None
    if kind and now != kind: body.append(f'</{kind}>')
    if now and now != kind: body.append(f'<{now}>')
    kind = now
    if m: body.append(f'<li>{line(m[2])}</li>' if now else f'<h{len(m[1])}>{line(m[2])}</h{len(m[1])}>')
    elif l.strip(): body.append(f'<p>{line(l)}</p>')
if kind: body.append(f'</{kind}>')
open(out + '/Start here.html', 'w').write('<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Nexus beta</title><style>:root{color-scheme:light dark}body{font:17px/1.55 system-ui,sans-serif;max-width:42rem;margin:0 auto;padding:2.5rem 1.25rem 4rem}h1{font-size:2rem;margin:0 0 .5rem}h2{font-size:1.25rem;margin:2.2rem 0 .4rem}li{margin:.35rem 0}code{font:.9em ui-monospace,Consolas,monospace;overflow-wrap:anywhere;background:color-mix(in srgb,currentColor 9%,transparent);padding:.1em .35em;border-radius:.35em}</style><body>' + '\n'.join(body) + '</body></html>\n')
P
cp docs/beta/licences.txt "$tmp/out/Licences.txt"; (cd "$tmp/out" && shasum -a 256 Nexus-* > SHA256SUMS.txt); mv "$tmp/out" "$to"; echo "commit $head, Windows from run $run ($sha)" > "$to/made-from.txt"; ls -l "$to"; cat "$to/SHA256SUMS.txt"
