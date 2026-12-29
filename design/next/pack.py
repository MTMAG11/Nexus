"""Puts the preview into one file that opens anywhere: python3 -I pack.py <out.html>"""
import base64, os, re, sys
here = os.path.dirname(os.path.abspath(__file__)); read = lambda p: open(os.path.join(here, p), encoding='utf-8').read()
css = re.sub(r'url\((\.\./[^)]+\.woff2)\)', lambda m: 'url(data:font/woff2;base64,' + base64.b64encode(open(os.path.join(here, m[1]), 'rb').read()).decode() + ')', read('app.css'))
html = read('index.html').replace('<link rel="stylesheet" href="app.css">', '<style>' + css + '</style>')
html = re.sub(r'<script src="([^"]+)"></script>', lambda m: '<script>' + read(m[1]) + '</script>', html)
open(sys.argv[1], 'w', encoding='utf-8').write(html)
