"""The shop's API. Each request asks the database and reports what it got."""
import http.server
import json
import os
import urllib.request

DB_URL = os.environ["DB_URL"]


def database():
    try:
        with urllib.request.urlopen(DB_URL, timeout=2) as reply:
            return "ok" if reply.status == 200 else "failed"
    except Exception:
        return "failed"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = json.dumps({"api": "ok", "database": database()}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
