"""Run python3 Tests/test_companion_preview.py. Uses only loopback connections."""

import errno
import json
import runpy
import subprocess
import time
import unittest
from contextlib import contextmanager, redirect_stdout
from http.client import HTTPConnection
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
from unittest.mock import MagicMock, Mock, patch

ROOT = Path(__file__).resolve().parents[1]
preview = runpy.run_path(ROOT / "Tools/companion-preview.py")


class QuietHandler(preview["PreviewHandler"]):
    def log_message(self, *args):
        pass


@contextmanager
def serving(files):
    """Serve a file map with the preview's own handler and yield a request function."""
    with preview["PreviewServer"](("127.0.0.1", 0), QuietHandler) as server:
        server.files = files
        Thread(target=server.serve_forever, daemon=True).start()

        def request(path, method="GET"):
            client = HTTPConnection(*server.server_address, timeout=2)
            client.request(method, path)
            response = client.getresponse()
            body = response.read()
            client.close()
            return response, body

        try:
            yield server, request
        finally:
            server.shutdown()


class CompanionPreviewTests(unittest.TestCase):
    def test_preview_modes_and_invalid_flags(self):
        main = preview["main"]
        start, local, tunnel = Mock(), Mock(), Mock()
        with patch.dict(main.__globals__, Preview=start, run_local=local, run_tunnel=tunnel):
            for args in ([], ["sim"], ["ngrok"], ["ngrok", "sim"], ["sim", "ngrok"]):
                with self.subTest(args=args), patch("sys.argv", ["preview", *args]), patch("builtins.print"):
                    main()
                    start.assert_called_with("sim" in args)
                    selected, other = (tunnel, local) if "ngrok" in args else (local, tunnel)
                    selected.assert_called_once_with(start.return_value)
                    other.assert_not_called()
                    selected.reset_mock()
            start.reset_mock()
            for args in (["sim", "sim"], ["unknown"]):
                with patch("sys.argv", ["preview", *args]), patch("sys.stderr"), self.assertRaises(SystemExit):
                    main()
            start.assert_not_called()

    def test_rebuild_keeps_previous_bundle_until_success(self):
        watcher = preview["Preview"]
        snapshots = [{"src": n} for n in (1, 1, 2, 3)]
        old = {"/": b"first"}
        new = {"/": b"last"}
        with patch.dict(watcher.build.__globals__, sources=Mock(side_effect=snapshots)), patch.object(
            watcher, "build", side_effect=[old, None, new]
        ) as build, patch("builtins.print"):
            server = Mock(files=old)
            runner = watcher(False)
            seen = []

            def wait(_):
                seen.append(server.files)
                return len(seen) == 4

            runner.stop.wait = wait
            runner.watch(server)
            self.assertEqual(seen, [old, old, old, new])
            self.assertEqual(build.call_count, 3)

    def test_simulator_files_and_watched_inputs_are_separate(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            app = root / "Companion"
            for name in ("dist", "dist-demo", "src", "public"):
                (app / name).mkdir(parents=True)
                (app / name / "index.html").write_text(name)
            (app / ".env.local").write_text("private")
            self.assertEqual(set(preview["app_files"](root)), {"/", "/index.html"})
            self.assertEqual(set(preview["app_files"](root, True)), {"/sim/", "/sim/index.html"})
            inputs = preview["sources"](False, root)
            self.assertIn(app / "src/index.html", inputs)
            self.assertIn(app / "public/index.html", inputs)
            self.assertIn(app / ".env.local", inputs)
            self.assertNotIn(app / "dist/index.html", inputs)
            self.assertNotIn(app / "dist-demo/index.html", inputs)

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
        with preview["PreviewServer"](("127.0.0.1", 0), preview["TunnelHandler"]) as server:
            server.files = {"/": b"Preview"}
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
                server.landing = "/sim/"
                self.assertEqual(get("/start/test-ticket").getheader("Location"), "/sim/")
                self.assertEqual(get("/.env.local", session).status, 404)
                server.ticket = "another-ticket"
                self.assertEqual(get("/", session).status, 404)
            finally:
                server.shutdown()

    def test_busy_preview_port_advertises_the_assigned_port_and_simulator_path(self):
        run = preview["run_local"]
        server = MagicMock(server_address=("0.0.0.0", 49123), landing="/sim/")
        bind = Mock(side_effect=[OSError(errno.EADDRINUSE, "busy"), server])
        network = "en0: flags\n    inet 10.0.0.36 netmask 0xffffff00"
        with patch.dict(run.__globals__, PreviewServer=bind), patch(
            "subprocess.check_output", return_value=network
        ), redirect_stdout(StringIO()) as output:
            run(Mock(sim=True))
        self.assertEqual([call.args[0][1] for call in bind.call_args_list], [8767, 0])
        self.assertIn("http://localhost:49123/sim/", output.getvalue())
        self.assertIn("http://10.0.0.36:49123/sim/", output.getvalue())

    def test_tunnel_without_a_public_url_reports_failure_even_on_clean_exit(self):
        agent = Mock(stdout=['{"msg":"started tunnel","url":"http://localhost"}'])
        agent.wait.return_value = agent.poll.return_value = 0
        with patch("subprocess.Popen", return_value=agent), redirect_stdout(StringIO()) as output:
            with self.assertRaisesRegex(SystemExit, "could not serve"):
                preview["run_tunnel"](Mock())
        self.assertNotIn("/start/", output.getvalue())

    def test_interrupted_tunnel_reaps_an_agent_that_ignores_termination(self):
        agent = Mock(stdout=[])
        agent.poll.return_value = None
        agent.wait.side_effect = [KeyboardInterrupt, subprocess.TimeoutExpired("ngrok", 3), 0]
        with patch("subprocess.Popen", return_value=agent), redirect_stdout(StringIO()):
            preview["run_tunnel"](Mock())
        agent.terminate.assert_called_once()
        agent.kill.assert_called_once()
        self.assertEqual(agent.wait.call_count, 3)

    def test_ngrok_qr_uses_the_https_endpoint(self):
        url = preview["tunnel_url"]
        self.assertIsNone(url("not json"))
        self.assertIsNone(url('{"url":"http://127.0.0.1:8080"}'))
        self.assertIsNone(url('{"msg":"see docs","url":"https://ngrok.com/docs"}'))
        self.assertEqual(
            url('{"msg":"started tunnel","url":"https://example.ngrok.app"}'),
            "https://example.ngrok.app",
        )

    def test_terminal_qr_has_a_white_border_and_three_finder_patterns(self):
        # A fresh runner may have to compile Swift modules first. Keep compiler
        # diagnostics visible instead of using the preview's silent fallback.
        code = preview["render_qr"]("http://10.0.0.36:8765/", timeout=120)
        self.assertTrue(code.strip(), "The Swift QR generator returned no output")
        lines = [line.split("m", 1)[1].split("\033")[0] for line in code.splitlines()]
        pixels = []
        for line in lines:
            pixels.append("".join("#" if c in "▀█" else "." for c in line))
            pixels.append("".join("#" if c in "▄█" else "." for c in line))
        border = next((i for i, row in enumerate(pixels) if "#" in row), None)
        self.assertIsNotNone(border, "The QR code contains no black modules")
        self.assertGreaterEqual(border, 4)
        width = len(pixels[0])
        self.assertTrue(all(row.startswith("." * 4) and row.endswith("." * 4) for row in pixels))
        self.assertTrue(all("#" not in row for row in pixels[-4:]))
        far = width - border - 7
        for y, x in ((border, border), (border, far), (far, border)):
            self.assertEqual(pixels[y][x:x + 7], "#######")
            self.assertEqual(pixels[y + 3][x:x + 7], "#.###.#")

    def test_unavailable_qr_leaves_the_preview_available(self):
        for error in (
            FileNotFoundError(),
            subprocess.TimeoutExpired("swift", 10),
            subprocess.CalledProcessError(1, "swift"),
        ):
            with self.subTest(error=type(error).__name__), patch("subprocess.check_output", side_effect=error):
                self.assertEqual(preview["terminal_qr"]("http://10.0.0.36:8765/"), "")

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
        self.assertEqual(preview["lan_addresses"](config), ["10.0.0.36", "192.168.1.31"])
        self.assertEqual(preview["lan_addresses"]("lo0: flags\n    inet 127.0.0.1"), [])


    def test_preview_serves_the_package_only(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            app = root / "Companion"
            (app / "dist").mkdir(parents=True)
            (app / "dist/index.html").write_text("<title>Companion</title>")
            (app / "dist/manifest.webmanifest").write_text('{"start_url": "./"}')
            (app / "dist/sw.js").write_text("const version = 'test';")
            for name in ("CONCEPT.md", "README.md", "build.py"):
                (app / name).write_text(name)
            with serving(preview["app_files"](root)) as (_, request):
                manifest, body = request("/manifest.webmanifest?v=1")
                self.assertEqual(manifest.getheader("Content-Type"), "application/manifest+json")
                self.assertEqual(json.loads(body)["start_url"], "./")
                head, body = request("/sw.js", "HEAD")
                self.assertIn("javascript", head.getheader("Content-Type"))
                self.assertEqual(head.getheader("Cache-Control"), "no-store")
                self.assertEqual(body, b"")
                self.assertEqual(int(head.getheader("Content-Length")), len(request("/sw.js")[1]))
                for name in ("CONCEPT.md", "README.md", "build.py", "unknown.js"):
                    self.assertEqual(request("/" + name)[0].status, 404, name)

    def test_preview_serves_new_bundles_without_restarting(self):
        # Run the real watcher against an isolated, cheap build recipe.
        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "Companion/src"
            source.mkdir(parents=True)
            (source / "index.html").write_text("first")
            (source.parent / ".env.local").write_text("private")
            (root / "Justfile").write_text(
                "companion-build:\n    mkdir -p Companion/dist\n    cp Companion/src/* Companion/dist/\n"
            )
            with serving({}) as (server, request):
                runner = preview["Preview"](False, root)
                runner.attach(server)
                try:
                    self.assertEqual(request("/")[1], b"first")
                    (source / "index-new.js").write_text("second")
                    # Wait for the watched build to replace the first snapshot.
                    for _ in range(50):
                        if request("/index-new.js")[0].status == 200:
                            break
                        time.sleep(0.1)
                    else:
                        self.fail("New bundle unavailable")
                    self.assertEqual(request("/index-new.js")[1], b"second")
                    self.assertEqual(request("/.env.local")[0].status, 404)
                finally:
                    runner.stop.set()
                    runner.watcher.join()


if __name__ == "__main__":
    unittest.main()
