"""Run with just companion-test browser. All requests stay on loopback."""
# /// script
# dependencies = ["playwright==1.65.3"]
# ///

import json
import os
import re
import runpy
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread

from companion_build import APP, build
from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "Fixtures"
preview = runpy.run_path(ROOT / "Tools/companion-preview.py")


class Handler(preview["PreviewHandler"]):
    def do_GET(self):
        target = getattr(self.server, "redirects", {}).get(self.path)
        if target:
            self.send_response(307)
            self.send_header("Location", target)
            self.end_headers()
            return
        super().do_GET()

    def log_message(self, *args):
        pass


class CompanionBrowser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        releases = TemporaryDirectory()
        cls.addClassCleanup(releases.cleanup)
        cls.releases = Path(releases.name)
        playwright = sync_playwright().start()
        cls.addClassCleanup(playwright.stop)
        if not Path(playwright.webkit.executable_path).is_file():
            raise RuntimeError("Run 'just companion-test setup' once to install the test browser.")
        cls.browser = playwright.webkit.launch()
        cls.addClassCleanup(cls.browser.close)
        cls.server = preview["PreviewServer"](("127.0.0.1", 0), Handler)
        cls.addClassCleanup(cls.server.server_close)
        cls.origin = f"http://127.0.0.1:{cls.server.server_address[1]}"
        cls.url = cls.origin + "/ride/"
        Thread(target=cls.server.serve_forever, daemon=True).start()
        cls.addClassCleanup(cls.server.shutdown)

    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.publish("original")
        self.context = self.browser.new_context(
            viewport={"width": 390, "height": 844}, locale="en-US", has_touch=True, is_mobile=True
        )
        self.addCleanup(self.context.close)
        self.context.set_default_timeout(5000)
        self.errors = []
        self.context.on("weberror", lambda error: self.errors.append(str(error.error)))
        self.page = self.context.new_page()

    def tearDown(self):
        self.assertEqual(self.errors, [])

    def publish(self, version, *, broken=False, map_token="", demo=False):
        # Each deployment is complete before switching the server's file map.
        release = self.releases / version
        output = release / "Companion/dist"
        if not output.exists():
            # Only test builds expose module namespaces to the fixture and model checks.
            with TemporaryDirectory(dir=APP) as tmp:
                source = Path(tmp) / "src"
                shutil.copytree(APP / "src", source)
                index = source / "index.html"
                modules = ["forecast", "gpx", "position", "storage", "track"]
                imports = "".join(f'import * as {name}Module from "./lib/{name}.ts";' for name in modules)
                imports += 'import * as locationModule from "./state/location.svelte.ts";'
                imports += 'import { ride as app } from "./state/ride.svelte.ts";'
                exports = "app, location: locationModule, " + ", ".join(f"{name}: {name}Module" for name in modules)
                if demo:
                    imports += 'import { clock, demoRide } from "#ride-runtime";'
                    exports += ', clock, demoRide'
                bridge = f'<script type="module">{imports}window.rideTest = {{{exports}}}</script>'
                html = index.read_text().replace("<title>", f"<title>{version} ")
                index.write_text(html.replace("</body>", bridge + "</body>"))
                build(output, source, map_token=map_token, demo=demo)
            if broken:
                next(output.glob("*.css")).write_text("/* wrong version */")
        app = preview["app_files"](release)
        files = {"/ride" + name: path for name, path in app.items()}
        # Outside the worker scope so tests can observe activation after closing the app.
        observer = self.root / "observer.html"
        observer.write_text("<title>Observer</title>")
        files["/observer.html"] = observer.read_bytes()
        if demo:
            self.server.files.update({"/demo" + name: path for name, path in app.items()})
        else:
            self.server.files = files

    def test_demo_uses_no_device_location_or_saved_ride(self):
        page = self.page
        self.open_ride("waypoints/route-notes.gpx")
        page.evaluate("localStorage.setItem('gpeeks-companion:appearance', 'dark')")
        page.evaluate("localStorage.setItem('gpeeks-companion:location-off', '1')")
        self.publish("demo", demo=True)
        demo = self.context.new_page()
        demo.add_init_script("""{
            window.touched = [];
            for (const [obj, keys] of [
                [navigator, ['permissions', 'geolocation', 'storage', 'serviceWorker']],
                [window, ['indexedDB', 'localStorage']]
            ]) {
                for (const key of keys) Object.defineProperty(obj, key, {
                    get() { touched.push(key); throw Error(key); }
                });
            }
        }""")
        demo.goto(self.origin + "/demo/")
        expect(demo.locator("#ride-title")).to_have_text("Cutoffs and stops", timeout=2000)
        expect(demo.locator("#replace")).to_be_visible()
        expect(demo.locator("#reload")).to_be_hidden()
        demo.locator("#settings").tap()
        expect(demo.get_by_role("radio", name="System")).to_be_checked()
        demo.get_by_role("radio", name="Light").check()
        demo.get_by_label("Track distance limit").select_option("500")
        demo.keyboard.press("Escape")
        demo.locator("#timeline").tap()
        expect(demo.locator("#gps-accuracy")).to_have_text("6 m")
        demo.locator("#alarm-open").tap()
        expect(demo.locator("#set-alarm")).to_have_text("Preview only")
        expect(demo.locator("#alarm-sheet a[href]")).to_have_count(0)
        self.assertEqual(demo.evaluate("touched"), [])
        self.assertEqual(page.evaluate("localStorage.getItem('gpeeks-companion:appearance')"), "dark")
        page.goto(self.url + "?demo=1")
        self.expect_ride(page, "route-notes.gpx")
        expect(page.locator("#replace")).to_be_visible()

    def test_simulator_controls_drive_the_timeline(self):
        self.publish("sim", demo=True)
        page = self.page
        page.goto(self.origin + "/demo/")
        page.locator("#timeline").tap()
        toggle = page.locator("#sim-toggle")
        panel = page.locator("#sim-panel")
        expect(panel).to_be_hidden()
        toggle.tap()
        expect(panel).to_be_in_viewport(ratio=1)
        here = page.locator("#here")
        expect(here).to_contain_text("10.0 km left")
        start = page.evaluate("rideTest.clock.now()")
        position = page.locator("#sim-distance")
        initial = float(position.input_value())
        page.locator("#sim-rate").select_option("60")
        play = page.locator("#sim-play")
        play.tap()
        toggle.tap()
        expect(panel).to_be_hidden()
        page.wait_for_function("rideTest.clock.now() > " + str(start + 5))
        toggle.tap()
        play.tap()
        expect(play).to_have_text("Play")
        self.assertGreater(float(position.input_value()), initial)
        paused = page.evaluate("rideTest.clock.now()")
        page.locator("#sim-next").tap()
        expect(here).to_contain_text("Planned break")
        self.assertEqual(page.evaluate("rideTest.clock.now()"), paused)
        page.locator("#sim-next").tap()
        expect(here).to_contain_text("Reached")
        position.evaluate("""el => {
            el.value = 30000;
            el.dispatchEvent(new Event('input'));
        }""")
        expect(page.locator("#trip-distance")).to_contain_text("30.0")
        signal = page.locator("#sim-signal")
        accuracy = page.locator("#sim-accuracy")
        signal.select_option("off")
        expect(here).to_contain_text("Off track")
        signal.select_option("lost")
        expect(accuracy).to_be_disabled()
        expect(page.locator("#gps-notice")).to_contain_text("GPS unavailable")
        signal.select_option("track")
        accuracy.select_option("120")
        expect(page.locator("#gps-notice")).to_contain_text("Low GPS accuracy")
        page.locator("#sim-reset").tap()
        expect(page.locator("#gps-notice")).to_be_hidden()
        expect(here).to_contain_text("10.0 km left")
        self.assertEqual(page.evaluate("rideTest.clock.now()"), start)
        self.assertEqual(float(position.input_value()), initial)
        page.locator("#sim-close").tap()
        expect(panel).to_be_hidden()

    def test_simulator_custom_file_rewind_and_drag(self):
        self.publish("sim", demo=True)
        page = self.page
        page.goto(self.origin + "/demo/")
        with page.expect_file_chooser() as picker:
            page.locator("#replace").tap()
        picker.value.set_files(FIXTURES / "tracks/no-elevation.gpx")
        self.expect_ride(page, "no-elevation.gpx")
        page.locator("#timeline").tap()
        toggle = page.locator("#sim-toggle")
        panel = page.locator("#sim-panel")
        box = toggle.bounding_box()
        page.mouse.move(box["x"] + 20, box["y"] + 20)
        page.mouse.down()
        page.mouse.move(42, 680, steps=8)
        page.mouse.up()
        expect(panel).to_be_hidden()
        self.assertLess(toggle.bounding_box()["x"], 60)
        toggle.tap()
        expect(panel).to_be_in_viewport(ratio=1)
        page.locator("#sim-next").tap()
        expect(page.locator("#here")).to_contain_text("Finished!")
        expect(page.locator("#sim-play")).to_be_disabled()
        page.locator("#sim-distance").evaluate("""el => {
            el.value = 0;
            el.dispatchEvent(new Event('input'));
        }""")
        expect(page.locator("#sim-play")).to_be_enabled()
        expect(page.locator("#here")).to_contain_text("To waypoint")
        page.set_viewport_size({"width": 320, "height": 500})
        expect(panel).to_be_in_viewport(ratio=1)
        page.keyboard.press("Escape")
        expect(panel).to_be_hidden()
        expect(page.locator("#ride-timeline")).to_be_visible()
        page.keyboard.press("Escape")
        page.locator("#timeline").tap()
        toggle.tap()
        expect(panel).to_be_visible()
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")

    def test_demo_clock_positions_and_signal_loss(self):
        self.publish("demo", demo=True)
        page = self.page
        page.clock.install()
        page.goto(self.origin + "/demo/")
        page.locator("#timeline").tap()
        expect(page.locator("#here")).to_contain_text("10.0 km left")
        start = page.evaluate("rideTest.clock.now()")
        eta = page.locator("#trip-time").inner_text()
        # The sample is paused. Device time must not age its fix or advance its ETA.
        page.clock.fast_forward(120_000)
        expect(page.locator("#gps-notice")).to_be_hidden()
        self.assertEqual(page.evaluate("rideTest.clock.now()"), start)
        self.assertEqual(page.locator("#trip-time").inner_text(), eta)
        page.evaluate("rideTest.demoRide.advance(31)")
        expect(page.locator("#gps-notice")).to_contain_text("out of date")
        page.evaluate("""() => {
            const { demoRide } = rideTest;
            demoRide.advance(569);
            demoRide.fix({latitude: 53.0555, longitude: 13.09});
        }""")
        expect(page.locator("#gps-notice")).to_be_hidden()
        expect(page.locator("#trip-time")).not_to_have_text(eta)
        self.assertEqual(page.evaluate("rideTest.location.currentPosition.state.timestamp"), start + 600)
        page.locator("#pace").tap()
        page.get_by_role("button", name="Apply from here").tap()
        self.assertEqual(page.evaluate("rideTest.app.currentSession.speedChanges.at(-1).now"), start + 600)
        page.evaluate("rideTest.demoRide.fix({latitude:53.0555, longitude:13.093})")
        expect(page.locator("#here")).to_contain_text("Off track")
        page.evaluate("rideTest.demoRide.fix({latitude:53.0555, longitude:13.09, accuracy:120})")
        expect(page.locator("#gps-notice")).to_contain_text("Low GPS accuracy")
        page.evaluate("rideTest.demoRide.fail()")
        expect(page.locator("#gps-notice")).to_contain_text("GPS unavailable")
        page.evaluate("rideTest.demoRide.fix({latitude:53.1455, longitude:13.09})")
        expect(page.locator("#here")).to_contain_text("Planned break")
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        self.assertEqual(page.evaluate("rideTest.clock.now()"), start)
        self.assertEqual(page.evaluate("rideTest.app.currentSession.speedChanges.length"), 0)

    def test_preview_serves_the_package_only(self):
        client = self.context.request
        manifest = client.get(self.url + "manifest.webmanifest?v=1")
        self.assertEqual(manifest.headers["content-type"], "application/manifest+json")
        self.assertEqual(manifest.json()["start_url"], "./")
        head = client.head(self.url + "sw.js")
        self.assertIn("javascript", head.headers["content-type"])
        self.assertEqual(head.headers["cache-control"], "no-store")
        self.assertEqual(head.body(), b"")
        self.assertEqual(int(head.headers["content-length"]), len(client.get(self.url + "sw.js").body()))
        for name in ("CONCEPT.md", "README.md", "build.py", "unknown.js"):
            self.assertEqual(client.get(self.url + name).status, 404, name)

    def test_preview_serves_new_bundles_without_restarting(self):
        # Run the real watcher against an isolated, cheap build recipe.
        source = self.root / "Companion/src"
        source.mkdir(parents=True)
        (source / "index.html").write_text("first")
        (source.parent / ".env.local").write_text("private")
        (self.root / "Justfile").write_text(
            "companion-build:\n    mkdir -p Companion/dist\n    cp Companion/src/* Companion/dist/\n"
        )
        runner = preview["Preview"](False, self.root)
        runner.attach(self.server)
        self.addCleanup(runner.watcher.join)
        self.addCleanup(runner.stop.set)
        client = self.context.request
        self.page.goto(self.origin)
        self.assertEqual(self.page.locator("body").inner_text(), "first")
        (source / "index-new.js").write_text("second")
        # Wait for the watched build to replace the first snapshot.
        self.page.evaluate("""async () => {
            for (let i = 0; i < 50; i++) {
                if ((await fetch('/index-new.js')).ok) return;
                await new Promise(resolve => setTimeout(resolve, 100));
            }
            throw Error('New bundle unavailable');
        }""")
        self.assertEqual(client.get(self.origin + "/index-new.js").text(), "second")
        self.assertEqual(client.get(self.origin + "/.env.local").status, 404)

    def test_gpx_parity_with_mac(self):
        expected = json.loads((ROOT / "Tests/GPXFixtures.json").read_text())
        paths = sorted(
            path.as_posix()
            for path in (file.relative_to(FIXTURES) for file in FIXTURES.rglob("*.gpx"))
            if path.parts[0] != "large"
        )
        self.assertEqual(paths, sorted(expected))
        self.page.goto(self.url)
        # Pass original bytes through the browser's File API, including BOMs and binary files.
        self.page.evaluate("""() => {
            const files = document.createElement('input');
            files.type = 'file';
            files.multiple = true;
            document.body.append(files);
        }""")
        files = self.page.locator("input[multiple]")
        files.set_input_files([FIXTURES / path for path in paths])
        results = files.evaluate("""async input => {
            const { readGPX } = window.rideTest.gpx;
            const { RideSession } = window.rideTest.forecast;
            const rows = [];
            for (const file of input.files) {
                // The Swift fixture suite pins the same waypoint limit.
                const t = await readGPX(file, {waypointLimit: 250});
                const plan = t && new RideSession(t).plan;
                rows.push([file.name, t && {
                    plan: plan && {
                        moving: plan.finish.moving, elapsed: plan.finish.elapsed,
                        arrivals: plan.waypoints.map(w => w.elapsed),
                        margins: [...plan.waypoints, plan.finish].map(w => w.margin)
                    },
                    points: t.points.length, waypoints: t.waypoints.length, kind: t.kind,
                    hasLine: t.hasLine, km: t.totalDistance / 1000, heights: t.hasElevation,
                    segments: t.segments.map(segment => segment.length),
                    ascent: t.ascent, descent: t.descent,
                    kinds: t.waypoints.map(w => w.kind),
                    waypointKm: t.waypoints.map(w => w.distance === null ? null : w.distance / 1000)
                }]);
            }
            return rows;
        }""")
        self.assertEqual(len(results), len(paths))
        plans = {}
        for path, (name, summary) in zip(paths, results):
            with self.subTest(file=path):
                self.assertEqual(name, Path(path).name)
                row = expected[path]
                if "error" in row:
                    self.assertIsNone(summary)
                else:
                    self.assertIsNotNone(summary)
                    plans[path] = summary["plan"]
                    self.assertEqual(summary["points"], row["points"])
                    self.assertEqual(summary["waypoints"], row.get("waypoints", 0))
                    self.assertEqual(summary["kind"], row.get("kind", "track"))
                    self.assertEqual(summary["hasLine"], row.get("hasLine", True))

                    self.assertEqual(summary["segments"], row.get("segments", [row["points"]]))
                    self.assertEqual(summary["heights"], row.get("heights", True))
                    self.assertAlmostEqual(summary["km"], row["km"], delta=max(0.02, row["km"] * 0.005))
                    for key in ("kinds", "ascent", "descent"):
                        if key in row:
                            self.assertEqual(summary[key], row[key])
                    if "waypointKm" in row:
                        for actual, km in zip(summary["waypointKm"], row["waypointKm"], strict=True):
                            if km is None:
                                self.assertIsNone(actual)
                            else:
                                self.assertAlmostEqual(actual, km, delta=max(0.02, km * 0.005))

        if self.compare_swift:
            # Compare the two implementations directly, without storing generated expectations.
            with TemporaryDirectory() as directory:
                report = Path(directory) / "times.json"
                report.write_text(json.dumps(plans, allow_nan=False))
                subprocess.run(
                    ["just", "test", "--filter", "FixtureFilesTests"],
                    cwd=ROOT,
                    env={**os.environ, "GPEEKS_COMPANION_TIMES": str(report)},
                    check=True,
                )

    compare_swift = False

    @staticmethod
    def show_map_dialog(page):
        # Exercise the map in isolation. The dashboard preview is read-only.
        page.locator("#map-view").evaluate("dialog => dialog.showModal()")
        expect(page.locator("#map-view #map-stage")).to_be_visible()

    @staticmethod
    def expect_ride(page, filename):
        page.wait_for_function("name => window.rideTest?.app.currentRide?.filename === name", arg=filename)
        expect(page.locator("#dashboard")).to_be_visible()

    def open_ride(self, path):
        page = self.page
        if page.url != self.url:
            page.goto(self.url)
        page.set_input_files("#file", FIXTURES / path)
        self.expect_ride(page, Path(path).name)
        return page.evaluate("""async () => {
            const { currentRide } = window.rideTest.app;
            const { points, segments, ...ride } = currentRide;
            return ride;
        }""")

    def test_gpx_parity_text_and_encodings(self):
        for name in ("latin1", "utf16", "utf8-bom", "misleading-declaration", "comments", "cdata"):
            with self.subTest(name=name):
                ride = self.open_ride(f"files/{name}.gpx")
                self.assertEqual(ride["name"], "Umlauts äöü")
                first = "Café <Müller> & Co" if name == "cdata" else "Café Müller"
                self.assertEqual([w["name"] for w in ride["waypoints"]], [first, "Mountain Pass"])
        ride = self.open_ride("waypoints/route-notes.gpx")
        self.assertIn("2.5 bar & <no> mudguards\n\n- lights charged", ride["notes"])
        self.assertEqual(ride["settings"]["start"], "2027-07-23T06:00:00+02:00")
        names = self.open_ride("waypoints/names.gpx")["waypoints"]
        self.assertEqual(names[0]["name"], "Waypoint 1")
        self.assertEqual(names[3]["note"], "A note\nof two lines")
        self.assertEqual(names[10]["name"], "x" * 300)

    def test_gpx_parity_xml_boundaries(self):
        ride = self.open_ride("files/xml-route-names.gpx")
        self.assertEqual(ride["name"], "Example </name> text")
        self.assertIsNone(self.open_ride("files/xml-metadata-boundaries.gpx")["settings"])
        self.assertEqual(self.open_ride("files/xml-height-boundaries.gpx")["maxElevation"], 500)
        first = self.open_ride("files/xml-waypoint-fields.gpx")["waypoints"][0]
        self.assertEqual(first["symbol"], "Food")
        for field in ("elevation", "note", "cutoff"):
            self.assertIsNone(first[field])

    def test_gpx_parity_plan(self):
        ride = self.open_ride("files/settings.gpx")
        self.assertEqual(ride["notes"], "")
        plan = ride["settings"]
        self.assertEqual(plan["sport"], "cycling")
        self.assertTrue(plan["dayNight"])
        self.assertEqual(
            [
                plan[k]
                for k in ("power", "mass", "bike", "maxSpeed", "pauseMinutes", "fatigue", "offset")
            ],
            [210, 78.5, "road", 60, 10, 2.5, -1.5],
        )
        hiking = self.open_ride("files/settings-hiking.gpx")["settings"]
        self.assertEqual(
            (hiking["sport"], hiking["flatSpeed"], hiking["climbRate"]), ("hiking", 4.5, 350)
        )
        self.assertNotIn("power", hiking)
        mixed = self.open_ride("waypoints/cutoffs-mixed-offsets.gpx")
        self.assertEqual(mixed["settings"]["cutoff"], "2027-07-24T04:00:00Z")
        self.assertEqual(mixed["waypoints"][1]["cutoff"], "2027-07-23T02:00:00-04:00")
        odd = self.open_ride("files/settings-odd.gpx")["settings"]
        self.assertFalse(odd["dayNight"])
        self.assertIsNone(odd["start"])
        self.assertEqual(odd["unreadableStart"], "soon")
        self.assertIsNone(odd["power"])
        ride = self.open_ride("waypoints/cutoffs-unreadable.gpx")
        self.assertIsNone(ride["settings"]["cutoff"])
        self.assertEqual(ride["settings"]["unreadableCutoff"], "Sat noon")
        self.assertEqual(
            [w["cutoff"] for w in ride["waypoints"]], [None, None, "2027-07-23T09:00:00+02:00"]
        )
        self.assertEqual(ride["waypoints"][1]["unreadableCutoff"], "2027-07-23T08:00:00")
        ride = self.open_ride("waypoints/cutoffs-and-stops.gpx")
        self.assertEqual([w["stop"] for w in ride["waypoints"]], [None, 2700, None, 28800, None, None])
        self.assertEqual(len(ride["legs"]), 6)
        stages = self.open_ride("waypoints/stages.gpx")["waypoints"]
        self.assertEqual([w["endsStage"] for w in stages], [True, True, False, False, True])

    def test_gpx_parity_legs(self):
        ride = self.open_ride("waypoints/side-panel.gpx")
        spring, hidden, bench, oak, summit_pass, top, shop = ride["waypoints"]
        self.assertEqual(spring["note"], "Tap behind the chapel")
        self.assertEqual(spring["stop"], 600)
        self.assertTrue(hidden["hidden"])
        self.assertEqual(bench["symbol"], "Mystery")
        self.assertIsNone(oak["symbol"])
        self.assertEqual(summit_pass["cutoff"], "2027-07-23T12:00:00+02:00")
        self.assertEqual(top["kind"], "checkpoint")
        self.assertIsNone(shop["distance"])
        legs = ride["legs"]
        self.assertEqual([round(x["distance"] / 1000, 1) for x in legs], [1.5, 1.5, 1, 0.8, 0.2, 10])
        self.assertEqual([x["ascent"] for x in legs], [105, 105, 70, 56, 14, 350])
        self.assertEqual(legs[-1]["descent"], 350)
        self.assertAlmostEqual(sum(x["distance"] for x in legs), ride["totalDistance"])
        ends = self.open_ride("waypoints/at-the-ends.gpx")
        self.assertEqual(len(ends["legs"]), 1)
        self.assertEqual(len(ends["waypoints"]), 4)
        self.assertFalse(self.open_ride("tracks/no-elevation.gpx")["legs"][0]["hasElevation"])
        self.assertEqual(self.open_ride("tracks/standing-still.gpx")["legs"], [])
        self.assertLess(self.open_ride("tracks/noisy-flat-20km.gpx")["ascent"], 20)
        off = self.open_ride("waypoints/off-track.gpx")
        self.assertEqual(len(off["legs"]), 5)  # The Mac default includes the first four.

    def test_gpx_parity_missing_heights_and_segment_boundaries(self):
        # The second segment starts at the same track distance, 160 m higher.
        ride = self.open_ride("tracks/two-segments.gpx")
        boundary = self.page.evaluate("""async () => {
            const { currentRide: ride } = window.rideTest.app;
            const { sectionStats } = window.rideTest.track;
            const [a, b] = ride.segments;
            const end = a.at(-1).distance;
            return [end, b[0].distance, sectionStats(ride.points, 0, end).ascent];
        }""")
        self.assertAlmostEqual(boundary[0], ride["totalDistance"] / 2)
        self.assertEqual(boundary[0], boundary[1])
        self.assertEqual(boundary[2], 160)
        huge = self.open_ride("broken/huge-numbers.gpx")
        self.assertEqual((huge["minElevation"], huge["maxElevation"]), (100, 500))
        partial = self.open_ride("tracks/partial-elevation.gpx")
        self.assertAlmostEqual(partial["ascent"], 400, delta=10)

    def test_waypoint_extension_precedence_and_foreign_fields(self):
        self.page.goto(self.url)
        xml = """<gpx xmlns:x="urn:gpeeks:gpx:1">
            <metadata><extensions><x:notes>inherited prefix</x:notes>
              <x:settings xmlns:x="urn:gpeeks:gpx:1" start="  " cutoff="  Friday  "/></extensions></metadata>
            <wpt lat="0" lon="0"><name>Tap · Stop 5 min</name><sym>Food</sym>
              <cmt>Stop 8 min; Cut-off 2027-01-01T04:30:00Z</cmt>
              <extensions><own:waypoint xmlns:own="urn:gpeeks:gpx:1" kind="water" stop="5"
                sym="Drinking Water" label=" · Stop 5 min" cutoff="bad" hidden="true"/></extensions>
            </wpt>
            <wpt lat="0" lon="0"><name>CAUTION</name><cmt>Stop 12 min</cmt>
              <extensions><outer><x:waypoint xmlns:x="urn:gpeeks:gpx:1" kind="shop"/></outer></extensions>
            </wpt>
            <rte><rtept lat="0" lon="0"/><rtept lat="1" lon="0"/></rte></gpx>"""
        ride = self.page.evaluate("async xml => window.rideTest.gpx.parseGPX(xml)", xml)
        self.assertEqual(ride["notes"], "")
        self.assertIsNone(ride["settings"]["unreadableStart"])
        self.assertEqual(ride["settings"]["unreadableCutoff"], "Friday")
        tap, warning = ride["waypoints"]
        self.assertEqual((tap["name"], tap["symbol"], tap["kind"]), ("Tap", "Drinking Water", "water"))
        self.assertEqual(tap["stop"], 300)
        self.assertTrue(tap["hidden"])
        self.assertEqual(tap["cutoff"], "2027-01-01T04:30:00Z")
        self.assertEqual((warning["stop"], warning["kind"]), (720, "danger"))

    def test_gpx_parity_planned_times(self):
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        plan = self.page.evaluate("async () => window.rideTest.app.currentSession.plan")
        first, lunch, second, hotel, late, finish = plan["waypoints"]
        self.assertEqual(
            [p["state"] for p in (first, second, late, finish)], ["ok", "tight", "late", "ok"]
        )
        self.assertEqual(lunch["stops"], 0)
        self.assertEqual(lunch["departure"] - lunch["arrival"], 45 * 60)
        self.assertEqual(hotel["stops"], 45 * 60)
        self.assertEqual(finish["stops"], (45 + 480) * 60)
        self.assertAlmostEqual(finish["elapsed"], finish["moving"] * (1 + 5 / 60) + finish["stops"])
        self.assertEqual(plan["critical"]["id"], late["id"])
        self.open_ride("waypoints/finish-cutoff.gpx")
        finish = self.page.evaluate("async () => window.rideTest.app.currentSession.plan.finish")
        self.assertAlmostEqual(finish["margin"], 36000 - finish["elapsed"], places=5)
        self.assertGreater(finish["margin"], 0)
        self.open_ride("tracks/line-10km.gpx")
        result = self.page.evaluate("""async () => {
            const { currentSession: session } = window.rideTest.app;
            const climb = session.forecast({distance: 2000, now: 100});
            const manual = session.forecast({distance: 2000, now: 100, speed: 20});
            return [session.plan.finish, climb.finish, manual.finish];
        }""")
        planned, climb, manual = result
        self.assertIsNone(planned["arrival"])
        self.assertGreater(planned["elapsed"], climb["elapsed"])
        self.assertGreater(climb["elapsed"], manual["elapsed"])

    def test_speed_changes_apply_from_here(self):
        self.open_ride("tracks/no-elevation.gpx")
        result = self.page.evaluate("""async () => {
            const { currentSession: s, currentRide: ride } = window.rideTest.app;
            const start = {distance: 0, now: 1000};
            const before = s.forecast(start);
            const first = s.applySpeed('30', start);
            const slower = s.applySpeed('28,5', {distance: 2000, now: 1240});
            const preview = s.forecast({distance: 2000, now: 1240, speed: 30});
            const after = s.forecast({distance: 2000, now: 1240});
            const later = s.applySpeed(30, {distance: 4850, now: 1600});
            const finish = s.forecast({distance: ride.totalDistance, now: 3000});
            const invalid = ['', '0', '-1', '28.51', '100', '28 km/h', Infinity].map(speed => {
                try { s.applySpeed(speed, start); return false; }
                catch (e) { return e instanceof RangeError; }
            });
            return {before, first, slower, preview, after, later, finish, invalid, changes: s.speedChanges};
        }""")
        self.assertIsNone(result["before"])
        eta = result["first"]["finish"]["arrival"]
        self.assertAlmostEqual(result["preview"]["finish"]["arrival"], eta)
        self.assertEqual(result["slower"], result["after"])
        # 2.85 km took 360 s instead of 342 s. Going back to 30 must keep the lost 18 s.
        self.assertAlmostEqual(result["later"]["finish"]["arrival"], eta + 18)
        self.assertEqual([x["speed"] for x in result["changes"]], [30, 28.5, 30])
        self.assertTrue(all(result["invalid"]))
        self.assertEqual(result["finish"]["finish"]["elapsed"], 0)
        self.assertEqual(result["finish"]["finish"]["arrival"], 3000)

    def test_finish_needs_no_speed_or_remaining_wait(self):
        self.open_ride("tracks/no-elevation.gpx")
        result = self.page.evaluate("""async () => {
            const { currentSession: session, currentRide: ride } = window.rideTest.app;
            const atFinish = {distance: ride.totalDistance, now: 3000, departure: 3200};
            const forecast = session.forecast(atFinish);
            try { session.applySpeed(28, atFinish); } catch (e) {
                if (!(e instanceof RangeError)) throw e;
            }
            return [forecast, session.speedChanges];
        }""")
        forecast, changes = result
        self.assertIsNotNone(forecast)
        self.assertEqual(forecast["finish"]["elapsed"], 0)
        self.assertEqual(forecast["finish"]["arrival"], 3000)
        self.assertEqual(changes, [])

    def test_live_stops_and_midnight(self):
        self.page.goto(self.url)
        result = self.page.evaluate("""async () => {
            const { RideSession } = window.rideTest.forecast;
            const ride = {
                points: [], totalDistance: 30000, settings: {pauseMinutes: 10, cutoff: '2027-07-24T01:00:00Z'},
                waypoints: [
                    {id: 1, distance: 5000, stop: 900, cutoff: '2027-07-24T01:30:00+02:00'},
                    {id: 2, distance: 10000, stop: 300, hidden: true},
                    {id: 3, distance: 15000, cutoff: '2027-07-24T00:10:00Z'},
                    {id: 4, distance: 15000, stop: 600, cutoff: '2027-07-24T00:05:00Z'},
                    {id: 5, distance: 30000, stop: 7200},
                    {id: 6, distance: null, stop: 7200}
                ]
            };
            const s = new RideSession(ride);
            const now = Date.parse('2027-07-23T23:00:00Z') / 1000;
            const start = s.applySpeed(30, {distance: 0, now});
            const halt = s.forecast({distance: 0, now: now + 600, approximate: true});
            const at = {distance: 5000, now: now + 1200};
            const unknown = s.forecast(at);
            const remaining = s.forecast({...at, departure: start.next.departure});
            const overrun = s.forecast({...at, now: now + 1800, departure: start.next.departure});
            const through = s.forecast({distance: 5500, now: now + 660});
            const preview = s.forecast({...at, departure: at.now + 1800});
            return {start, halt, unknown, remaining, overrun, through, preview, again: s.forecast(at)};
        }""")
        start = result["start"]
        self.assertEqual(start["next"]["margin"], 1200)
        self.assertEqual(start["next"]["state"], "ok")
        self.assertEqual(start["finish"]["elapsed"], 3600 + 1800)
        self.assertEqual(start["finish"]["margin"], 1800)
        self.assertEqual(len(start["waypoints"]), 5)
        self.assertEqual(start["waypoints"][2]["arrival"], start["waypoints"][3]["arrival"])
        self.assertEqual(start["critical"]["id"], 4)
        self.assertEqual(start["critical"]["margin"], 900)
        self.assertEqual(result["halt"]["critical"]["margin"], 300)
        self.assertTrue(result["halt"]["approximate"])
        self.assertTrue(result["unknown"]["approximate"])
        self.assertEqual(result["unknown"]["finish"]["elapsed"], 3000 + 900)
        self.assertEqual(result["remaining"]["finish"]["arrival"], start["finish"]["arrival"])
        self.assertEqual(result["overrun"]["finish"]["arrival"], start["finish"]["arrival"] + 300)
        self.assertEqual(result["through"]["finish"]["arrival"], start["finish"]["arrival"] - 900)
        self.assertEqual(result["preview"]["critical"]["margin"], -600)
        self.assertEqual(result["preview"]["critical"]["state"], "late")
        self.assertEqual(result["unknown"], result["again"])

    def test_segments_and_coordinates(self):
        self.page.goto(self.url)
        a = '<trkpt lat="-90" lon="180"/>'
        b = '<trkpt lat="90" lon="-180"/>'
        track = f"<trk><trkseg>{a}{b}</trkseg></trk>"
        invalid = [
            f"<!DOCTYPE gpx><gpx>{track}</gpx>",
            f"<gpx><extensions>{track}</extensions></gpx>",
            f'<gpx><trk xmlns="urn:other"><trkseg>{a}{b}</trkseg></trk></gpx>',
        ]
        for value in ("", " ", "NaN", "0x10", "90.1", "-91"):
            invalid.append(f'<gpx><rte><rtept lat="{value}" lon="0"/></rte></gpx>')
        invalid.append('<gpx><rte><rtept lat="0" lon="-180.1"/></rte></gpx>')
        valid = f'<gpx><wpt lat="0" lon="1"/>{track}</gpx>'
        results = self.page.evaluate(
            """async cases => {
            const { parseGPX } = window.rideTest.gpx;
            return cases.map(xml => parseGPX(xml));
        }""",
            [valid, *invalid],
        )
        self.assertEqual(len(results[0]["points"]), 2)
        self.assertEqual(len(results[0]["waypoints"]), 1)
        for xml, result in zip(invalid, results[1:]):
            self.assertIsNone(result, xml)

    def test_only_a_continuous_line_can_replace_the_current_ride(self):
        page = self.page
        page.goto(self.url)
        with page.expect_file_chooser() as picker:
            page.get_by_role("button", name="Open GPX").click()
        picker.value.set_files(FIXTURES / "tracks/route.gpx")
        self.expect_ride(page, "route.gpx")
        expect(page.locator("#ride-points b")).to_have_text("0")
        self.assertEqual(page.evaluate("rideTest.app.currentRide.points.length"), 11)
        page.set_input_files("#file", [])  # Cancel.
        self.expect_ride(page, "route.gpx")

        point = '<trkseg><trkpt lat="3" lon="4"/></trkseg>'
        singletons = {
            "name": "gap.gpx",
            "mimeType": "application/gpx+xml",
            "buffer": f"<gpx><trk>{point}{point}</trk></gpx>".encode(),
        }
        for file in (FIXTURES / "tracks/one-point.gpx", singletons, FIXTURES / "broken/truncated.gpx"):
            page.set_input_files("#file", file)
            expect(page.get_by_role("dialog", name="Cannot open GPX")).to_be_visible()
            self.expect_ride(page, "route.gpx")
            self.assertEqual(page.evaluate("async () => window.rideTest.app.currentRide.kind"), "route")
            page.keyboard.press("Escape")
        page.set_input_files("#file", FIXTURES / "waypoints/finish-at-the-top.gpx")
        self.expect_ride(page, "finish-at-the-top.gpx")
        expect(page.locator("#ride-points b")).to_have_text("1")
        self.assertEqual(page.evaluate("rideTest.app.currentRide.points.length"), 101)
        expect(page.get_by_role("button", name="Replace GPX")).to_be_enabled()

    def test_read_failure_and_retry_of_same_file(self):
        page = self.page
        page.goto(self.url)
        page.evaluate("""() => {
            const read = FileReader.prototype.readAsText;
            FileReader.prototype.readAsText = function() {
                FileReader.prototype.readAsText = read;
                this.dispatchEvent(new Event('error'));
            };
        }""")
        file = FIXTURES / "tracks/two-points.gpx"
        page.set_input_files("#file", file)
        expect(page.get_by_role("dialog")).to_contain_text("downloaded")
        with page.expect_file_chooser() as picker:
            page.get_by_role("button", name="Choose another file").click()
        picker.value.set_files(file)
        expect(page.locator("#ride-title")).to_have_text("Two points")
        expect(page.locator("#file")).to_have_value("")

    def test_long_filename_is_plain_text_and_stays_on_screen(self):
        page = self.page
        page.set_viewport_size({"width": 320, "height": 568})
        page.emulate_media(color_scheme="dark")
        page.goto(self.url)
        name = "<b>" + "x" * 140 + ".gpx"
        page.set_input_files(
            "#file",
            {
                "name": name,
                "mimeType": "application/gpx+xml",
                "buffer": (FIXTURES / "tracks/long-600km.gpx").read_bytes(),
            },
        )
        self.expect_ride(page, name)
        self.assertEqual(page.evaluate("rideTest.app.currentRide.points.length"), 6001)
        expect(page.locator("#ride-points b")).to_have_text("0")
        page.locator("#timeline").tap()
        expect(page.locator("#ride-name")).to_have_text(name)
        self.assertTrue(page.locator("main").evaluate("el => el.scrollWidth <= el.clientWidth"))

    def test_rotation_preserves_the_open_dialog(self):
        page = self.page
        page.goto(self.url)
        page.locator("#location").click()
        page.set_viewport_size({"width": 844, "height": 390})
        upright = page.get_by_role("dialog", name="Turn your phone upright")
        expect(upright).to_be_visible()
        page.keyboard.press("Escape")
        expect(upright).to_be_visible()
        page.set_viewport_size({"width": 320, "height": 568})
        expect(upright).to_be_hidden()
        page.get_by_role("button", name="Close location").click()
        expect(page.get_by_role("button", name="Open GPX")).to_be_in_viewport()

    def position_scenario(self, path, scenario):
        self.open_ride(path)
        return self.page.evaluate(
            """async () => {
            const { currentSession: session, currentRide: ride } = window.rideTest.app;
            const { RidePosition } = window.rideTest.position;
            const gps = new RidePosition(session);
            const north = m => m * 180 / (Math.PI * 6371000);
            const fix = (lat, lon, time, accuracy = 8, heading = null) => ({
                timestamp: time * 1000,
                coords: {latitude: lat, longitude: lon, accuracy, heading, speed: 6}
            });
            const move = (point, m, time, accuracy) =>
                gps.update(fix(point.lat + north(m), point.lon, time, accuracy), time);
        """
            + scenario
            + "}"
        )

    def test_position_projects_inside_edges_without_bridging_gaps(self):
        midpoint = self.position_scenario(
            "tracks/two-points.gpx",
            """
            const [a, b] = ride.points;
            const p = gps.update(fix((a.lat + b.lat)/2, a.lon, 100), 100);
            return [p.status, p.distance / ride.totalDistance, p.offset];
        """,
        )
        self.assertEqual(midpoint[0], "on-track")
        self.assertAlmostEqual(midpoint[1], 0.5)
        self.assertAlmostEqual(midpoint[2], 0)
        gap = self.position_scenario(
            "tracks/two-segments.gpx",
            """
            const a = ride.segments[0].at(-1), b = ride.segments[1][0];
            return gps.update(fix((a.lat + b.lat)/2, a.lon, 100), 100);
        """,
        )
        self.assertEqual(gap["status"], "off-track")
        self.assertGreater(gap["offset"], 990)
        crossing = self.position_scenario(
            "tracks/antimeridian.gpx",
            """
            return gps.update(fix(-16.8, -179.9995, 100), 100);
        """,
        )
        self.assertEqual(crossing["status"], "on-track")
        self.assertAlmostEqual(crossing["distance"], 10700, delta=50)

    def test_position_distant_repeated_road_shows_off_track_in_timeline(self):
        page = self.page
        self.mock_ride_location()
        self.open_ride("tracks/same-climb-twice.gpx")
        # A point 600 km south of the repeated base of the climb. Both
        # visits are equally near, but neither is within the track limit.
        page.evaluate("sendFix(54.2705 - 600000 * 180 / (Math.PI * 6371000), 13.09)")
        page.locator("#timeline").tap()
        here = page.locator("#leg-focus #here")
        notice = page.locator("#gps-notice")
        expect(here).to_contain_text("Off track", timeout=1500)
        expect(here).to_contain_text("600,000 m from track")
        expect(here).to_contain_text("605.0 km direct")
        expect(here).to_contain_text("Times are approximate")
        expect(notice).to_be_hidden()
        page.evaluate("sendFix(54.2795, 13.09)")
        expect(notice).to_contain_text("Route position unclear")
        page.evaluate("sendFix(54.2795, 13.093)")
        expect(here).to_contain_text("Off track")
        expect(notice).to_be_hidden()
        page.locator("#rider").tap()
        page.get_by_label("Track distance limit").select_option("250")
        expect(notice).to_contain_text("Route position unclear")

    def test_position_off_track_tie_keeps_progress_on_the_return_leg(self):
        result = self.position_scenario(
            "tracks/same-climb-twice.gpx",
            """
            const here = ride.points[10];
            const back = gps.update(fix(here.lat, here.lon, 100, 5, 180), 100);
            const far = gps.update(fix(here.lat, here.lon + 9, 4000), 4000);
            const poor = gps.update(fix(here.lat, here.lon + 9, 4010, 100), 4010);
            return [back, far, poor];
        """,
        )
        back, far, poor = result
        self.assertEqual(far["status"], "off-track")
        self.assertEqual(far["distance"], back["distance"])
        self.assertEqual(far["target"], back["target"])
        self.assertEqual(poor["status"], "inaccurate")

    def test_position_repeated_road_requires_evidence(self):
        result = self.position_scenario(
            "tracks/same-climb-twice.gpx",
            """
            const here = ride.points[10];
            const unknown = gps.update(fix(here.lat, here.lon, 100), 100);
            const returning = gps.update(fix(here.lat, here.lon, 110, 5, 180), 110);
            const nearby = move(here, -10, 112);
            const afterGap = move(here, -20, 4000);
            return [unknown, returning, nearby, afterGap];
        """,
        )
        unknown, returning, nearby, after_gap = result
        self.assertEqual(unknown["status"], "ambiguous")
        self.assertIsNone(unknown["distance"])
        self.assertAlmostEqual(returning["distance"], 9000, delta=10)
        self.assertGreater(nearby["distance"], returning["distance"])
        self.assertEqual(after_gap["status"], "ambiguous")
        self.assertEqual(after_gap["timestamp"], 112)

    def test_position_break_and_departure(self):
        result = self.position_scenario(
            "waypoints/cutoffs-and-stops.gpx",
            """
            const lunch = ride.waypoints[1];
            session.applySpeed(30, {distance: 0, now: 100});
            const approach = move(lunch, -500, 100);
            const expected = gps.forecast(100).next.departure;
            const arrive = move(lunch, -100, 148);
            const wait = gps.forecast(760).wait;
            const edge = move(lunch, 150, 770);
            const poor = move(lunch, 300, 771, 200);
            const past = move(lunch, 151, 772);
            const drift = move(lunch, 95, 773);
            const through = new RidePosition(session);
            through.update(fix(lunch.lat - north(500), lunch.lon, 100), 100);
            const resumed = through.update(fix(lunch.lat + north(4000), lunch.lon, 3600), 3600);
            return {approach, arrive, edge, poor, past, drift, resumed, wait, expected,
                later: through.forecast(3600), planned: lunch.stop};
        """,
        )
        self.assertEqual(result["approach"]["target"]["name"], "Lunch")
        self.assertIsNone(result["approach"]["at"])
        self.assertEqual(result["wait"], result["expected"] - 760)
        self.assertEqual(result["planned"], 2700)
        for key in ("arrive", "edge", "poor"):
            self.assertEqual(result[key]["at"]["name"], "Lunch")
        self.assertEqual(result["poor"]["status"], "inaccurate")
        for key in ("past", "drift", "resumed"):
            self.assertIsNone(result[key]["at"])
            self.assertEqual(result[key]["target"]["name"], "CP2 tight")
        self.assertEqual(result["later"]["wait"], 0)
        self.assertEqual(result["later"]["next"]["stops"], 0)

    def test_position_custom_radii_and_first_check_during_stop(self):
        result = self.position_scenario(
            "waypoints/cutoffs-and-stops.gpx",
            """
            const [cp, lunch] = ride.waypoints;
            gps.setLimits({arrivalRadiusMeters: 50, breakRadiusMeters: 250, departureBufferMeters: 100});
            const before = move(cp, -65, 50);
            const cpVisit = move(cp, -50, 60);
            const at = move(lunch, -245, 4000);
            const first = new RidePosition(session);
            first.update(fix(lunch.lat, lunch.lon, 5000), 5000);
            const unknown = first.forecast(5000);
            const hold = move(lunch, 350, 4500);
            const leave = move(lunch, 351, 4501);
            return {before,cpVisit,at,unknown,hold,leave};
        """,
        )
        self.assertIsNone(result["before"]["at"])
        self.assertEqual(result["cpVisit"]["at"]["name"], "CP1 easy")
        self.assertEqual(result["at"]["at"]["name"], "Lunch")
        self.assertEqual(result["unknown"]["wait"], 0)
        self.assertTrue(result["unknown"]["approximate"])
        self.assertEqual(result["hold"]["at"]["name"], "Lunch")
        self.assertIsNone(result["leave"]["at"])

    def test_position_off_track_quality_and_finish(self):
        result = self.position_scenario(
            "waypoints/cutoffs-and-stops.gpx",
            """
            const lunch = ride.waypoints[1], end = ride.points.at(-1);
            const east = m => lunch.lon + north(m) / Math.cos(lunch.lat * Math.PI / 180);
            move(lunch,-500,100);
            const initialMargin = gps.forecast(100).critical.margin;
            const boundary = gps.update(fix(lunch.lat - north(500), east(90), 101),101);
            const outside = gps.update(fix(lunch.lat + north(500), east(180), 110),110);
            const rough = gps.forecast(110);
            const bad = move(end,0,120,1000);
            const stale = gps.update(fix(end.lat,end.lon,121),180);
            const back = move(lunch,-500,580);
            const eta = gps.forecast(580);
            const done = move(end,0,20000);
            return {initialMargin,boundary,outside,rough,bad,stale,back,eta,done,finish:gps.forecast(21000)};
        """,
        )
        self.assertEqual(result["boundary"]["status"], "on-track")
        outside = result["outside"]
        self.assertEqual(outside["status"], "off-track")
        self.assertEqual(outside["target"]["name"], "Lunch")
        self.assertAlmostEqual(outside["remaining"], 531, delta=2)
        self.assertTrue(result["rough"]["approximate"])
        self.assertEqual(result["rough"]["next"]["id"], outside["target"]["id"])
        self.assertAlmostEqual(result["initialMargin"] - result["eta"]["critical"]["margin"], 480)
        self.assertEqual(result["bad"]["status"], "inaccurate")
        self.assertEqual(result["stale"]["status"], "stale")
        self.assertEqual(result["bad"]["distance"], outside["distance"])
        self.assertEqual(result["back"]["status"], "on-track")
        self.assertEqual(result["done"]["status"], "finished")
        self.assertEqual(result["finish"]["finish"]["arrival"], 20000)

    def test_position_first_fix_far_off_track_is_provisional(self):
        fixes = self.position_scenario(
            "waypoints/cutoffs-and-stops.gpx",
            """
            const lunch = ride.waypoints[1];
            const off = (time, metres) => gps.update(fix(lunch.lat - north(500),
                lunch.lon + north(metres) / Math.cos(lunch.lat * Math.PI / 180), time, 15), time);
            const first = off(100, 200);
            const second = off(110, 210);
            const distant = off(120, 4000);
            const back = move(ride.waypoints[0], -1000, 3600);
            return [first, second, distant, back];
        """,
        )
        for fix in fixes[:3]:
            self.assertEqual(fix["status"], "off-track")
            self.assertEqual(fix["target"]["name"], "Lunch")
        self.assertEqual(fixes[3]["target"]["name"], "CP1 easy")

    def test_position_track_limit_and_uncertainty(self):
        results = self.position_scenario(
            "tracks/two-points.gpx",
            """
            const a = ride.points[0];
            const east = m => a.lon + north(m) / Math.cos(a.lat * Math.PI / 180);
            const check = (m, time, accuracy) => gps.update(fix(a.lat, east(m), time, accuracy),time);
            const edge = check(100, 100, 50);
            const off = check(101, 110, 8);
            gps.setLimits({trackLimitMeters: 250});
            const back = check(101, 120, 8);
            const poor = check(500, 140, 51);
            const invalid = check(500, 150, NaN);
            return [edge,off,back,poor,invalid];
        """,
        )
        self.assertEqual(
            [p["status"] for p in results],
            ["on-track", "off-track", "on-track", "inaccurate", "unavailable"],
        )
        self.assertEqual(results[-1]["timestamp"], 120)

    def mock_ride_location(self):
        page = self.page
        page.add_init_script("""{
          Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'granted'})}});
          Object.defineProperty(navigator, 'geolocation', {value: {
            watchPosition(next) { window.sendFix = (lat, lon, accuracy=5) => next({
              timestamp: Date.now(), coords: {latitude: lat, longitude: lon, accuracy}
            }); return 0; },
            clearWatch() {}
          }});
        }""")

    def test_first_import_asks_once_and_replacement_uses_fresh_location(self):
        page = self.page
        page.add_init_script("""{
          window.permission = {state: 'prompt'};
          window.callbacks = [];
          window.cleared = [];
          Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
          Object.defineProperty(navigator, 'geolocation', {value: {
            watchPosition(next) { return callbacks.push(next) - 1; },
            clearWatch(id) { cleared.push(id); }
          }});
          window.fix = i => callbacks[i]({timestamp: Date.now(),
            coords: {latitude: 53.1455, longitude: 13.09, accuracy: 5}});
        }""")
        page.goto(self.url)
        page.set_input_files("#file", {"name": "bad.gpx", "mimeType": "text/xml", "buffer": b"<gpx/>"})
        expect(page.locator("#error")).to_be_visible()
        page.keyboard.press("Escape")
        self.assertEqual(page.evaluate("callbacks.length"), 0)
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        self.assertEqual(page.evaluate("callbacks.length"), 1)
        page.evaluate("permission.state = 'granted'; permission.onchange(); fix(0)")
        expect(page.locator("#position")).to_contain_text("Lunch")
        self.open_ride("waypoints/side-panel.gpx")
        self.assertEqual(page.evaluate("callbacks.length"), 2)
        self.assertEqual(page.evaluate("cleared"), [0])
        page.evaluate("fix(0)")
        expect(page.locator("#position")).to_have_text("Finding position…")
        page.locator("#settings").tap()
        expect(page.locator("#ride-location #position")).to_be_visible()
        page.locator("#location").tap()
        page.get_by_role("button", name="Stop live location").tap()
        self.open_ride("tracks/line-10km.gpx")
        self.assertEqual(page.evaluate("callbacks.length"), 2)
        page.locator("#timeline").tap()
        page.locator("#gps-notice button").tap()
        self.assertEqual(page.evaluate("callbacks.length"), 3)
        page.keyboard.press("Escape")
        page.evaluate("permission.state = 'denied'; permission.onchange()")
        self.open_ride("waypoints/side-panel.gpx")
        self.assertEqual(page.evaluate("callbacks.length"), 3)
        page.locator("#timeline").tap()
        expect(page.locator("#gps-notice")).to_contain_text("Location blocked")

    def test_distance_settings_apply_immediately_persist_and_reset(self):
        page = self.page
        page.clock.set_fixed_time("2027-07-23T12:00:00Z")
        self.mock_ride_location()
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.evaluate("sendFix(53.14, 13.093)")
        expect(page.locator("#position")).to_contain_text("Off track")
        page.locator("#settings").tap()
        panel = page.locator("#preferences")
        expect(panel.locator("#distances select")).to_have_count(5, timeout=1000)
        track = panel.get_by_label("Track distance limit")
        expect(track.locator("option")).to_have_text(["100 m", "250 m", "500 m"])
        for name, value in (
            ("Track distance limit", "100 m"),
            ("Arrival radius", "100 m"),
            ("Break radius", "100 m"),
            ("Departure buffer", "150 m"),
            ("GPS accuracy", "50 m"),
        ):
            control = panel.get_by_role("combobox", name=name)
            self.assertGreaterEqual(control.bounding_box()["height"], 44)
            expect(control).to_have_accessible_description(re.compile(value))
        track.select_option("250")
        expect(track).to_have_accessible_description(re.compile("250 m.*Off track.*straight-line"))
        expect(page.locator("#position")).to_contain_text("On track")
        panel.get_by_label("Break radius").select_option("250")
        panel.get_by_label("Departure buffer").select_option("100")
        panel.get_by_label("Arrival radius").select_option("50")
        expect(panel.get_by_label("Departure buffer")).to_have_accessible_description(
            re.compile("150 m.*350 m")
        )
        panel.get_by_label("GPS accuracy").select_option("25")
        page.evaluate("sendFix(53.144, 13.09, 35)")
        expect(page.locator("#position")).to_contain_text("Low accuracy")
        page.evaluate("sendFix(53.144, 13.09)")
        expect(page.locator("#position")).to_contain_text("Planned break")
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        page.locator("#settings").tap()
        expect(panel.get_by_label("GPS accuracy")).to_have_value("25")
        expect(panel.get_by_label("Break radius")).to_have_value("250")
        expect(track).to_have_value("250")
        expect(panel.get_by_label("Arrival radius")).to_have_value("50")
        panel.get_by_role("button", name="Reset distances").tap()
        expect(panel.get_by_label("Departure buffer")).to_have_value("50")
        expect(panel.get_by_label("Break radius")).to_have_value("100")
        expect(panel.get_by_label("GPS accuracy")).to_have_value("50")
        expect(track).to_have_value("100")
        expect(track).to_have_accessible_description(re.compile("100 m.*Off track"))
        expect(panel.get_by_label("Arrival radius")).to_have_value("100")

    def test_live_position_only_while_visible(self):
        page = self.page
        page.clock.install()
        page.add_init_script("""{
            window.permission = {state: 'granted'};
            window.watches = [];
            window.cleared = [];
            window.hidePage = hidden => {
                Object.defineProperty(document, 'hidden', {configurable: true, value: hidden});
                document.dispatchEvent(new Event('visibilitychange'));
            };
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
                watchPosition(success, fail) { return watches.push({success, fail}) - 1; },
                clearWatch(id) { cleared.push(id); }
            }});
            window.send = (i, accuracy, age = 0) => watches[i].success({
                timestamp: Date.now() - age * 1000,
                coords: {latitude: 53.1455, longitude: 13.09, accuracy}
            });
        }""")
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        self.assertEqual(page.evaluate("watches.length"), 1)
        status = page.locator("#position")
        page.evaluate("send(0,350)")
        expect(status).to_contain_text("Low accuracy")
        expect(status).to_contain_text("350 m")
        page.evaluate("send(0,7)")
        expect(status).to_contain_text("Lunch")
        expect(status).to_contain_text("7 m")
        page.clock.fast_forward(31_000)
        expect(status).to_contain_text("Outdated")
        expect(status).to_contain_text("Last fix")
        page.evaluate("send(0,7)")
        expect(status).to_contain_text("Lunch")
        page.evaluate("watches[0].fail({code: 2})")
        expect(status).to_contain_text("Location unavailable")
        expect(status).to_contain_text("Last fix")
        page.evaluate("watches[0].fail({code: 3})")
        expect(status).to_contain_text("timed out")
        page.evaluate("hidePage(true); hidePage(false); window.dispatchEvent(new Event('pageshow'))")
        page.wait_for_function("watches.length === 2")
        self.assertEqual(page.evaluate("cleared"), [0])
        page.evaluate("send(1,10,60)")
        expect(status).to_contain_text("Outdated")
        page.evaluate("send(1,9); watches[0].fail({code:1})")
        expect(status).to_contain_text("Lunch")
        page.evaluate("permission.state = 'denied'; permission.onchange()")
        expect(status).to_contain_text("Location blocked")
        self.assertEqual(page.evaluate("cleared"), [0, 1])
        page.evaluate("send(1,2)")
        expect(status).to_contain_text("Location blocked")
        page.evaluate("permission.state = 'granted'; permission.onchange()")
        self.assertEqual(page.evaluate("watches.length"), 3)
        page.evaluate("send(2,8)")
        page.get_by_role("button", name="Settings").click()
        page.locator("#location").click()
        page.get_by_role("button", name="Stop live location").click()
        page.get_by_role("button", name="Settings").click()
        expect(status).to_be_hidden()
        page.locator("#location").click()
        page.get_by_role("button", name="Use live location").click()
        self.open_ride("tracks/line-10km.gpx")
        page.evaluate("send(3,8)")
        self.assertEqual(page.evaluate("cleared"), [0, 1, 2, 3])
        self.assertEqual(page.evaluate("watches.length"), 5)
        expect(status).to_have_text("Finding position…")
        self.assertEqual(page.evaluate("localStorage.length"), 0)

    def test_location_requires_an_explicit_action(self):
        page = self.page
        page.add_init_script("""{
            window.permission = {state: 'prompt'};
            window.requests = 0;
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
                getCurrentPosition(ok, fail) {
                    requests++;
                    window.success = ok;
                    window.fail = fail;
                }
            }});
        }""")
        page.goto(self.url)
        page.get_by_role("button", name="Enable location").click()
        self.assertEqual(page.evaluate("requests"), 0)
        page.get_by_role("button", name="Allow location").click()
        expect(page.locator("#request")).to_be_hidden()
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(page.locator("#location")).to_have_text("Checking location…")
        page.evaluate("fail({code: 3})")
        expect(page.locator("#location")).to_have_text("Location not found")
        page.get_by_role("button", name="Try again").click()
        page.evaluate("fail({code: 1})")
        expect(page.locator("#location")).to_have_text("Location blocked")
        page.get_by_role("button", name="Try again").click()
        page.evaluate(
            "success({coords:{latitude: 12, longitude: 34, accuracy: 600},timestamp:Date.now()})"
        )
        expect(page.locator("#access-info")).to_contain_text("600 m")
        page.get_by_role("button", name="Try again").click()
        page.evaluate(
            "success({coords:{latitude: 12, longitude: 34, accuracy: 8},timestamp:Date.now()})"
        )
        expect(page.locator("#access-info")).to_contain_text("8 m")
        expect(page.locator("#location")).to_have_text("Location allowed")
        expect(page.locator("#request")).to_be_hidden()
        page.evaluate("permission.state = 'denied'; permission.onchange()")
        expect(page.locator("#location")).to_have_text("Location blocked")
        page.evaluate(
            "permission.state = 'granted'; document.dispatchEvent(new Event('visibilitychange'))"
        )
        expect(page.locator("#location")).to_have_text("Location allowed")
        self.assertEqual(page.evaluate("requests"), 4)
        self.assertEqual(page.evaluate("localStorage.length"), 0)

    def test_opening_files_without_location_support(self):
        page = self.page
        page.add_init_script("""{
            Object.defineProperty(navigator, 'permissions', {value: undefined});
            Object.defineProperty(navigator, 'geolocation', {configurable: true, value: {
                getCurrentPosition() { throw new Error('Location disabled'); }
            }});
        }""")
        page.goto(self.url)
        page.get_by_role("button", name="Check location access").click()
        page.get_by_role("button", name="Check location", exact=True).click()
        expect(page.locator("#location")).to_have_text("Location unavailable")
        page.get_by_role("button", name="Close location").click()
        page.evaluate("""() => {
            Object.defineProperty(navigator, 'geolocation', {value: undefined});
            document.dispatchEvent(new Event('visibilitychange'));
        }""")
        page.set_input_files("#file", FIXTURES / "tracks/line-10km.gpx")
        expect(page.locator("#ride-title")).to_have_text("Line 10km")

    def open_controlled_page(self):
        # The first visit installs the worker. A new navigation uses it.
        first = self.page
        first.goto(self.url)
        first.wait_for_function("""async () =>
            (await navigator.serviceWorker.getRegistration())?.active?.state === 'activated'
        """)
        first.evaluate("async () => { await navigator.serviceWorker.ready; }")
        self.page = self.context.new_page()
        response = self.page.goto(self.url)
        self.assertTrue(response.from_service_worker)
        first.close()
        return self.page

    def test_cloudflare_html_redirects_allow_offline_navigation(self):
        # Cloudflare serves directory indexes at canonical URLs.
        self.server.redirects = {"/ride/index.html": "/ride/"}
        self.addCleanup(delattr, self.server, "redirects")
        page = self.open_controlled_page()
        self.context.set_offline(True)
        for path in ("", "index.html", "?from=home"):
            response = page.goto(self.url + path)
            self.assertTrue(response.from_service_worker)
            expect(page.get_by_role("button", name="Open GPX")).to_be_visible()
            expect(page.locator("#location-help [data-guide]").first).to_be_attached()
        page.set_input_files("#file", FIXTURES / "tracks/route.gpx")
        expect(page.locator("#storage")).to_contain_text("Route available offline")

    def test_cold_start_offline_and_private_file_selection(self):
        page = self.open_controlled_page()
        requests = []
        self.context.on("request", lambda request: requests.append(request))
        page.set_input_files("#file", FIXTURES / "waypoints/hidden.gpx")
        expect(page.locator("#ride-points b")).to_have_text("3")
        self.assertEqual(page.evaluate("rideTest.app.currentRide.waypoints.length"), 6)
        expect(page.locator("#storage")).to_contain_text("Route available offline")
        self.assertFalse(any(r.method != "GET" or "hidden.gpx" in r.url for r in requests))
        page.close()
        self.context.set_offline(True)
        cold = self.context.new_page()
        response = cold.goto(self.url + "?from=home")
        self.assertTrue(response.from_service_worker)
        expect(cold.locator("#ride-points b")).to_have_text("3")
        self.assertEqual(cold.evaluate("rideTest.app.currentRide.waypoints.length"), 6)
        self.assertTrue(cold.evaluate("document.images[0].naturalWidth > 0"))
        cold.set_input_files("#file", FIXTURES / "tracks/two-points.gpx")
        expect(cold.locator("#ride-title")).to_have_text("Two points")
        self.assertTrue(
            cold.evaluate("""async () => {
            try { await fetch('./not-an-asset'); return false; }
            catch { return true; }
        }""")
        )

    def test_offline_restart_in_a_new_webkit_process(self):
        profile = self.root / "profile"
        with self.browser.browser_type.launch_persistent_context(profile) as first:
            page = first.new_page()
            page.goto(self.url)
            page.set_input_files("#file", FIXTURES / "waypoints/route-notes.gpx")
            expect(page.locator("#storage")).to_contain_text("Route available offline")
        # No open page, worker process or in-memory database from the import survives.
        with self.browser.browser_type.launch_persistent_context(profile, offline=True) as second:
            cold = second.new_page()
            response = cold.goto(self.url)
            self.assertTrue(response.from_service_worker)
            self.expect_ride(cold, "route-notes.gpx")
            notes = cold.evaluate("async () => window.rideTest.app.currentRide.notes")
            self.assertIn("Tyres 40 mm", notes)

    def test_offline_one_ride_survives_failed_replacement(self):
        page = self.page
        self.open_ride("files/utf16.gpx")
        page.evaluate("""async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(28.5, {distance: 500, now: 3000});
        }""")
        page.set_input_files("#file", [])
        page.set_input_files("#file", FIXTURES / "broken/truncated.gpx")
        expect(page.get_by_role("dialog", name="Cannot open GPX")).to_be_visible()
        page.keyboard.press("Escape")
        # Fail after the file write, while replacing its associated ride state.
        page.evaluate("""() => {
            const put = IDBObjectStore.prototype.put;
            IDBObjectStore.prototype.put = function(value, key) {
                if (key === 'session') {
                    IDBObjectStore.prototype.put = put;
                    throw new DOMException('Storage full', 'QuotaExceededError');
                }
                return put.call(this, value, key);
            };
        }""")
        page.set_input_files("#file", FIXTURES / "tracks/route.gpx")
        expect(page.get_by_role("dialog")).to_contain_text("storage")
        self.expect_ride(page, "utf16.gpx")
        page.reload()
        self.expect_ride(page, "utf16.gpx")
        self.assertEqual(
            page.evaluate("""async () => {
            const { currentRide, currentSession } = window.rideTest.app;
            return [currentRide.name, currentSession.forecast({distance: 600, now: 3010}).speed];
        }"""),
            ["Umlauts äöü", 28.5],
        )
        self.open_ride("tracks/route.gpx")
        page.reload()
        self.expect_ride(page, "route.gpx")
        self.assertEqual(
            page.evaluate("async () => window.rideTest.app.currentSession.speedChanges"), []
        )

    def mock_location_restart(self):
        self.page.add_init_script("""{
            window.permission = {state: location.search.slice(1) || 'prompt'};
            window.watches = 0;
            window.active = new Set();
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => {
                if (permission.state === 'unknown') throw Error('Permission query unavailable');
                if (permission.state === 'pending') await new Promise(resolve => window.resolveQuery = resolve);
                return permission;
            }}});
            Object.defineProperty(navigator, 'geolocation', {value: {
                watchPosition(success, fail) {
                    window.sendFix = success;
                    window.rejectFix = fail;
                    active.add(++watches);
                    return watches;
                },
                clearWatch(id) { active.delete(id); }
            }});
            window.fix = (accuracy = 8) => sendFix({
                timestamp: Date.now(), coords: {latitude:53.1455, longitude:13.09, accuracy}
            });
        }""")
        self.open_ride("waypoints/cutoffs-and-stops.gpx")

    def test_location_restore_needs_prior_access_and_respects_denial(self):
        page = self.page
        self.mock_location_restart()
        # A file alone does not prove that the rider ever allowed location.
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        self.assertEqual(page.evaluate("watches"), 0)
        page.locator("#timeline").tap()
        banner = page.locator("#gps-notice")
        expect(banner).to_contain_text("Enable location", timeout=1200)
        banner.locator("button").tap()
        page.evaluate("fix()")
        expect(banner).to_be_hidden()
        page.goto(self.url + "?pending")
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        self.assertEqual(page.evaluate("watches"), 0)
        page.evaluate("permission.state = 'denied'; resolveQuery()")
        expect(page.locator("#location")).to_have_text("Location blocked")
        self.assertEqual(page.evaluate("watches"), 0)
        page.goto(self.url)
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        self.assertEqual(page.evaluate("watches"), 0)

    def test_location_restarts_after_poor_fix_without_permission_api(self):
        page = self.page
        self.mock_location_restart()
        page.evaluate("fix(120)")
        expect(page.locator("#position")).to_contain_text("Low accuracy")
        page.goto(self.url + "?unknown")
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        page.wait_for_function("active.size === 1", timeout=1500)
        page.evaluate("rejectFix({code: 1})")
        expect(page.locator("#location")).to_have_text("Location blocked")
        page.evaluate("window.dispatchEvent(new Event('pageshow'))")
        self.assertEqual(page.evaluate("[watches, active.size]"), [1, 0])
        expect(page.locator("#location")).to_have_text("Location blocked", timeout=1000)
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Cutoffs and stops")
        self.assertEqual(page.evaluate("watches"), 0)

    def test_location_legacy_progress_and_finished_ride(self):
        page = self.page
        self.mock_location_restart()
        page.evaluate("fix()")
        page.evaluate("""async () => {
            const storage = rideTest.storage;
            const {file} = await storage.loadRide();
            await storage.updateRide(file.id, {liveLocation: undefined});
        }""")
        page.reload()
        page.wait_for_function("active.size === 1", timeout=1500)
        page.evaluate("""sendFix({timestamp: Date.now(),
            coords: {latitude:54.3155, longitude:13.09, accuracy:8}})""")
        expect(page.locator("#position")).to_contain_text("Finished!")
        self.assertEqual(page.evaluate("active.size"), 0)
        page.reload()
        expect(page.locator("#position")).to_contain_text("Finished!")
        self.assertEqual(page.evaluate("watches"), 0)
        page.locator("#settings").tap()
        page.locator("#location").tap()
        expect(page.locator("#request")).to_be_hidden(timeout=1000)

    def test_offline_progress_resumes_with_a_fresh_location(self):
        page = self.page
        self.mock_location_restart()
        page.evaluate("fix()")
        expect(page.locator("#position")).to_contain_text("Lunch")
        # A browser can report prompt even when the new watch succeeds immediately.
        page.reload()
        expect(page.locator("#position")).to_contain_text("Last fix")
        page.wait_for_function("active.size === 1", timeout=1500)
        page.evaluate("window.dispatchEvent(new Event('pageshow'))")
        self.assertEqual(page.evaluate("watches"), 1)
        page.evaluate("fix()")
        page.goto(self.url + "?granted")
        expect(page.locator("#position")).to_contain_text("Last fix")
        page.wait_for_function("watches === 1")
        self.assertEqual(page.evaluate("watches"), 1)
        self.assertEqual(
            page.evaluate("""async () => {
            const { currentPosition } = window.rideTest.location;
            return [currentPosition.state.at.name, currentPosition.forecast().wait];
        }"""),
            ["Lunch", 0],
        )
        page.evaluate(
            """sendFix({timestamp: Date.now(), coords: {latitude:53.155, longitude:13.09, accuracy:8}})"""
        )
        expect(page.locator("#position")).to_contain_text("CP2 tight")
        page.get_by_role("button", name="Settings").click()
        page.locator("#location").click()
        page.get_by_role("button", name="Stop live location").click()
        page.reload()
        self.expect_ride(page, "cutoffs-and-stops.gpx")
        self.assertEqual(page.evaluate("watches"), 0)

    def test_offline_storage_unavailable_still_opens_files(self):
        page = self.page
        page.add_init_script("Object.defineProperty(window, 'indexedDB', {value: undefined})")
        self.open_ride("tracks/route.gpx")
        expect(page.locator("#storage")).to_contain_text("only")
        expect(page.get_by_role("button", name="Replace GPX")).to_be_enabled()
        messages = []

        def cancel_reload(dialog):
            messages.append(dialog.message)
            dialog.dismiss()

        page.once("dialog", cancel_reload)
        button = page.locator("#reload")
        expect(button).to_have_text("You are on the latest version")
        button.tap()
        self.assertEqual(messages, [])
        button.tap()
        self.assertIn("not saved", messages[0])
        self.expect_ride(page, "route.gpx")

    def test_offline_same_name_replaces_bytes_and_resets_progress(self):
        page = self.page
        page.add_init_script("""Object.defineProperty(navigator, 'storage', {
            value: {persist() { throw new DOMException('Denied', 'SecurityError'); }}
        })""")
        self.open_ride("tracks/route.gpx")
        expect(page.get_by_role("dialog")).to_have_count(0)
        page.evaluate("""async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(25, {distance: 500, now: 3000});
        }""")
        page.set_input_files(
            "#file",
            {
                "name": "route.gpx",
                "mimeType": "application/gpx+xml",
                "buffer": (FIXTURES / "tracks/two-points.gpx").read_bytes(),
            },
        )
        expect(page.locator("#ride-title")).to_have_text("Two points")
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Two points")
        self.assertEqual(
            page.evaluate("async () => window.rideTest.app.currentSession.speedChanges"), []
        )

    def test_offline_single_copy_and_stale_tab(self):
        page = self.page
        self.open_ride("tracks/two-points.gpx")
        other = self.context.new_page()
        other.goto(self.url)
        self.expect_ride(other, "two-points.gpx")
        self.open_ride("waypoints/route-notes.gpx")
        other.evaluate("""async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(21, {distance: 500, now: 1000});
        }""")
        expect(other.locator("#storage")).to_contain_text("replaced")
        page.reload()
        self.expect_ride(page, "route-notes.gpx")
        self.assertEqual(
            page.evaluate("""async () => {
            const { currentRide, currentSession } = window.rideTest.app;
            return [currentRide.notes.includes('Tyres'), currentSession.speedChanges.length];
        }"""),
            [True, 0],
        )

    def test_offline_large_file_and_damaged_copy(self):
        page = self.page
        page.goto(self.url)
        xml = (FIXTURES / "tracks/line-10km.gpx").read_bytes()
        large = xml.replace(b"</gpx>", b"<!--" + b"x" * (4 * 1024 * 1024) + b"--></gpx>")
        page.set_input_files(
            "#file", {"name": "big.gpx", "mimeType": "application/gpx+xml", "buffer": large}
        )
        self.expect_ride(page, "big.gpx")
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Line 10km")
        keys = page.evaluate("""async () => {
            const { loadRide, replaceRide } = window.rideTest.storage;
            const { file } = await loadRide();
            await replaceRide('broken.gpx', new ArrayBuffer(4));
            return [file.name, file.bytes.byteLength];
        }""")
        self.assertEqual(keys, ["big.gpx", len(large)])
        page.reload()
        expect(page.locator("#storage")).to_contain_text("Open GPX")
        expect(page.locator("#dashboard")).to_be_hidden()
        self.open_ride("tracks/route.gpx")

    def test_numbers_follow_the_device_region(self):
        for locale, group, decimal in (("de-DE", ".", ","), ("en-US", ",", ".")):
            with self.subTest(locale=locale):
                page = self.browser.new_page(locale=locale, viewport={"width": 390, "height": 844})
                self.addCleanup(page.close)
                page.add_init_script("""{
                    Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'granted'})}});
                    Object.defineProperty(navigator, 'geolocation', {value: {
                        watchPosition(ok) {
                            window.sendFix = () => ok({ timestamp: Date.now(),
                              coords: {latitude: -10, longitude: 0, accuracy: 5} });
                            return 1;
                        },
                        clearWatch() {}
                    }});
                }""")
                page.goto(self.url)
                page.set_input_files("#file", {
                    "name": "long.gpx", "mimeType": "application/gpx+xml",
                    "buffer": b"""<gpx version="1.1"><trk><trkseg>
                      <trkpt lat="0" lon="0"><ele>0</ele></trkpt>
                      <trkpt lat="10" lon="0"><ele>2345</ele></trkpt>
                    </trkseg></trk></gpx>""",
                })
                length = f"1{group}111{decimal}9 km"
                ascent = f"2{group}345 m"
                expect(page.locator("#distance")).to_have_text(length, timeout=1500)
                expect(page.locator("#ascent")).to_have_text(ascent)
                self.show_map_dialog(page)
                expect(page.locator("#map-stats")).to_contain_text(length)
                expect(page.locator("#map-stats")).to_contain_text(ascent)
                page.keyboard.press("Escape")
                page.locator("#timeline").click()
                expect(page.locator("#trip-distance")).to_have_text(length)
                expect(page.locator(".leg.current")).to_have_text(length)
                page.locator("#pace").click()
                expect(page.locator("#speed-decimal")).to_have_text(decimal)
                page.get_by_role("spinbutton", name="Whole km/h").press_sequentially("28")
                page.get_by_role("spinbutton", name="Tenths").press("End")
                page.get_by_role("button", name="Apply from here").click()
                expect(page.locator("#pace")).to_have_text(f"28{decimal}5 km/h")
                page.evaluate("sendFix()")
                expect(page.locator("#here")).to_contain_text(f"1{group}111{group}949 m from track")
                expect(page.locator("#here")).to_contain_text(f"2{group}223{decimal}9 km direct")
                page.locator(".target .waypoint-pin").click()
                expect(page.locator("#point-data")).to_contain_text(ascent)

    def test_timeline_rider_stays_on_start_while_progress_rounds_to_zero(self):
        page = self.page
        self.mock_ride_location()
        page.emulate_media(reduced_motion="reduce")
        self.open_ride("tracks/line-10km.gpx")
        page.locator("#timeline").tap()
        start = page.locator(".start .waypoint-pin")
        rider = page.locator("#rider")
        footer = page.locator("#trip-distance")
        expect(start).to_be_visible()
        expect(rider).to_be_hidden()

        def move(metres):
            page.evaluate("m => sendFix(54.2255 + m / 111195, 13.09)", metres)
            page.evaluate("() => new Promise(requestAnimationFrame)")

        def centre(node):
            return node.evaluate("""el => {
                const r = el.getBoundingClientRect();
                return [r.x + r.width / 2, r.y + r.height / 2];
            }""")

        for distance in (1, 0, 49):
            move(distance)
            expect(footer).to_have_text("0.0 of 10.0 km")
            expect(rider).to_be_visible()
            self.assertEqual(centre(rider), centre(start))
            expect(start).to_be_hidden()
            expect(start).not_to_have_text("✓")
            expect(page.locator(".start")).not_to_contain_text("ago")

        footer.tap()
        expect(footer).to_contain_text("km left")
        self.assertEqual(centre(rider), centre(start))
        rider.tap()
        expect(page.locator("#preferences")).to_be_visible()
        page.keyboard.press("Escape")
        footer.tap()
        move(51)
        expect(footer).to_have_text("0.1 of 10.0 km")
        expect(start).to_be_visible()
        expect(start).to_have_text("✓")
        expect(page.locator(".start")).to_contain_text("51 m ago")
        self.assertLess(centre(rider)[1], centre(start)[1])

    def test_timeline_bars_span_the_screen_and_leave_space_above_finish(self):
        page = self.page
        self.mock_ride_location()
        self.open_ride("tracks/line-10km.gpx")
        page.evaluate("sendFix(54.2255, 13.09)")
        page.locator("#timeline").tap()
        for width, height in ((390, 844), (320, 568)):
            page.set_viewport_size({"width": width, "height": height})
            for selector in (".ride-bar", ".trip"):
                bar = page.locator(selector)
                box = bar.bounding_box()
                self.assertEqual(box["x"], 0)
                self.assertEqual(box["width"], width)
                expect(bar).not_to_have_css("box-shadow", "none")
            finish = page.locator(".finish")
            top = finish.bounding_box()["y"]
            self.assertGreaterEqual(finish.locator("button").bounding_box()["y"] - top, 14)
            self.assertGreaterEqual(finish.locator(".eyebrow").bounding_box()["y"] - top, 20)

    def test_timeline_fills_available_height_on_short_rides(self):
        page = self.page
        self.mock_ride_location()
        page.emulate_media(reduced_motion="reduce")
        track = page.locator("#timeline-track")

        def check_fit():
            area = track.bounding_box()
            finish = track.locator(".finish").bounding_box()
            start = track.locator(".start").bounding_box()
            self.assertAlmostEqual(finish["y"], area["y"], delta=1)
            self.assertAlmostEqual(start["y"] + start["height"], area["y"] + area["height"], delta=1)
            self.assertTrue(track.evaluate("el => el.scrollHeight === el.clientHeight"))
            expect(page.locator("#find-me")).to_be_hidden()

        self.open_ride("tracks/two-points.gpx")
        page.locator("#timeline").tap()
        check_fit()
        page.evaluate("sendFix(54.248, 13.09)")
        expect(page.locator("#gps-notice")).to_be_hidden()
        check_fit()

        def centre(selector):
            box = track.locator(selector).bounding_box()
            return box["y"] + box["height"] / 2

        midpoint = (centre(".finish button") + centre(".start button")) / 2
        self.assertAlmostEqual(centre("#rider"), midpoint, delta=1)
        self.assertAlmostEqual(centre(".leg.current"), midpoint, delta=1)
        page.keyboard.press("Escape")

        self.open_ride("waypoints/route-notes.gpx")
        page.evaluate("sendFix(54.230, 13.09)")
        page.locator("#timeline").tap()
        check_fit()
        before = centre(".target button")
        page.set_viewport_size({"width": 390, "height": 944})
        check_fit()
        self.assertGreater(centre(".target button"), before)
        page.evaluate("sendFix(54.26, 13.09)")
        expect(track.locator(".target")).to_contain_text("CP1")
        check_fit()
        page.set_viewport_size({"width": 320, "height": 480})
        self.assertTrue(track.evaluate("el => el.scrollHeight > el.clientHeight"))
        page.set_viewport_size({"width": 390, "height": 844})
        check_fit()

    def test_timeline_shortens_only_long_inactive_leg_labels(self):
        page = self.page
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.locator("#timeline").tap()
        labels = page.locator("#leg-labels .leg")
        expect(labels.first).to_have_text("40.0 km")
        expect(labels.nth(1)).to_have_text("30", timeout=1000)
        expect(labels.first).to_have_css("left", "16px")
        page.keyboard.press("Escape")
        self.open_ride("waypoints/side-panel.gpx")
        page.locator("#timeline").tap()
        expect(labels.first).to_have_text("1.5 km")
        expect(labels.nth(4)).to_have_text("0.2")

    def test_speed_wheels_cover_the_picker_and_keep_text_readable(self):
        page = self.page
        self.open_ride("tracks/no-elevation.gpx")
        page.locator("#timeline").tap()
        page.locator("#pace").tap()
        sheet = page.locator("#speed-sheet")
        picker = sheet.locator(".speed-picker")
        whole, tenths = sheet.get_by_role("spinbutton").all()
        for width, height in ((390, 844), (320, 568)):
            page.set_viewport_size({"width": width, "height": height})
            box = picker.bounding_box()
            middle = box["x"] + box["width"] / 2
            y = box["y"] + box["height"] / 2
            for x, wheel in ((box["x"] + 3, whole), (middle - 1, whole),
                             (middle + 1, tenths), (middle * 2 - box["x"] - 3, tenths)):
                for offset in (-44, 0, 44):
                    self.assertTrue(wheel.evaluate(
                        "(el, [x, y]) => document.elementFromPoint(x, y) === el", [x, y + offset]
                    ))
            page.touchscreen.tap(box["x"] + 4, y - 44)
            expect(whole).to_have_attribute("aria-valuenow", "24")
            page.touchscreen.tap(box["x"] + box["width"] - 4, y + 44)
            expect(tenths).to_have_attribute("aria-valuenow", "5")
            whole.press("ArrowUp")
            tenths.press("Home")
            unit = picker.locator(".speed-unit").bounding_box()
            page.mouse.move(unit["x"] + 4, y)
            page.mouse.down()
            page.mouse.move(unit["x"] + 4, y - 44, steps=4)
            page.mouse.up()
            expect(tenths).to_have_attribute("aria-valuenow", "5")
            tenths.press("Home")
            for selector in ("form p", "output", "button.primary"):
                self.assertGreaterEqual(sheet.locator(selector).evaluate(
                    "el => parseFloat(getComputedStyle(el).fontSize)"
                ), 18)
            self.assertTrue(sheet.evaluate("el => el.scrollWidth === el.clientWidth"))

    def test_speed_wheels_drag_preview_and_cancel(self):
        page = self.page
        page.set_viewport_size({"width": 320, "height": 568})
        self.open_ride("tracks/no-elevation.gpx")
        page.locator("#timeline").tap()
        page.locator("#pace").tap()
        whole = page.get_by_role("spinbutton", name="Whole km/h")
        fraction = page.get_by_role("spinbutton", name="Tenths")
        expect(whole).to_have_attribute("aria-valuenow", "25", timeout=1200)
        expect(fraction).to_have_attribute("aria-valuenow", "0")
        before = page.locator("#speed-sheet output").inner_text()
        box = whole.bounding_box()
        x, y = box["x"] + box["width"] / 2, box["y"] + box["height"] / 2
        page.mouse.move(x, y)
        page.mouse.down()
        page.mouse.move(x, y - 88, steps=6)
        page.mouse.up()
        expect(whole).to_have_attribute("aria-valuenow", "27")
        expect(page.locator("#speed-sheet output")).not_to_have_text(before)
        self.assertAlmostEqual(whole.bounding_box()["y"], box["y"], delta=1)
        fraction.press("ArrowUp")
        expect(fraction).to_have_attribute("aria-valuenow", "5")
        expect(whole).to_have_attribute("aria-valuenow", "27")
        expect(page.get_by_role("button", name="Apply from here")).to_be_in_viewport()
        page.get_by_role("button", name="Close speed").tap()
        expect(page.locator("#pace")).to_have_text("Set speed")
        page.locator("#pace").tap()
        expect(whole).to_have_attribute("aria-valuenow", "25")
        expect(fraction).to_have_attribute("aria-valuenow", "0")

    def test_timeline_and_details_follow_ride_replacement_without_reload(self):
        page = self.page
        self.open_ride("waypoints/route-notes.gpx")
        page.locator("#timeline").tap()
        target = page.locator("#leg-focus .target .waypoint-pin")
        target.tap()
        expect(page.locator("#point-title")).to_have_text("Well")
        page.get_by_role("button", name="Close details").tap()
        page.get_by_role("button", name="Back to dashboard").tap()

        self.open_ride("tracks/two-points.gpx")
        expect(page.locator("#ride-points")).to_be_disabled()
        page.locator("#timeline").tap()
        expect(page.locator("#ride-name")).to_have_text("two-points.gpx")
        expect(page.locator("#timeline-track .waypoint")).to_have_count(2)
        target.tap()
        expect(page.locator("#point-title")).to_have_text("Finish")
        page.get_by_role("button", name="Close details").tap()
        page.locator("#ride-name").tap()
        expect(page.locator("#ride-notes p")).to_have_text("No ride notes.")

    def test_timeline_notes_plan_and_manual_speed(self):
        page = self.page
        self.open_ride("waypoints/route-notes.gpx")
        page.locator("#timeline").tap()
        view = page.get_by_role("dialog", name="Timeline")
        expect(view.locator("#ride-name")).to_have_text("route-notes.gpx", timeout=1500)
        expect(view.locator("#here")).to_contain_text("Route plan")
        view.locator("#ride-name").tap()
        expect(page.locator("#ride-notes")).to_contain_text("2.5 bar & <no> mudguards")
        page.keyboard.press("Escape")
        view.locator("#pace").tap()
        page.get_by_role("spinbutton", name="Whole km/h").press_sequentially("28")
        fraction = page.get_by_role("spinbutton", name="Tenths")
        fraction.press("Home")
        fraction.tap(position={"x": 25, "y": fraction.bounding_box()["height"] / 2 + 44})
        expect(fraction).to_have_attribute("aria-valuenow", "5")
        page.get_by_role("button", name="Apply from here").tap()
        expect(view.locator("#pace")).to_have_text("28.5 km/h")
        page.reload()
        expect(page.locator("#ride-title")).to_have_text("Route notes")
        page.locator("#timeline").tap()
        expect(view.locator("#pace")).to_have_text("28.5 km/h")
        expect(view.locator("#trip-time")).to_contain_text("ETA")
        view.locator("#trip-time").tap()
        expect(view.locator("#trip-time")).to_contain_text("left")

    def test_timeline_without_elevation_or_start_uses_elapsed_time(self):
        page = self.page
        self.open_ride("tracks/no-elevation.gpx")
        page.locator("#timeline").tap()
        expect(page.locator("#trip-time")).to_have_text("ETA —")
        expect(page.locator("#here .gain")).to_be_empty()
        page.locator("#pace").tap()
        speed = page.get_by_role("spinbutton", name="Whole km/h")
        speed.press("Home")
        page.get_by_role("spinbutton", name="Tenths").press("Home")
        apply = page.get_by_role("button", name="Apply from here")
        expect(apply).to_be_disabled()
        speed.press_sequentially("25")
        apply.tap()
        expect(page.locator("#trip-time")).to_have_text("24 min total")
        expect(page.locator("#trip-time")).to_be_disabled()
        expect(page.locator("#daylight")).to_be_empty()

    def test_timeline_live_daylight_without_a_planned_start(self):
        page = self.page
        page.clock.set_fixed_time("2027-07-23T19:10:00Z")
        self.mock_ride_location()
        self.open_ride("waypoints/cutoffs-without-start.gpx")
        page.locator("#timeline").tap()
        layer = page.locator("#daylight")
        expect(layer).to_have_css("background-image", "none")
        page.evaluate("sendFix(54.2264, 13.09)")
        expect(layer.locator('.solar[aria-label^="Sunset"]')).to_be_visible(timeout=1500)
        expect(layer).not_to_have_css("background-image", "none")
        page.evaluate("sendFix(54.3155, 13.09)")
        expect(layer).to_have_css("background-image", "none")

    def test_alarm_preferences_and_shortcut_guide(self):
        page = self.page
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.locator("#settings").tap()
        default_alarm = page.get_by_role("combobox", name="Default alarm duration", exact=True)
        expect(page.locator("#preferences")).not_to_contain_text("cutoffs-and-stops.gpx")
        expect(default_alarm).to_have_value("20")
        default_alarm.select_option("5")
        page.locator("#reset-distances").click()
        page.locator("#alarm-help").tap()
        guide = page.locator("#shortcut")
        expect(guide.locator("textarea")).to_be_hidden()
        page.clock.set_fixed_time(page.evaluate("new Date(2027, 6, 23, 23, 55).toISOString()"))
        page.evaluate("""() => {
            document.addEventListener("click", event => {
                if (event.target.closest("#test-shortcut")) {
                    event.preventDefault();
                    window.testURL = event.target.href;
                }
            });
            Object.defineProperty(navigator, 'clipboard', {
                value: {writeText: async value => window.promptCopy = value}
            });
        }""")
        guide.locator("#test-shortcut").tap()
        self.assertEqual(
            page.evaluate("testURL"),
            "shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=00%3A05",
        )
        expect(guide.locator("#test-time")).to_have_text("00:05")
        expect(page.locator("#alarm-help")).to_contain_text("Set up")
        guide.locator("#shortcut-failed").tap()
        guide.get_by_text("Show prompt").tap()
        expect(guide.locator("textarea")).to_have_value(re.compile("GPeeks Alarm.*Shortcut Input.*Alarms"))
        guide.locator("#copy-prompt").tap()
        self.assertEqual(page.evaluate("promptCopy"), guide.locator("textarea").input_value())
        expect(guide.locator("#create-shortcut")).to_be_visible()
        expect(guide.locator("#create-shortcut")).to_have_attribute("href", "shortcuts://create-shortcut")
        expect(page.locator("#alarm-help")).to_contain_text("Set up")
        expect(guide.locator("#copy-prompt")).to_contain_text("Copied")
        guide.locator("#back-to-test").tap()
        expect(guide.locator("#test-shortcut")).to_be_in_viewport()
        guide.locator("#test-shortcut").tap()
        guide.locator("#shortcut-confirm").tap()
        expect(page.locator("#preferences")).to_be_visible()
        expect(page).to_have_url(self.url)
        page.reload()
        page.locator("#settings").tap()
        expect(page.locator("#alarm-help")).to_contain_text("Marked ready")
        expect(default_alarm).to_have_value("5")
        page.locator("#alarm-help").tap()
        page.locator("#forget-shortcut").tap()
        guide.locator("#shortcut-back").tap()
        expect(page.locator("#preferences")).to_be_visible()
        expect(page.locator("#alarm-help")).to_contain_text("Set up")
        page.keyboard.press("Escape")
        page.locator("#timeline").tap()
        page.locator("#alarm-open").tap()
        expect(page.locator("#alarm-options button")).to_have_text(["3 min", "5 min", "7 min"])

    def test_alarm_shortcut_manual_steps_and_copy_fallback(self):
        page = self.open_controlled_page()
        page.set_viewport_size({"width": 320, "height": 568})
        page.locator("#settings").tap()
        page.locator("#alarm-help").tap()
        guide = page.locator("#shortcut")
        expect(page).to_have_url(self.url + "#alarm-setup")
        expect(page.locator("dialog[open]")).to_have_count(0)
        expect(page.locator(".phone")).to_be_hidden()
        expect(guide.locator("section:visible")).to_have_count(3)
        expect(guide.locator("li:visible")).to_have_count(3)
        for width, height in ((320, 568), (390, 844)):
            page.set_viewport_size({"width": width, "height": height})
            self.assertEqual(guide.bounding_box()["height"], height)
            self.assertTrue(guide.evaluate("el => el.scrollWidth <= el.clientWidth"))
        page.set_viewport_size({"width": 320, "height": 568})
        page.evaluate("""() => {
            Object.defineProperty(navigator, 'clipboard', {value: undefined});
            document.execCommand = () => false;
        }""")
        guide.locator("#copy-prompt").tap()
        expect(guide.locator("textarea")).to_be_visible()
        expect(guide.locator("#copy-status")).to_contain_text("Select Copy")
        expect(guide.locator("#open-shortcut")).to_have_attribute(
            "href", "shortcuts://open-shortcut?name=GPeeks%20Alarm"
        )
        expect(guide.locator("li b:first-child")).to_have_text(
            ["Get Dates from Input", "Create Alarm", "Open Tab"]
        )
        guide.locator("#back-to-test").scroll_into_view_if_needed()
        expect(guide.locator("#shortcut-back")).to_be_in_viewport()
        page.go_back()
        expect(page.locator("#preferences")).to_be_visible()
        expect(page.locator("#alarm-help")).to_contain_text("Set up")
        page.go_forward()
        expect(guide).to_be_visible()
        self.context.set_offline(True)
        self.assertTrue(page.reload().from_service_worker)
        expect(guide).to_be_visible()
        guide.locator("#shortcut-back").tap()
        expect(page.locator("#preferences")).to_be_visible()

    def test_alarm_guide_direct_link_returns_to_settings(self):
        page = self.page
        page.goto(self.url + "?from=home#alarm-setup")
        expect(page.locator("#shortcut")).to_be_visible()
        page.locator("#shortcut-back").tap()
        expect(page).to_have_url(self.url + "?from=home")
        expect(page.locator("#preferences")).to_be_visible()
        page.keyboard.press("Escape")
        expect(page.locator("#open")).to_be_visible()

    def test_alarm_two_requests_across_midnight(self):
        page = self.page
        page.clock.set_fixed_time(page.evaluate("new Date(2027, 6, 23, 23, 50).toISOString()"))
        self.mock_ride_location()
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.evaluate("sendFix(53.0555, 13.09)")
        page.locator("#timeline").tap()
        page.locator("#alarm-open").tap()
        buttons = page.locator("#alarm-options button")
        expect(buttons).to_have_text(["15 min", "20 min", "25 min"])
        expect(page.locator("#alarm-interval")).to_have_text("Tomorrow · in 20 min")
        expect(page.locator("#alarm-hour .chosen")).to_have_text("00")
        expect(page.locator("#alarm-minute .chosen")).to_have_text("10")
        # Inspect the handoff while keeping all tests inside WebKit.
        page.evaluate("""document.addEventListener('click', e => {
            if (e.target.id === 'set-alarm') {
                e.preventDefault();
                window.requested = e.target.href;
            }
        })""")
        prefix = "shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text="
        buttons.last.tap()
        page.locator("#set-alarm").tap()
        expect(page.locator("#alarm-sheet")).to_be_hidden()
        self.assertEqual(page.evaluate("requested"), prefix + "00%3A15")
        page.locator("#alarm-open").tap()
        expect(page.locator("#alarm-minute .chosen")).to_have_text("15")
        page.locator("#alarm-minute").press("ArrowUp")
        page.locator("#set-alarm").tap()
        self.assertEqual(page.evaluate("requested"), prefix + "00%3A16")

    def test_alarm_finish_deadline_and_ride_without_cutoffs(self):
        page = self.page
        page.clock.set_fixed_time("2027-07-23T12:00:00Z")
        self.mock_ride_location()
        self.open_ride("tracks/line-10km.gpx")
        page.evaluate("sendFix(54.2255, 13.09)")
        page.locator("#timeline").tap()
        page.locator("#alarm-open").tap()
        summary = page.locator("#alarm-summary")
        expect(summary).to_have_text("Upcoming waypoints")
        expect(page.locator("#alarm-options .risky")).to_have_count(0)
        summary.tap()
        expect(page.locator("#cutoff-list b")).to_have_text("Finish")
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        # A 20-minute ride with 43 minutes until the finish closes.
        source = (FIXTURES / "tracks/line-10km.gpx").read_text()
        source = source.replace("</metadata>", (
            '<extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" '
            'cutoff="2027-07-23T12:43:00Z"/></extensions></metadata>'
        ))
        page.set_input_files("#file", {
            "name": "finish.gpx", "mimeType": "application/gpx+xml", "buffer": source.encode()
        })
        self.expect_ride(page, "finish.gpx")
        page.evaluate("sendFix(54.2255, 13.09)")
        page.locator("#timeline").tap()
        page.locator("#pace").tap()
        page.locator("#speed-whole").press_sequentially("30")
        page.locator("#speed-tenths").press("Home")
        page.get_by_role("button", name="Apply from here").tap()
        page.locator("#alarm-open").tap()
        expect(page.locator("#alarm-options .risky")).to_have_text("25 min")
        expect(summary).to_contain_text("Finish")
        expect(summary).to_contain_text("3 min margin")
        page.locator("#alarm-options .risky").tap()
        expect(summary).to_contain_text("2 min late")
        page.locator("#alarm-minute").press("End")
        page.locator("#alarm-minute").press("ArrowUp")
        expect(page.locator("#alarm-minute .chosen")).to_have_text("00")
        page.evaluate("sendFix(54.3155, 13.09)")
        expect(summary).to_be_hidden()

    def test_alarm_break_replaces_wait_and_preserves_live_eta(self):
        page = self.page
        page.clock.set_fixed_time("2027-07-23T12:00:00Z")
        self.mock_ride_location()
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.evaluate("sendFix(53.0555, 13.09)")
        page.locator("#timeline").tap()
        page.locator("#leg-focus .break-row button").tap()
        expect(page.locator("#alarm-options button")).to_have_text(["35 min", "45 min", "55 min"])
        page.keyboard.press("Escape")
        page.evaluate("sendFix(53.1455, 13.09)")
        page.locator("#break-alarm").tap()
        eta = page.locator("#trip-time").text_content()
        expect(page.locator("#alarm-summary")).to_contain_text("CP3 missed")
        expect(page.locator("#alarm-options .risky")).to_have_count(3)
        page.locator("#alarm-summary").tap()
        rows = page.locator("#cutoff-list li")
        expect(rows.locator("b")).to_have_text(["CP2 tight", "Hotel", "CP3 missed", "Finish"])
        expect(rows.nth(1)).to_contain_text("Break 8 h")
        expect(rows.nth(2)).to_contain_class("critical")
        expect(rows.filter(has=page.locator("small"))).to_have_count(1)
        expect(rows.nth(2).locator(".late")).to_be_visible()
        expected = page.evaluate("""() => {
            const result = rideTest.location.currentPosition.forecast();
            const t = result.next.arrival - result.wait + 45 * 60 + 7200;
            return new Date(Math.round(t / 60) * 60000).toISOString().slice(11, 16);
        }""")
        expect(rows.first).to_contain_text("ETA " + expected)
        page.get_by_role("button", name="Current ETA").tap()
        expect(rows.first).not_to_contain_text("ETA " + expected)
        page.get_by_role("button", name="With alarm").tap()
        expect(rows.first).to_contain_text("ETA " + expected)
        page.keyboard.press("Escape")
        page.locator("#alarm-options button").first.tap()
        page.locator("#alarm-summary").tap()
        expect(rows.first).not_to_contain_text("ETA " + expected)
        page.keyboard.press("Escape")
        expect(page.locator("#alarm-interval")).to_have_text("In 35 min")
        page.keyboard.press("Escape")
        expect(page.locator("#trip-time")).to_have_text(eta)

    def test_timeline_live_leg_break_off_track_and_finish(self):
        page = self.page
        page.clock.set_fixed_time("2027-07-23T12:00:00Z")
        self.mock_ride_location()
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.evaluate("sendFix(53.0555, 13.09)")
        page.locator("#timeline").tap()
        view = page.get_by_role("dialog", name="Timeline")
        focus = view.locator("#leg-focus")
        expect(focus.locator(".target")).to_contain_text("Lunch", timeout=1500)
        expect(focus.locator(".break-row")).to_contain_text("45 min")
        expect(focus.locator("#here")).to_contain_text("10.0 km left")
        expect(view.locator("#trip-time")).to_contain_text("+1")
        for event in ("Sunset", "Nightfall"):
            expect(view.locator(f'.solar[aria-label^="{event}"]')).to_be_attached()
        expect(view.locator(".late").first).to_be_attached()
        view.locator("#trip-distance").tap()
        expect(view.locator("#trip-distance")).to_contain_text("left")
        page.evaluate("sendFix(53.0555, 13.093)")
        expect(focus).to_contain_text("Off track")
        expect(focus).to_contain_text("direct")
        view.locator("#rider").tap()
        page.get_by_label("Track distance limit").select_option("250")
        expect(page.locator("#preferences")).to_be_hidden()
        expect(focus).not_to_contain_text("Off track")
        view.locator("#pace").tap()
        page.get_by_role("spinbutton", name="Whole km/h").press_sequentially("30")
        page.get_by_role("spinbutton", name="Tenths").press("Home")
        page.get_by_role("button", name="Apply from here").tap()
        expect(focus.locator(".break-row")).to_contain_text("Leave 15:05")
        eta = view.locator("#trip-time").inner_text()
        page.evaluate("sendFix(53.1455, 13.09)")
        expect(focus.locator("#here")).to_contain_text("Planned break")
        expect(focus.locator("#here")).to_contain_text("45 min")
        expect(view.locator("#rider")).to_be_visible()
        expect(view.locator("#trip-time")).to_have_text(eta, timeout=1000)
        page.evaluate("sendFix(53.148, 13.09)")
        expect(focus.locator(".target")).to_contain_text("CP2 tight")
        expect(focus.locator(".break-row")).to_contain_text("45 min")
        view.locator("#timeline-track").evaluate("el => el.scrollTop = el.scrollHeight")
        expect(view.locator("#find-me")).to_be_visible()
        page.evaluate("sendFix(53.149, 13.09)")
        expect(focus.locator("#here")).to_contain_text("29.6 km left")
        expect(view.locator("#find-me")).to_be_visible()
        view.locator("#find-me").tap()
        expect(view.locator("#find-me")).to_be_hidden()
        page.evaluate("sendFix(54.3155, 13.09)")
        expect(focus.locator("#here")).to_contain_text("Finished")
        expect(view.locator("#pace")).to_be_disabled()

    def test_dashboard_focuses_on_the_active_ride(self):
        page = self.page
        self.open_ride("waypoints/side-panel.gpx")
        expect(page.get_by_role("button", name="Open GPX")).to_have_count(0)
        expect(page.get_by_role("heading", name="Side panel")).to_be_visible()
        expect(page.locator("#ride-date")).to_have_text("Fri, 23 July 2027 · 06:00")
        expect(page.locator("#distance")).to_have_text("15.0 km")
        expect(page.locator("#ascent")).to_have_text("700 m")
        expect(page.locator("#profile")).to_be_visible()
        expect(page.locator("#map-slot .map-pin:visible")).to_have_count(0)
        expect(page.get_by_role("heading", name="Loaded GPX")).to_be_visible()
        expect(page.locator("#map-slot :is(button, a):visible")).to_have_count(0)
        page.get_by_role("button", name="6 Waypoints").click()
        expect(page.locator("#map-list button")).to_have_count(6)
        page.get_by_role("button", name="Spring", exact=True).click()
        expect(page.locator("#point-note")).to_have_text("Tap behind the chapel")
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        page.get_by_role("button", name="Open timeline").click()
        timeline = page.get_by_role("dialog", name="Timeline")
        expect(timeline.locator(".waypoint").first).to_contain_text("Finish")
        expect(timeline.locator(".waypoint").last).to_contain_text("Start")
        expect(timeline).to_contain_text("10 min")
        expect(timeline).to_contain_text("06:10")
        expect(timeline).not_to_contain_text("Hidden spring")
        page.keyboard.press("Escape")
        with page.expect_file_chooser() as picker:
            page.get_by_role("button", name="Replace GPX").click()
        picker.value.set_files(FIXTURES / "tracks/no-elevation.gpx")
        self.expect_ride(page, "no-elevation.gpx")
        expect(page.locator("#ride-date")).to_be_hidden()
        expect(page.locator("#profile")).to_be_hidden()
        expect(page.locator("#ascent")).to_have_text("—")
        expect(page.locator("#map-slot .map-pin")).to_have_count(0)
        expect(page.locator("#ride-points")).to_be_disabled()
        page.reload()
        expect(page.locator("#dashboard")).to_be_visible()
        self.expect_ride(page, "no-elevation.gpx")

    def test_compact_touch_targets_leave_room_to_scroll(self):
        page = self.page
        self.open_ride("waypoints/side-panel.gpx")
        page.locator("#map-slot").tap()
        expect(page.locator("#map-view")).to_be_hidden()
        label = page.get_by_role("heading", name="Loaded GPX").bounding_box()
        page.touchscreen.tap(label["x"] + label["width"] / 2, label["y"] + label["height"] / 2)
        expect(page.locator("#map-view")).to_be_hidden()
        for selector in ("#ride-points", "#timeline"):
            page.locator(selector).tap()
            listing = page.locator("#map-list" if selector == "#ride-points" else "#timeline-track")
            listing.get_by_text("Spring", exact=True).tap()
            expect(page.locator("#map-detail")).to_be_hidden()
            listing.get_by_role("button", name="Spring", exact=True).tap()
            expect(page.locator("#point-title")).to_have_text("Spring")
            page.get_by_role("button", name="Close details").tap()
            close = "Close list" if selector == "#ride-points" else "Back to dashboard"
            page.get_by_role("button", name=close).tap()

    def test_timeline_location_banner_tracks_permission_and_accuracy(self):
        page = self.page
        page.add_init_script("""{
            window.permission = {state: 'prompt'};
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
              watchPosition(ok, fail) {
                window.fix = accuracy => ok({ timestamp: Date.now(),
                  coords: {latitude: 53.0555, longitude: 13.09, accuracy} });
                window.fail = code => fail({code});
                return 1;
              },
              clearWatch() {}
            }});
        }""")
        self.open_ride("waypoints/cutoffs-and-stops.gpx")
        page.locator("#settings").tap()
        page.locator("#location").tap()
        page.get_by_role("button", name="Stop live location").tap()
        page.locator("#timeline").tap()
        banner = page.locator("#gps-notice")
        accuracy = page.locator(".ride-bar #gps-accuracy")
        expect(accuracy).to_be_hidden()
        expect(banner).to_contain_text("Location disabled", timeout=1200)
        expect(page.locator("#here")).not_to_contain_text("location")
        action = banner.locator("button")
        self.assertGreaterEqual(action.bounding_box()["height"], 44)
        y = banner.bounding_box()["y"]
        page.locator("#timeline-track").evaluate("el => el.scrollTop = 0")
        self.assertEqual(banner.bounding_box()["y"], y)
        action.tap()
        expect(banner).to_contain_text("Finding location")
        page.evaluate("fix(120)")
        expect(banner).to_contain_text("±120 m")
        expect(accuracy).to_have_text("120 m", timeout=1200)
        page.evaluate("fix(5.8)")
        expect(banner).to_be_hidden()
        expect(accuracy).to_be_visible()
        expect(accuracy).to_have_text("6 m")
        expect(accuracy).to_have_accessible_name("GPS accuracy 6 m")
        page.set_viewport_size({"width": 320, "height": 568})
        page.evaluate("fix(8)")
        expect(accuracy).to_have_text("8 m")
        box = accuracy.bounding_box()
        self.assertAlmostEqual(box["x"] + box["width"], 320, delta=16)
        pace = page.locator("#pace").bounding_box()
        self.assertLess(pace["x"] + pace["width"], box["x"])
        page.evaluate("fail(2)")
        expect(accuracy).to_be_hidden()
        expect(banner).to_contain_text("GPS unavailable")
        page.evaluate("fail(3)")
        expect(banner).to_contain_text("No GPS signal")
        page.evaluate("fail(1)")
        expect(banner).to_contain_text("Location blocked")
        page.evaluate("window.dispatchEvent(new Event('pageshow'))")
        expect(banner).to_contain_text("Location blocked", timeout=1000)
        action.tap()
        expect(page.locator("#access")).to_be_visible()
        expect(page.locator("#access")).not_to_contain_text("How live location works")
        page.evaluate("permission.state = 'granted'; permission.onchange()")
        page.get_by_role("button", name="Close location").tap()
        page.evaluate("fix(5)")
        expect(banner).to_be_hidden()

    def test_insecure_preview_avoids_misleading_permission_prompt(self):
        page = self.page
        page.add_init_script("""{
            Object.defineProperty(window, 'isSecureContext', {value: false});
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'denied'})}});
        }""")
        self.open_ride("tracks/line-10km.gpx")
        page.locator("#timeline").tap()
        banner = page.locator("#gps-notice")
        expect(banner).to_contain_text("HTTPS", timeout=1200)
        expect(banner).not_to_contain_text("blocked")
        expect(banner.locator("button")).to_be_hidden()

    def test_dashboard_status_stays_at_bottom_with_and_without_a_ride(self):
        page = self.page
        page.goto(self.url)
        for loaded in (False, True):
            if loaded:
                self.open_ride("waypoints/side-panel.gpx")
                label = page.get_by_role("heading", name="Loaded GPX")
                expect(label).to_have_text("Loaded GPX")
                box = page.locator("#map-slot").bounding_box()
                self.assertLess(label.bounding_box()["x"] - box["x"], 20)
                self.assertLess(label.bounding_box()["y"] - box["y"], 15)
            for width, height in ((390, 844), (430, 932), (320, 480)):
                page.set_viewport_size({"width": width, "height": height})
                release = page.locator("#release").bounding_box()
                self.assertAlmostEqual(release["y"] + release["height"], height - 8, delta=1)
                page.locator(".home-scroll").evaluate("el => el.scrollTop = el.scrollHeight")
                self.assertEqual(page.locator("#release").bounding_box(), release)
                last = page.locator("#replace" if loaded else "#location").bounding_box()
                self.assertLessEqual(last["y"] + last["height"], release["y"] + 1)

    def test_dashboard_fits_with_browser_bars_and_a_two_line_title(self):
        page = self.open_controlled_page()
        page.set_viewport_size({"width": 393, "height": 650})
        data = (FIXTURES / "waypoints/side-panel.gpx").read_bytes()
        title = "2026 UNBOUND Gravel 350 Mile"
        page.set_input_files(
            "#file",
            {
                "name": "event.gpx",
                "mimeType": "application/gpx+xml",
                "buffer": data.replace(b"Side panel", title.encode()),
            },
        )
        expect(page.locator("#ride-title")).to_have_text(title)
        expect(page.locator("#storage")).to_be_visible()
        for width, height, top, bottom in (
            (393, 650, 0, 0),
            (390, 664, 0, 34),
            (430, 746, 0, 0),
            (393, 852, 59, 34),
            (375, 554, 0, 0),
            (320, 500, 0, 0),
        ):
            with self.subTest(width=width, height=height):
                page.set_viewport_size({"width": width, "height": height})
                main = page.locator("main")
                main.evaluate(
                    """(el, [top, bottom]) => {
                    el.style.paddingBlock = top + 'px ' + bottom + 'px';
                }""",
                    [top, bottom],
                )
                expect(page.locator("#replace")).to_be_in_viewport(ratio=1)
                self.assertTrue(main.evaluate("el => el.scrollHeight <= el.clientHeight"))
                release = page.locator("#release").bounding_box()
                self.assertAlmostEqual(release["y"] + release["height"], height - bottom - 8, delta=1)
                logo = page.locator(".home-header img").bounding_box()
                preview = page.locator("#map-slot").bounding_box()
                self.assertGreaterEqual(preview["y"] - logo["y"] - logo["height"], 18)
                self.assertLessEqual(preview["height"], preview["width"] * 0.43)
                route = page.locator("#map-slot polyline").bounding_box()
                above = route["y"] - preview["y"]
                below = preview["height"] - route["height"] - above
                self.assertGreaterEqual(min(above, below), 18)
                self.assertAlmostEqual(above, below, delta=2)
                card = page.locator(".ride-info").bounding_box()
                gap = page.locator("#replace").bounding_box()["y"] - card["y"] - card["height"]
                self.assertGreaterEqual(gap, 15)
                for selector in ("#settings", "#ride-points", "#timeline", "#replace", "#reload"):
                    rect = page.locator(selector).bounding_box()
                    self.assertGreaterEqual(rect["width"], 44)
                    self.assertLessEqual(rect["width"], 220)
                    self.assertGreaterEqual(rect["y"], top)
                    self.assertGreaterEqual(rect["height"], 44)
                    self.assertLessEqual(rect["y"] + rect["height"], height - bottom)
                if height - top - bottom >= 640:
                    expect(page.locator("#profile")).to_be_visible()

    def test_dashboard_small_screen_and_filename_fallback(self):
        page = self.page
        page.set_viewport_size({"width": 320, "height": 568})
        page.goto(self.url)
        page.set_input_files(
            "#file",
            {
                "name": "Ride <test> & friends.gpx",
                "mimeType": "application/gpx+xml",
                "buffer": b'<gpx><trk><trkseg><trkpt lat="3" lon="4"/><trkpt lat="4" lon="5"/></trkseg></trk></gpx>',
            },
        )
        expect(page.locator("#ride-title")).to_have_text("Ride <test> & friends")
        expect(page.locator("#replace")).to_be_in_viewport()
        expect(page.get_by_role("button", name="Open timeline")).to_be_visible()
        page.locator("#timeline").click()
        expect(page.locator("#ride-timeline .endpoint")).to_have_count(2)
        page.keyboard.press("Escape")
        page.set_input_files("#file", FIXTURES / "broken/truncated.gpx")
        expect(page.locator("#error")).to_be_visible()
        page.keyboard.press("Escape")
        expect(page.locator("#ride-title")).to_have_text("Ride <test> & friends")

    def test_reload_current_release_requires_a_double_tap(self):
        page = self.open_controlled_page()
        self.open_ride("waypoints/side-panel.gpx")
        button = page.locator("#reload")
        expect(button).to_have_text("You are on the latest version")
        button.tap()
        self.assertTrue(button.is_enabled())
        self.assertEqual(button.inner_text().strip(), "You are on the latest version")
        with page.expect_navigation(timeout=4000):
            button.tap()
        expect(button).to_have_text("You are on the latest version")
        expect(page.locator("#ride-title")).to_have_text("Side panel")

    def test_reload_page_fetches_the_latest_preview_and_restores_the_ride(self):
        # Like the iPhone's HTTP preview on the LAN, this page has no worker.
        context = self.browser.new_context(service_workers="block")
        self.addCleanup(context.close)
        page = context.new_page()
        page.set_default_timeout(5000)
        page.goto(self.url)
        page.set_input_files("#file", FIXTURES / "waypoints/side-panel.gpx")
        expect(page.locator("#ride-title")).to_have_text("Side panel")
        revision = page.locator("#revision").inner_text()
        self.assertRegex(revision, r"^(?:[0-9a-f]{7,12}|local)$")
        self.publish("reloaded")
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(page.locator("#reload")).to_contain_text("Update")
        expect(page).to_have_title("original GPeeks Companion")
        page.locator("#reload").click()
        expect(page).to_have_title("reloaded GPeeks Companion")
        expect(page.locator("#ride-title")).to_have_text("Side panel")
        expect(page.locator("#revision")).to_have_text(revision)
        expect(page.locator("#reload")).to_have_text("You are on the latest version")

    def test_reload_stays_on_the_ride_if_the_lan_server_disappears(self):
        context = self.browser.new_context(service_workers="block")
        self.addCleanup(context.close)
        page = context.new_page()
        page.goto(self.url)
        page.set_input_files("#file", FIXTURES / "waypoints/side-panel.gpx")
        expect(page.locator("#ride-title")).to_have_text("Side panel")
        button = page.locator("#reload")
        expect(button).to_have_text("You are on the latest version")
        context.set_offline(True)
        button.dblclick()
        expect(page.locator("#release")).to_contain_text("Retry")
        expect(page.locator("#ride-title")).to_have_text("Side panel")
        context.set_offline(False)
        expect(button).to_have_text("You are on the latest version")
        with page.expect_navigation():
            button.dblclick()
        expect(page.locator("#ride-title")).to_have_text("Side panel")

    def test_reload_activates_waiting_release_and_restores_offline(self):
        page = self.open_controlled_page()
        self.open_ride("waypoints/side-panel.gpx")
        self.publish("manual")
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(page.locator("#reload")).to_contain_text("Update")
        expect(page).to_have_title("original GPeeks Companion")
        page.locator("#reload").tap()
        expect(page).to_have_title("manual GPeeks Companion")
        expect(page.locator("#ride-title")).to_have_text("Side panel")
        expect(page.locator("#reload")).to_have_text("You are on the latest version")
        self.context.set_offline(True)
        page.reload()
        expect(page).to_have_title("manual GPeeks Companion")
        expect(page.locator("#ride-title")).to_have_text("Side panel")

    def test_reload_checks_immediately_and_keeps_incomplete_release_out(self):
        page = self.open_controlled_page()
        button = page.locator("#reload")
        expect(button).to_have_text("You are on the latest version")
        self.publish("broken-reload", broken=True)
        button.tap()
        button.tap()
        expect(page.locator("#release")).to_contain_text("Retry")
        expect(page).to_have_title("original GPeeks Companion")
        self.publish("fixed")
        page.locator("#reload").tap()
        expect(page).to_have_title("fixed GPeeks Companion")

    def test_dashboard_appearance_survives_reload_and_follows_system(self):
        page = self.open_controlled_page()
        page.emulate_media(color_scheme="light")
        page.get_by_role("button", name="Settings").click()
        expect(page.get_by_role("radio", name="System")).to_be_checked()
        page.get_by_role("radio", name="Dark").check()
        expect(page.locator("html")).to_have_css("color-scheme", "dark")
        page.get_by_role("button", name="Close settings").click()
        self.open_ride("tracks/two-points.gpx")
        self.context.set_offline(True)
        page.reload()
        expect(page.locator("#dashboard")).to_be_visible()
        expect(page.locator("html")).to_have_css("color-scheme", "dark")
        page.get_by_role("button", name="Settings").click()
        expect(page.locator(".ride-info")).to_have_css("background-color", "rgb(32, 34, 38)")
        expect(page.get_by_role("radio", name="Dark")).to_be_checked()
        page.emulate_media(color_scheme="dark")
        page.get_by_role("radio", name="Light").check()
        expect(page.locator("html")).to_have_css("color-scheme", "light")
        expect(page.locator(".ride-info")).to_have_css("background-color", "rgb(255, 255, 255)")
        page.get_by_role("radio", name="System").check()
        expect(page.locator("html")).to_have_css("color-scheme", "dark")
        page.emulate_media(color_scheme="light")
        expect(page.locator("html")).to_have_css("color-scheme", "light")

    def test_map_dashboard_fits_only_the_track_with_distant_pins(self):
        page = self.page
        self.open_ride("waypoints/off-track.gpx")
        preview = page.locator("#map-slot #route-preview")
        line = preview.locator("polyline")
        far = page.locator('.map-pin[aria-label="50 km off"]')

        def check_card():
            expect(line).to_have_css("stroke", "rgb(242, 51, 64)")
            box = preview.bounding_box()
            route = line.bounding_box()
            self.assertAlmostEqual(route["x"], box["x"] + box["width"] / 2, delta=2)
            self.assertAlmostEqual(
                route["y"] + route["height"] / 2, box["y"] + box["height"] / 2, delta=2
            )
            self.assertAlmostEqual(route["y"] - box["y"], 32, delta=2)
            expect(preview.locator(".map-pin:visible, .route-end:visible")).to_have_count(0)
            self.assertTrue(preview.evaluate("el => el.scrollWidth === el.clientWidth"))

        check_card()
        self.show_map_dialog(page)
        expect(far).to_be_in_viewport()
        page.get_by_role("button", name="Back to ride").tap()
        expect(preview).to_be_visible()
        check_card()

    def test_map_loads_apple_on_demand_and_falls_back_offline(self):
        self.publish("apple", map_token="test-token")
        # Exercise the real loader and UI without an Apple account or remote requests.
        sdk = """
            const script = document.currentScript;
            window.mapkit = Object.assign(new EventTarget(), {
              token: script.dataset.token,
              Coordinate: class { constructor(lat, lon) { this.lat = lat; this.lon = lon; } },
              Style: class { constructor(options) { Object.assign(this, options); } },
              Padding: class {
                constructor(top = 0, right = 0, bottom = 0, left = 0) {
                  Object.assign(this, {top, right, bottom, left});
                }
              },
              PolylineOverlay: class {
                constructor(path, {style}) { Object.assign(this, {path, style}); }
              },
              Annotation: class extends EventTarget {
                constructor(location, factory, options) {
                  super();
                  Object.assign(this, options, {coordinate: location, node: factory()});
                }
              },
              Map: class {
                constructor() { window.testMap = this; }
                addOverlays(lines) { this.lines = lines; }
                pins = [];
                addAnnotations(pins) { this.pins.push(...pins); }
                removeAnnotations(pins) { this.pins = this.pins.filter(p => !pins.includes(p)); }
                showItems(items, { padding }) { this.count = items.length; this.padding = padding; }
                destroy() { this.destroyed = true; }
              }
            });
            window[script.dataset.callback]();
        """
        self.context.route(
            "https://cdn.apple-mapkit.com/**",
            lambda route: route.fulfill(content_type="text/javascript", body=sdk),
        )

        def check_route(inset, colour):
            padding = page.evaluate("testMap.padding")
            self.assertEqual(padding, {"top": inset, "right": inset, "bottom": inset, "left": inset})
            self.assertEqual(page.evaluate("testMap.lines[0].style.strokeColor"), colour)

        page = self.page
        self.mock_ride_location()
        page.goto(self.url)
        expect(page.locator("script[data-token]")).to_have_count(0)
        self.open_ride("waypoints/side-panel.gpx")
        expect(page.locator("#map-slot #apple-map")).to_be_visible()
        self.assertEqual(page.evaluate("testMap.count"), 1)
        check_route(32, "#f23340")
        self.assertEqual(page.evaluate("testMap.pins.length"), 0)
        page.get_by_role("button", name="Settings").click()
        page.get_by_role("radio", name="Dark").check()
        self.assertEqual(page.evaluate("testMap.colorScheme"), "dark")
        page.keyboard.press("Escape")
        page.locator("#map-slot").tap()
        expect(page.locator("#map-view")).to_be_hidden()
        self.assertEqual(page.evaluate("testMap.pins.length"), 0)
        page.evaluate("window.cardMap = testMap")
        self.show_map_dialog(page)
        self.assertTrue(page.evaluate("testMap === cardMap"))
        expect(page.locator("#apple-map")).to_be_visible()
        expect(page.locator("#route-preview")).to_be_hidden()
        self.assertEqual(page.evaluate("mapkit.token"), "test-token")
        self.assertEqual(page.evaluate("testMap.count"), 7)
        check_route(36, "#0678f9")
        self.assertEqual(page.evaluate("testMap.pins.length"), 6)
        page.get_by_role("button", name="Back to ride").tap()
        expect(page.locator("#map-slot #apple-map")).to_be_visible()
        self.assertEqual(page.evaluate("testMap.pins.length"), 0)
        self.assertEqual(page.evaluate("testMap.count"), 1)
        check_route(32, "#f23340")
        self.show_map_dialog(page)
        self.assertEqual(page.evaluate("testMap.pins.length"), 6)
        self.assertEqual(page.evaluate("testMap.lines[0].path.length"), 151)
        self.assertEqual(page.evaluate("testMap.pins[0].title"), "Spring")
        self.assertTrue(page.evaluate("testMap.pins[0].node.matches('.map-symbol')"))
        page.evaluate("sendFix(54.29, 13.09)")
        self.assertEqual(page.evaluate("testMap.pins.length"), 7)
        self.assertEqual(page.evaluate("testMap.pins.at(-1).node.className"), "map-rider")
        page.evaluate("sendFix(54.292, 13.09)")
        self.assertEqual(page.evaluate("testMap.pins.at(-1).coordinate.lat"), 54.292)
        self.assertEqual(page.evaluate("testMap.count"), 7)
        page.locator("#map-locate").tap()
        self.assertEqual(page.evaluate("testMap.count"), 8)
        page.evaluate("testMap.pins[0].dispatchEvent(new Event('select'))")
        expect(page.locator("#point-title")).to_have_text("Spring")
        page.get_by_role("button", name="Close details").click()
        self.context.set_offline(True)
        expect(page.locator("#apple-map")).to_be_hidden()
        self.assertTrue(page.evaluate("testMap.destroyed"))
        expect(page.locator("#route-preview .map-rider")).to_be_visible()
        page.get_by_role("button", name="Spring", exact=True).click()
        expect(page.locator("#map-detail")).to_contain_text("Tap behind the chapel")

    def test_timeline_uses_map_motifs_and_keeps_ride_colours(self):
        page = self.page
        self.mock_ride_location()
        self.open_ride("waypoints/all-kinds.gpx")
        self.show_map_dialog(page)
        shapes = """els => Object.fromEntries(els.map(el => [
          el.getAttribute('aria-label'), el.querySelector('path').getAttribute('d')
        ]))"""
        expected = page.locator(".map-pin").evaluate_all(shapes)
        self.assertEqual(len(expected), 14)
        page.get_by_role("button", name="Back to ride").tap()
        page.locator("#timeline").tap()
        pins = page.locator(".waypoint:not(.endpoint) .waypoint-pin")
        self.assertEqual(pins.evaluate_all(shapes), expected)
        warning = page.locator('.waypoint-pin[aria-label="Danger"]')
        colour = "el => getComputedStyle(el).backgroundColor"
        muted = page.locator('.waypoint-pin[aria-label="Water"] span').evaluate(colour)
        expect(warning.locator("span")).to_have_css("background-color", muted)
        page.evaluate("sendFix(54.277, 13.09)")
        expect(page.locator(".target .waypoint-pin")).to_have_accessible_name("Danger")
        expect(warning.locator("span")).not_to_have_css("background-color", muted)
        expect(warning.locator("path")).to_have_attribute("d", expected["Danger"])
        page.evaluate("sendFix(54.2804, 13.09)")
        expect(warning).to_have_text("✓")

    def test_map_all_kinds_and_live_dot_only_on_expanded_map(self):
        page = self.page
        self.mock_ride_location()
        self.open_ride("waypoints/all-kinds.gpx")
        page.evaluate("sendFix(54.235, 13.09)")
        expect(page.locator("#map-slot .map-rider")).to_have_count(0)
        self.show_map_dialog(page)
        icons = page.locator(".map-pin .map-symbol path")
        expect(icons).to_have_count(14)
        self.assertEqual(icons.evaluate_all("els => new Set(els.map(el => el.getAttribute('d'))).size"), 14)
        expect(page.locator('.map-pin[aria-label="Water"] .pin-dot')).to_have_css(
            "background-color", "rgb(0, 136, 255)"
        )
        dot = page.locator("#route-preview .map-rider")
        expect(dot).to_be_in_viewport()
        top = dot.bounding_box()["y"]
        page.evaluate("sendFix(54.25, 13.09)")
        self.assertLess(dot.bounding_box()["y"], top)
        page.evaluate("sendFix(54.25, 13.09, 120)")
        expect(dot).to_have_count(0)
        expect(page.locator("#map-locate")).to_be_hidden()
        page.evaluate("sendFix(54.25, 13.5)")
        page.locator("#map-locate").tap()
        expect(dot).to_be_in_viewport()
        page.get_by_role("button", name="Back to ride").tap()
        expect(dot).to_have_count(0)
        page.locator("#ride-points").tap()
        expect(page.locator("#map-list .pin-dot").first).to_have_text("1")
        expect(page.locator("#map-list .map-symbol")).to_have_count(0)

    def test_map_waypoint_metadata_and_hidden_points(self):
        page = self.page
        self.open_ride("waypoints/side-panel.gpx")
        self.show_map_dialog(page)
        view = page.get_by_role("dialog", name="Route map")
        expect(view).to_be_visible()
        expect(view.locator(".map-pin")).to_have_count(6)
        expect(view.get_by_role("button", name="Hidden spring")).to_have_count(0)
        view.get_by_role("button", name="Spring", exact=True).click()
        detail = page.get_by_role("dialog", name="Spring", exact=True)
        for text in ("Water", "1.5 km", "Tap behind the chapel", "10 min", "13.5 km", "105 m"):
            expect(detail).to_contain_text(text)
        expect(detail.get_by_role("link", name="Open in Apple Maps")).to_have_attribute(
            "href", "https://maps.apple.com/?ll=54.284%2C13.09&q=Spring"
        )
        page.keyboard.press("Escape")
        expect(view).to_be_visible()
        view.get_by_role("button", name="Waypoints", exact=True).click()
        listing = page.get_by_role("dialog", name="Waypoints")
        listing.get_by_role("button", name="Top", exact=True).click()
        detail = page.get_by_role("dialog", name="Top", exact=True)
        for text in ("Checkpoint", "Cut-off", "06:10", "late", "Planned arrival"):
            expect(detail).to_contain_text(text)
        page.keyboard.press("Escape")
        listing.get_by_role("button", name="Farm shop", exact=True).click()
        shop = page.get_by_role("dialog", name="Farm shop", exact=True)
        expect(shop).to_contain_text("Off track")
        expect(shop).not_to_contain_text("Planned arrival")
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        page.get_by_role("button", name="Back to ride").click()
        expect(view).to_be_hidden()
        self.expect_ride(page, "side-panel.gpx")

    def test_map_offline_segments_zoom_and_overlaps(self):
        page = self.open_controlled_page()
        self.context.set_offline(True)
        self.open_ride("tracks/two-segments-apart.gpx")
        self.show_map_dialog(page)
        view = page.get_by_role("dialog", name="Route map")
        expect(view.locator("polyline")).to_have_count(2)
        expect(view.get_by_role("button", name="Waypoints", exact=True)).to_be_disabled()
        page.get_by_role("button", name="Zoom in").click()
        self.assertTrue(page.locator("#route-preview").evaluate("el => el.scrollWidth > el.clientWidth"))
        page.get_by_role("button", name="Fit route").click()
        self.assertTrue(
            page.locator("#route-preview").evaluate("el => el.scrollWidth === el.clientWidth")
        )
        page.keyboard.press("Escape")
        self.open_ride("waypoints/overlapping.gpx")
        self.show_map_dialog(page)
        view.get_by_role("button", name="Waypoints", exact=True).click()
        listing = page.get_by_role("dialog", name="Waypoints")
        expect(listing.locator("#map-list button")).to_have_count(12)
        listing.locator("#map-list button").last.click()
        expect(page.locator("#map-detail")).to_be_visible()

    def test_map_names_render_as_text(self):
        self.open_ride("waypoints/names.gpx")
        page = self.page
        page.set_viewport_size({"width": 320, "height": 568})
        self.show_map_dialog(page)
        page.get_by_role("button", name="Waypoints", exact=True).click()
        page.locator("#map-list button").nth(4).click()
        expect(page.locator("#map-detail")).to_contain_text('Bakery <Müller> & Sons "on the corner"')
        page.keyboard.press("Escape")
        page.locator("#map-list button").nth(10).click()
        expect(page.locator("#map-detail")).to_contain_text("x" * 300)
        self.assertTrue(page.locator("#map-detail").evaluate("el => el.scrollWidth <= el.clientWidth"))

    def test_bundled_controls_and_location_help_work_offline(self):
        self.context.add_init_script("""{
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'denied'})}});
            Object.defineProperty(navigator, 'userAgent', {value: 'iPhone Version/26.0 Safari/604.1'});
        }""")
        page = self.open_controlled_page()
        self.context.set_offline(True)
        page.reload()
        expect(page.locator(".welcome")).to_have_css("display", "flex")
        page.locator("#location").click()
        expect(page.locator("#access")).to_contain_text("Website Settings", timeout=1200)
        expect(page.get_by_text("Location Services", exact=False).first).to_be_visible()
        page.get_by_role("button", name="Close location").click()
        with page.expect_file_chooser():
            page.get_by_role("button", name="Open GPX").click()

    def test_first_visit_without_worker_recovers_when_online(self):
        page = self.page
        worker = self.server.files.pop("/ride/sw.js")
        with page.expect_console_message(lambda msg: "Companion update unavailable" in msg.text):
            page.goto(self.url)
        page.set_input_files("#file", FIXTURES / "tracks/two-points.gpx")
        expect(page.locator("#ride-title")).to_have_text("Two points")

        self.server.files["/ride/sw.js"] = worker
        page.evaluate("window.dispatchEvent(new Event('online'))")
        page.wait_for_function("""async () =>
            (await navigator.serviceWorker.getRegistration())?.active?.state === 'activated'
        """)
        expect(page.locator("#ride-title")).to_have_text("Two points")

    def test_failed_release_and_deferred_update(self):
        page = self.open_controlled_page()
        page.evaluate("async () => { await caches.open('another-app'); }")
        page.set_input_files("#file", FIXTURES / "tracks/route.gpx")
        expect(page.locator("#ride-title")).to_have_text("Route")
        self.publish("incomplete", broken=True)
        page.evaluate("""async () => {
            const registration = await navigator.serviceWorker.ready;
            await registration.update();
        }""")
        page.wait_for_function("""async () => {
            const registration = await navigator.serviceWorker.getRegistration();
            return !registration.installing;
        }""")
        self.assertFalse(page.evaluate("async () => !!(await navigator.serviceWorker.ready).waiting"))
        self.publish("updated")
        page.evaluate("window.dispatchEvent(new Event('online'))")
        page.wait_for_function("async () => !!(await navigator.serviceWorker.getRegistration()).waiting")
        expect(page.locator("#ride-title")).to_have_text("Route")
        self.assertIn("<title>original ", page.evaluate("async () => (await fetch('./')).text()"))

        # Observe activation without keeping an app page open or guessing a timeout.
        observer = self.context.new_page()
        observer.goto(self.origin + "/observer.html")
        page.close()
        observer.wait_for_function("""async () => {
            const registration = await navigator.serviceWorker.getRegistration('/ride/');
            return !registration.waiting && registration.active?.state === 'activated';
        }""")
        keys = observer.evaluate("caches.keys()")
        self.assertEqual(len(keys), 2)
        self.assertIn("another-app", keys)
        self.context.set_offline(True)
        self.assertTrue(observer.goto(self.url).from_service_worker)
        self.assertTrue(observer.title().startswith("updated "))
        expect(observer.locator("#ride-title")).to_have_text("Route")


if __name__ == "__main__":
    if sys.argv[1:] == ["--install"]:
        subprocess.run([sys.executable, "-m", "playwright", "install", "webkit"], check=True)
    elif sys.argv[1:] == ["--parity"]:
        CompanionBrowser.compare_swift = True
        unittest.main(argv=[sys.argv[0], "-k", "gpx_parity"])
    else:
        unittest.main()
