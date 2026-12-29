"""Serve the two snapshots and their release assets inside a test container."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys

origin = "http://127.0.0.1:8765"
before, after = sys.argv[1:]
redirects = [rule.split() for rule in Path("/code/site/_redirects").read_text().splitlines()]


class Site(SimpleHTTPRequestHandler):
    def do_GET(self):
        for pool, target, code in redirects:
            if self.path.startswith(pool[:-1]):
                location = target.replace("https://github.com/ungodlyhour/everyfin", origin)
                self.send_response(int(code))
                self.send_header("Location", location.replace(":splat", self.path[len(pool)-1:]))
                self.end_headers()
                return
        super().do_GET()

    def translate_path(self, path):
        if path.startswith("/releases/download/v"):
            _, version, file = path.rsplit("/", 2)
            if Path("tamper").exists():
                return str(Path("changed") / file)
            return f"/packages/{version[1:]}/release/{file}"
        version = after if Path("upgrade").exists() else before
        return f"/packages/{version}/site/public{path}"


server = ThreadingHTTPServer(("127.0.0.1", 8765), Site)
print("ready", flush=True)
server.serve_forever()
