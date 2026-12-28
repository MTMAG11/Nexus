#!/usr/bin/env python3
"""A small WebDAV server for the tests of WebDAVTransport: this machine only, a folder of its own, one invented name and password. usage: webdav.py <port> <folder>"""
import base64, os, shutil, sys, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
ROOT = os.path.realpath(sys.argv[2]); LOGIN = "Basic " + base64.b64encode("ada:p:w ü".encode()).decode()

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def path_of(self, u=None): return os.path.join(ROOT, *[p for p in urllib.parse.unquote(urllib.parse.urlparse(u or self.path).path).split("/") if p not in ("", "..")])
    def say(self, code, body=b"", type="text/plain"):
        self.send_response(code); self.send_header("Content-Length", str(len(body))); self.send_header("Content-Type", type); self.end_headers(); self.wfile.write(body)
    def begin(self):
        self.body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.headers.get("Authorization") != LOGIN: self.say(401); return False
        return True
    def do_PROPFIND(self):
        if not self.begin(): return
        p = self.path_of()
        if not os.path.isdir(p): return self.say(404)
        out = "".join(f'<D:response><D:href>{urllib.parse.quote("/" + os.path.relpath(f, ROOT).replace(os.sep, "/"))}{"/" if os.path.isdir(f) else ""}</D:href><D:propstat><D:prop><D:getetag>"{os.stat(f).st_mtime_ns}"</D:getetag><D:getcontentlength>{os.path.getsize(f)}</D:getcontentlength></D:prop></D:propstat></D:response>' for f in [p] + [os.path.join(p, n) for n in os.listdir(p)])
        self.say(207, f'<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">{out}</D:multistatus>'.encode(), "application/xml")
    def do_MKCOL(self):
        if self.begin(): os.makedirs(self.path_of(), exist_ok=True); self.say(201)
    def do_GET(self):
        if self.path.startswith("/away/"):      # sends whoever asks elsewhere: a password must not follow
            self.send_response(302); self.send_header("Location", "/elsewhere"); self.send_header("Content-Length", "0"); return self.end_headers()
        if self.path == "/elsewhere": H.followed = True; return self.say(200, b"followed")
        if self.begin(): p = self.path_of(); self.say(200, open(p, "rb").read()) if os.path.isfile(p) else self.say(404)
    def do_PUT(self):
        if self.begin():
            with open(self.path_of(), "wb") as f: f.write(self.body)
            self.say(201)
    def do_MOVE(self):
        if self.begin(): shutil.move(self.path_of(), self.path_of(self.headers["Destination"])); self.say(201)
    def do_DELETE(self):
        if self.begin():
            p = self.path_of()
            if os.path.isfile(p): os.remove(p); self.say(204)
            else: self.say(404)
os.makedirs(ROOT, exist_ok=True); ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
