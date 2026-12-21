"""Run python3 Tests/test_companion_demo.py. No server or network is needed."""

from pathlib import Path
import runpy
import unittest

ROOT = Path(__file__).resolve().parents[1]
demo = runpy.run_path(ROOT / "Tools/companion-demo.py")


class CompanionDemoTests(unittest.TestCase):
    def test_selected_page_and_relative_links(self):
        for name, filename in (("timeline", "timeline.html"), ("dashboard", "open.html")):
            files = demo["demo_files"](name)
            self.assertEqual(files["/"], ROOT / "Companion/CONCEPT" / filename)
            self.assertEqual(files["/timeline.html"].name, "timeline.html")
            self.assertTrue(all(path.is_file() for path in files.values()))
            self.assertIn("/Website/public/apple-touch-icon.png", files)
            self.assertIn("/Design/AppIcon.icon/Assets/GPeeks-Icon-Contours 2.svg", files)
            self.assertNotIn("/Justfile", files)
            self.assertNotIn("/.git", files)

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
