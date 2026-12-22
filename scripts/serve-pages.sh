#!/usr/bin/env bash
# Serve _site under /kagura/, the path it has on GitHub Pages.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ ! -f "$ROOT/_site/index.html" ]; then
  echo "_site is not built. Run: just pages" >&2
  exit 1
fi
# Successful requests are not logged, so test results stay readable.
exec python3 - "${1:-8082}" "$ROOT/_site" <<'PY'
import functools, http.server, sys

PREFIX = "/kagura"

class Handler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        if path != PREFIX and not path.startswith(PREFIX + "/"):
            self.send_error(404)
            return None
        return super().send_head()

    def translate_path(self, path):
        return super().translate_path(path[len(PREFIX):] or "/")

    def log_request(self, code="-", size="-"):
        if int(code) >= 400:
            super().log_request(code, size)

handler = functools.partial(Handler, directory=sys.argv[2])
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), handler).serve_forever()
PY
