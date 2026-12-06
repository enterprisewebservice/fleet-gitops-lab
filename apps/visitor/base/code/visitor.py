"""A pod in another project. It tries to open a connection to each of the shop's services
and shows whether the network let it through."""
import concurrent.futures
import http.server
import os
import socket
import time

# name=host:port, separated by commas
TARGETS = [t.split("=", 1) for t in os.environ["TARGETS"].split(",")]
PAGE = """<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="5">
<title>The visitor</title><style>
body{{font-family:Helvetica,Arial,sans-serif;margin:48px;color:#151515}} h1{{font-size:40px;margin:0 0 6px}}
p.sub{{color:#6a6e73;font-size:18px;margin:0 0 28px}} div.row{{font-size:30px;padding:14px 0;border-bottom:1px solid #d2d2d2}}
span.open{{color:#c9190b;font-weight:bold}} span.blocked{{color:#3e8635;font-weight:bold}} p.t{{color:#6a6e73;margin-top:24px}}
</style></head><body><h1>The visitor</h1><p class="sub">A pod in another project, fleet-visitor. It is not part of the shop.</p>
{rows}
<p class="t">Checked at {now} UTC. This page reloads every 5 seconds.</p></body></html>"""


def probe(target):
    name, address = target
    host, port = address.rsplit(":", 1)
    try:
        with socket.create_connection((host, int(port)), timeout=2):
            return name, "open"
    except Exception:
        return name, "blocked"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(TARGETS)) as pool:
            results = list(pool.map(probe, TARGETS))
        rows = "\n".join(f'<div class="row">visitor to {n}: <span class="{s}">{s}</span></div>' for n, s in results)
        body = PAGE.format(rows=rows, now=time.strftime("%H:%M:%S", time.gmtime())).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
