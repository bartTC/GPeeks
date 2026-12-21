"""Run python3 Tests/test_companion_demo.py. No server or network is needed."""

import runpy
import subprocess
import unittest
from http.client import HTTPConnection
from pathlib import Path
from threading import Thread
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
demo = runpy.run_path(ROOT / "Tools/companion-demo.py")


class CompanionDemoTests(unittest.TestCase):
    def test_selected_page_and_relative_links(self):
        for name, filename in (("timeline", "timeline.html"), ("dashboard", "open.html")):
            files = demo["demo_files"](name)
            self.assertEqual(files["/"], ROOT / "Companion/CONCEPT" / filename)
            self.assertEqual(files["/timeline.html"].name, "timeline.html")
            for asset in ("settings.css", "settings.js"):
                self.assertEqual(files["/" + asset], ROOT / "Companion/CONCEPT" / asset)
            self.assertTrue(all(path.is_file() for path in files.values()))
            self.assertIn("/Website/public/apple-touch-icon.png", files)
            self.assertIn("/Design/AppIcon.icon/Assets/GPeeks-Icon-Contours 2.svg", files)
            self.assertNotIn("/Justfile", files)
            self.assertNotIn("/.git", files)

    def test_vite_qr_uses_one_lan_url_with_the_actual_port(self):
        script = """
            import assert from 'node:assert/strict';
            import { phoneUrl } from './vite.config.js';
            const network = ['http://192.168.139.3:8768/', 'http://10.0.0.36:8768/', 'http://10.0.0.49:8768/'];
            const networkInterfaceNames = ['bridge100', 'en0', 'en8'];
            assert.equal(phoneUrl({ network, networkInterfaceNames }), network[1]);
            assert.equal(phoneUrl({ network: [], local: ['http://localhost:8767/'] }), undefined);
            assert.equal(phoneUrl({ network: [network[0]], networkInterfaceNames: ['utun3'] }), undefined);
        """
        subprocess.run(["node", "--input-type=module", "-e", script], cwd=ROOT / "Companion", check=True)

    def test_tunnel_shares_only_the_app_after_scanning(self):
        with demo["DemoServer"](("127.0.0.1", 0), demo["TunnelHandler"]) as server:
            server.files = {"/": ROOT / "Companion/src/index.html"}
            server.ticket = "test-ticket"
            Thread(target=server.serve_forever, daemon=True).start()
            try:
                def get(path, cookie=""):
                    client = HTTPConnection(*server.server_address, timeout=2)
                    client.request("GET", path, headers={"Cookie": cookie})
                    response = client.getresponse()
                    response.read()
                    client.close()
                    return response

                self.assertEqual(get("/").status, 404)
                self.assertEqual(get("/start/wrong").status, 404)
                response = get("/start/test-ticket")
                self.assertEqual(response.status, 303)
                self.assertEqual(response.getheader("Location"), "/")
                cookie = response.getheader("Set-Cookie")
                self.assertIn("HttpOnly", cookie)
                self.assertIn("Secure", cookie)
                session = cookie.split(";")[0]
                self.assertEqual(get("/", session).status, 200)
                self.assertEqual(get("/.env.local", session).status, 404)
                server.ticket = "another-ticket"
                self.assertEqual(get("/", session).status, 404)
            finally:
                server.shutdown()

    def test_ngrok_qr_uses_the_https_endpoint(self):
        url = demo["tunnel_url"]
        self.assertIsNone(url("not json"))
        self.assertIsNone(url('{"url":"http://127.0.0.1:8080"}'))
        self.assertIsNone(url('{"msg":"see docs","url":"https://ngrok.com/docs"}'))
        self.assertEqual(
            url('{"msg":"started tunnel","url":"https://example.ngrok.app"}'),
            "https://example.ngrok.app",
        )

    def test_terminal_qr_has_a_white_border_and_three_finder_patterns(self):
        code = demo["terminal_qr"]("http://10.0.0.36:8765/")
        lines = [line.split("m", 1)[1].split("\033")[0] for line in code.splitlines()]
        pixels = []
        for line in lines:
            pixels.append("".join("#" if c in "▀█" else "." for c in line))
            pixels.append("".join("#" if c in "▄█" else "." for c in line))
        border = next(i for i, row in enumerate(pixels) if "#" in row)
        self.assertGreaterEqual(border, 4)
        width = len(pixels[0])
        self.assertTrue(all(row.startswith("." * 4) and row.endswith("." * 4) for row in pixels))
        self.assertTrue(all("#" not in row for row in pixels[-4:]))
        far = width - border - 7
        for y, x in ((border, border), (border, far), (far, border)):
            self.assertEqual(pixels[y][x:x + 7], "#######")
            self.assertEqual(pixels[y + 3][x:x + 7], "#.###.#")

    def test_missing_swift_leaves_the_demo_available(self):
        with patch("subprocess.check_output", side_effect=FileNotFoundError):
            self.assertEqual(demo["terminal_qr"]("http://10.0.0.36:8765/"), "")

    def test_only_network_ports_with_ipv4_addresses(self):
        config = """lo0: flags
    inet 127.0.0.1 netmask 0xff000000
en0: flags
    inet6 fe80::1
    inet 10.0.0.36 netmask 0xffffff00
utun3: flags
    inet 10.4.0.1 netmask 0xffffff00
bridge100: flags
    inet 192.168.139.3 netmask 0xffffff00
en2: flags
    inet 192.168.1.31 netmask 0xffffff00
"""
        self.assertEqual(demo["lan_addresses"](config), ["10.0.0.36", "192.168.1.31"])
        self.assertEqual(demo["lan_addresses"]("lo0: flags\n    inet 127.0.0.1"), [])


if __name__ == "__main__":
    unittest.main()
