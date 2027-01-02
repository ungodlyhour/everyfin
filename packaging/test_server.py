"""Serve the two snapshots and their release assets inside a test container."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
import sys

origin = "http://127.0.0.1:8765"
before, after = sys.argv[1:]
NAME = r":([A-Za-z]\w*)"


def read_rule(line):
    path, target, code = line.split()
    path = re.sub(NAME, r"(?P<\1>[^/]+)", re.escape(path)).replace(r"\*", "(?P<splat>.*)")
    return re.compile(path), target.replace("https://github.com/ungodlyhour/everyfin", origin), int(code)


redirects = [read_rule(line) for line in Path("/code/site/_redirects").read_text().splitlines()]


class Site(SimpleHTTPRequestHandler):
    def do_GET(self):
        for path, target, code in redirects:
            if found := path.fullmatch(self.path):
                self.send_response(code)
                self.send_header("Location", re.sub(NAME, lambda name: found[name[1]], target))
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
