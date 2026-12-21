"""Serve the Companion app and previews from a Mac to a phone on the same network."""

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
from threading import Thread
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
PAGES = {"timeline": "timeline.html", "dashboard": "open.html"}


def demo_files(page, root=ROOT):
    if page == "app":
        folder = root / "Companion/dist"
        files = {"/" + path.name: path for path in folder.iterdir() if path.is_file()}
        files["/"] = folder / "index.html"
        return files

    # The opening screen references artwork outside CONCEPT. Expose only those files.
    folder = root / "Companion/CONCEPT"
    names = (*PAGES.values(), "settings.js", "settings.css")
    files = {"/" + name: folder / name for name in names}
    files["/"] = folder / PAGES[page]
    for asset in (
        "Website/public/apple-touch-icon.png",
        "Website/public/favicon.svg",
        "Design/AppIcon.icon/Assets/GPeeks-Icon-Contours 2.svg",
    ):
        files["/" + asset] = root / asset
    return files


def lan_addresses(config):
    # Wi-Fi and Ethernet use en* on macOS. Ignore VPN tunnels and virtual bridges.
    addresses = []
    for interface in re.split(r"\n(?=\S)", config):
        if re.match(r"en\d+:", interface):
            addresses.extend(re.findall(r"\binet ([\d.]+)", interface))
    return addresses


def terminal_qr(url):
    try:
        return subprocess.check_output(
            ["swift", ROOT / "Tools/companion-qr.swift", url],
            text=True, stderr=subprocess.DEVNULL, timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return ""


# HTTPServer does a blocking hostname lookup on startup. We only need the IP.
class DemoServer(ThreadingTCPServer):
    app_root = None
    allow_reuse_address = True
    daemon_threads = True


class DemoHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        # Rebuilds change the bundle names while the QR code and URL stay valid.
        files = demo_files("app", self.server.app_root) if self.server.app_root else self.server.files
        path = files.get(unquote(self.path.partition("?")[0]))
        if path is None or not path.is_file():
            self.send_error(404)
            return
        data = path.read_bytes()
        self.send_response(200)
        content_type = mimetypes.guess_type(path.name)[0]
        if path.suffix == ".webmanifest":
            content_type = "application/manifest+json"
        self.send_header("Content-Type", content_type or "application/octet-stream")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command == "GET":
            self.wfile.write(data)

    do_HEAD = do_GET


class TunnelHandler(DemoHandler):
    # Keep the app at / so each scan on the same origin reuses the saved ride.
    # A new QR grants access to this run only. Never log the link or cookies.
    def log_message(self, *args):
        pass

    def do_GET(self):
        ticket = self.server.ticket
        name = "__Host-companion"
        if self.path.partition("?")[0] == "/start/" + ticket:
            self.send_response(303)
            self.send_header("Location", "/")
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


def run_tunnel():
    with DemoServer(("127.0.0.1", 0), TunnelHandler) as server:
        server.app_root = ROOT
        server.ticket = secrets.token_urlsafe(18)
        Thread(target=server.serve_forever, daemon=True).start()
        address = f"http://127.0.0.1:{server.server_address[1]}"
        command = ["ngrok", "http", address, "--inspect=false", "--log=stdout", "--log-format=json"]
        try:
            agent = subprocess.Popen(command, stdout=subprocess.PIPE, text=True)
        except FileNotFoundError:
            raise SystemExit("Install and configure ngrok before running just companion-ngrok.") from None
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


def main():
    parser = argparse.ArgumentParser(prog="just companion-demo", description=__doc__)
    parser.add_argument("page", choices=(*PAGES, "app", "ngrok"))
    page = parser.parse_args().page
    if page == "ngrok":
        return run_tunnel()
    addresses = lan_addresses(subprocess.check_output(["/sbin/ifconfig"], text=True))
    port = 8766 if page == "app" else 8765
    try:
        server = DemoServer(("0.0.0.0", port), DemoHandler)
    except OSError as error:
        if error.errno != errno.EADDRINUSE:
            raise
        server = DemoServer(("0.0.0.0", 0), DemoHandler)

    with server:
        if page == "app":
            server.app_root = ROOT
            print(f"Local PWA → http://localhost:{server.server_address[1]}/", flush=True)
            print("Phone preview over HTTP. Offline use and location need trusted HTTPS on the phone.")
        else:
            server.files = demo_files(page)
        if not addresses:
            print("No Wi-Fi or Ethernet IPv4 address found. Connect and restart for iPhone access.")
        for host in addresses or ["localhost"]:
            url = f"http://{host}:{server.server_address[1]}/"
            print(f"Companion {page} → {url}", flush=True)
            if addresses and sys.stdout.isatty():
                print(terminal_qr(url), end="", flush=True)
        print("Press Ctrl+C to stop.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
