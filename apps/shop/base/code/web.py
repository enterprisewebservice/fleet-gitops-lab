"""The shop's web page. It shows whether the shop's own two connections work."""
import http.server
import json
import os
import time
import urllib.request

API_URL = os.environ["API_URL"]
PAGE = """<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="5">
<title>The shop</title><style>
body{{font-family:Helvetica,Arial,sans-serif;margin:48px;color:#151515}} h1{{font-size:40px;margin:0 0 6px}}
p.sub{{color:#6a6e73;font-size:18px;margin:0 0 28px}} div.row{{font-size:30px;padding:14px 0;border-bottom:1px solid #d2d2d2}}
span.ok{{color:#3e8635;font-weight:bold}} span.failed{{color:#c9190b;font-weight:bold}} p.t{{color:#6a6e73;margin-top:24px}}
</style></head><body><h1>The shop</h1><p class="sub">Project fleet-shop. Three services: web, api, database.</p>
<div class="row">web to api: <span class="{api}">{api}</span></div>
<div class="row">api to database: <span class="{db}">{db}</span></div>
<p class="t">Checked at {now} UTC. This page reloads every 5 seconds.</p></body></html>"""


def check():
    try:
        with urllib.request.urlopen(API_URL, timeout=3) as reply:
            return "ok", json.loads(reply.read()).get("database", "failed")
    except Exception:
        return "failed", "failed"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        api, db = check()
        body = PAGE.format(api=api, db=db, now=time.strftime("%H:%M:%S", time.gmtime())).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
