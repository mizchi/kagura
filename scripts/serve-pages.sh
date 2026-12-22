#!/usr/bin/env bash
# Serve _site under /kagura/, the path it has on GitHub Pages.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ ! -f "$ROOT/_site/index.html" ]; then
  echo "_site is not built. Run: just pages" >&2
  exit 1
fi
WWW="$(mktemp -d)"
ln -s "$ROOT/_site" "$WWW/kagura"
# Successful requests are not logged, so test results stay readable.
exec python3 - "${1:-8082}" "$WWW" <<'PY'
import functools, http.server, sys

class Handler(http.server.SimpleHTTPRequestHandler):
    def log_request(self, code="-", size="-"):
        if int(code) >= 400:
            super().log_request(code, size)

handler = functools.partial(Handler, directory=sys.argv[2])
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), handler).serve_forever()
PY
