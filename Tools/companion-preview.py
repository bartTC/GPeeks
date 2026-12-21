"""Serve the built Companion on the local network or through ngrok."""

import argparse
import errno
import json
import mimetypes
import re
import secrets
import subprocess
import sys
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler
from pathlib import Path
from socketserver import ThreadingTCPServer
from threading import Event, Thread
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]


def app_files(root=ROOT, sim=False):
    folder = root / ("Companion/dist-demo" if sim else "Companion/dist")
    prefix = "/sim/" if sim else "/"
    files = {prefix + path.name: path.read_bytes() for path in folder.iterdir() if path.is_file()}
    files[prefix] = files[prefix + "index.html"]
    return files


def lan_addresses(config):
    # Wi-Fi and Ethernet use en* on macOS. Ignore VPN tunnels and virtual bridges.
    addresses = []
    for interface in re.split(r"\n(?=\S)", config):
        if re.match(r"en\d+:", interface):
            addresses.extend(re.findall(r"\binet ([\d.]+)", interface))
    return addresses


def render_qr(url, *, timeout, stderr=None):
    return subprocess.check_output(
        ["swift", ROOT / "Tools/companion-qr.swift", url],
        text=True, stderr=stderr, timeout=timeout,
    )


def terminal_qr(url):
    # The link is already visible. Do not hold up the preview for an optional QR code.
    try:
        return render_qr(url, timeout=10, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return ""


# HTTPServer does a blocking hostname lookup on startup. We only need the IP.
class PreviewServer(ThreadingTCPServer):
    landing = "/"
    allow_reuse_address = True
    daemon_threads = True


class PreviewHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = unquote(self.path.partition("?")[0])
        data = self.server.files.get(url)
        if data is None:
            self.send_error(404)
            return
        self.send_response(200)
        content_type = mimetypes.guess_type(url if not url.endswith("/") else "index.html")[0]
        if url.endswith(".webmanifest"):
            content_type = "application/manifest+json"
        self.send_header("Content-Type", content_type or "application/octet-stream")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command == "GET":
            self.wfile.write(data)

    do_HEAD = do_GET


class TunnelHandler(PreviewHandler):
    # Keep the app at / and the simulator under /sim/ on the same tunnel origin.
    # A new QR grants access to this run only. Never log the link or cookies.
    def log_message(self, *args):
        pass

    def do_GET(self):
        ticket = self.server.ticket
        name = "__Host-companion"
        if self.path.partition("?")[0] == "/start/" + ticket:
            self.send_response(303)
            self.send_header("Location", self.server.landing)
            self.send_header("Set-Cookie", f"{name}={ticket}; Secure; HttpOnly; SameSite=Lax; Path=/")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            return
        cookie = SimpleCookie(self.headers.get("Cookie", "")).get(name)
        if not cookie or cookie.value != ticket:
            self.send_error(404)
            return
        super().do_GET()

    do_HEAD = do_GET


def tunnel_url(line):
    try:
        log = json.loads(line)
    except ValueError:
        return None
    if isinstance(log, dict) and log.get("msg") in ("started tunnel", "started endpoint"):
        url = log.get("url", "")
        if isinstance(url, str) and url.startswith("https://"):
            return url.rstrip("/")


def run_tunnel(preview):
    with PreviewServer(("127.0.0.1", 0), TunnelHandler) as server:
        preview.attach(server)
        server.ticket = secrets.token_urlsafe(18)
        Thread(target=server.serve_forever, daemon=True).start()
        address = f"http://127.0.0.1:{server.server_address[1]}"
        command = ["ngrok", "http", address, "--inspect=false", "--log=stdout", "--log-format=json"]
        try:
            agent = subprocess.Popen(command, stdout=subprocess.PIPE, text=True)
        except FileNotFoundError:
            raise SystemExit("Install and configure ngrok before running just companion ngrok.") from None
        try:
            print("Starting ngrok. Keep the link and QR code private. Press Ctrl+C to stop.", flush=True)
            last_url = None
            for line in agent.stdout:
                url = tunnel_url(line)
                if url and url != last_url:
                    last_url = url
                    link = url + "/start/" + server.ticket
                    print(f"iPhone → {link}", flush=True)
                    if sys.stdout.isatty():
                        print(terminal_qr(link), end="", flush=True)
                elif '"lvl":"eror"' in line or '"lvl":"error"' in line:
                    print(line.rstrip(), file=sys.stderr)
            if agent.wait() or not last_url:
                raise SystemExit("ngrok could not serve the preview. Check ngrok config check and your endpoint.")
        except KeyboardInterrupt:
            pass
        finally:
            if agent.poll() is None:
                agent.terminate()
                try:
                    agent.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    agent.kill()
                    agent.wait()
            server.shutdown()


def run_local(preview):
    addresses = lan_addresses(subprocess.check_output(["/sbin/ifconfig"], text=True))
    port = 8767 if preview.sim else 8766
    try:
        server = PreviewServer(("0.0.0.0", port), PreviewHandler)
    except OSError as error:
        if error.errno != errno.EADDRINUSE:
            raise
        server = PreviewServer(("0.0.0.0", 0), PreviewHandler)
    with server:
        preview.attach(server)
        suffix = f":{server.server_address[1]}{server.landing}"
        print(f"Local → http://localhost{suffix}", flush=True)
        if not preview.sim:
            print("For iPhone GPS and offline testing, use just companion ngrok.")
        if addresses:
            url = f"http://{addresses[0]}{suffix}"
            print(f"iPhone → {url}", flush=True)
            if sys.stdout.isatty():
                print(terminal_qr(url), end="", flush=True)
        else:
            print("No Wi-Fi or Ethernet IPv4 address found. Connect and restart for iPhone access.")
        print("Press Ctrl+C to stop.", flush=True)
        server.serve_forever()


def sources(sim, root=ROOT):
    app = root / "Companion"
    paths = [app / "vite.config.js", app / "package.json", *app.glob(".env*")]
    for folder in ("src", "public"):
        paths.extend((app / folder).rglob("*"))
    if sim:
        paths.append(root / "Fixtures/waypoints/cutoffs-and-stops.gpx")
    # Follow the public artwork symlinks. Editors can rename files during a scan.
    result = {}
    for path in paths:
        try:
            if path.is_file():
                result[path] = path.stat().st_mtime_ns
        except FileNotFoundError:
            pass
    return result


class Preview:
    def __init__(self, sim, root=ROOT):
        self.sim = sim
        self.root = root
        self.stop = Event()
        self.previous = sources(sim, root)
        self.watcher = None
        self.files = self.build()
        if not self.files:
            raise SystemExit("Initial Companion build failed.")

    def build(self):
        args = ["just", "companion-build"]
        if self.sim:
            args.append("sim")
        result = subprocess.run(
            args, cwd=self.root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False
        )
        if result.returncode:
            print(result.stdout, file=sys.stderr)
            return None
        # Vite empties dist on each build. Publish the entire bundle in one swap.
        return app_files(self.root, self.sim)

    def attach(self, server):
        server.landing = "/sim/" if self.sim else "/"
        server.files = self.files
        self.files = None
        self.watcher = Thread(target=self.watch, args=(server,), daemon=True)
        self.watcher.start()

    def watch(self, server):
        while not self.stop.wait(0.6):
            current = sources(self.sim, self.root)
            if current == self.previous:
                continue
            self.previous = current
            try:
                files = self.build()
            except (OSError, KeyError) as error:
                print(error, file=sys.stderr)
                continue
            if files:
                server.files = files
                print("Rebuilt. Reload the page or check for an update.", flush=True)
            else:
                print("Keeping the last successful build.", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(prog="just companion", description=__doc__, usage="%(prog)s [ngrok] [sim]")
    parser.add_argument("options", nargs="*")
    options = parser.parse_args().options
    if set(options) - {"sim", "ngrok"} or len(options) != len(set(options)):
        parser.error("Use ngrok and sim at most once each.")
    sim = "sim" in options
    print("Building Companion" + (" simulator" if sim else "") + "…", flush=True)
    preview = Preview(sim)
    try:
        (run_tunnel if "ngrok" in options else run_local)(preview)
    finally:
        preview.stop.set()
        if preview.watcher:
            preview.watcher.join()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
