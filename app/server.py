import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from .cluster import Kubernetes, SnapshotReader


ASSETS = {
    "/": ("index.html", "text/html"),
    "/app.js": ("app.js", "text/javascript"),
    "/style.css": ("style.css", "text/css"),
}
STATIC = Path(__file__).with_name("static")


class Dashboard(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            self.respond(200, "text/plain", b"ok\n")
        elif self.path == "/api/snapshot":
            result = self.server.snapshots.refresh()
            status = 200 if result["snapshot"] is not None else 503
            self.respond(status, "application/json", json.dumps(result).encode())
        elif self.path in ASSETS:
            filename, content_type = ASSETS[self.path]
            self.respond(200, content_type, (STATIC / filename).read_bytes())
        else:
            self.send_error(404)

    def respond(self, status, content_type, body):
        self.send_response(status)
        self.send_header("Content-Type", f"{content_type}; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)


def main():
    snapshots = SnapshotReader(Kubernetes(), os.environ["DEMO_NAMESPACE"])
    with ThreadingHTTPServer(("0.0.0.0", 8080), Dashboard) as server:
        server.snapshots = snapshots
        server.serve_forever()


if __name__ == "__main__":
    main()
