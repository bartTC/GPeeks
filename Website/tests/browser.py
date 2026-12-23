"""Run the browser checks against one static build, independently of Astro."""
# /// script
# dependencies = ["playwright"]
# ///

import os
import subprocess
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

tests = Path(__file__).resolve().parent
dist = tests.parent / "dist"


class Handler(SimpleHTTPRequestHandler):
    def log_request(self, code="-", size="-"):
        # Keep errors visible without printing every image request.
        if isinstance(code, int) and code >= 400:
            super().log_request(code, size)


if not (dist / "index.html").is_file():
    sys.exit("Run just site-build first")

# Bind before launching the tests. A free port keeps a running site-start usable.
with ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=dist)) as server:
    env = dict(os.environ, SITE_URL=f"http://127.0.0.1:{server.server_port}")
    thread = Thread(target=server.serve_forever)
    thread.start()
    try:
        for script in sorted(tests.glob("*.py")):
            if script.name in {"browser.py", "metadata.py"}:
                continue
            print(f"WebKit: {script.name}", flush=True)
            subprocess.run([sys.executable, script], env=env, check=True)
    finally:
        server.shutdown()
        thread.join()
