"""The shop's catalog page. It renders one template with Jinja2 and says which version of
Jinja2 it runs, so a rebuild with another version shows on the page."""
import http.server
import time

import jinja2

ENV = jinja2.Environment(loader=jinja2.FileSystemLoader("/app/templates"), autoescape=True)
ITEMS = [("Kettle", "24.00"), ("Teapot", "31.50"), ("Cups, set of four", "18.00")]


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        page = ENV.get_template("index.html").render(
            items=ITEMS, jinja=jinja2.__version__, now=time.strftime("%H:%M:%S", time.gmtime()))
        body = page.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
