"""Check the Companion page and its isolated ride simulator in WebKit."""
# /// script
# dependencies = ["playwright"]
# ///

import os
from pathlib import Path
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")
app = "https://companion.gpeeks.app/"

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(reduced_motion="reduce")
    errors, external = [], []
    page.on("pageerror", lambda error: errors.append(str(error)))

    def check_origin(request):
        url = urlsplit(request.url)
        if url.scheme in ("http", "https") and url.netloc != urlsplit(base).netloc:
            external.append(request.url)

    page.on("request", check_origin)
    page.add_init_script("""if (window !== top) {
        window.accesses = [];
        window.rates = [];
        addEventListener('message', ({data}) => {
            if (data?.type === 'ride-control' && data.action === 'rate') rates.push(data.value);
        });
        for (const key of ['localStorage', 'sessionStorage', 'indexedDB']) {
            Object.defineProperty(window, key, {get() { accesses.push(key); }});
        }
        Object.defineProperty(navigator, 'geolocation', {get() { accesses.push('location'); }});
    }""")
    response = page.goto(base + "/companion/")
    assert response.ok, response.status
    expect(page.locator('header nav [aria-current="page"]')).to_have_text("Companion")
    expect(page.locator('footer a[href="/companion/"]')).to_have_count(1)
    expect(page.locator(f'main a[href="{app}"]')).to_have_count(2)
    expect(page.locator('.chapter-nav a[href="#example"]')).to_have_text("Demo")
    expect(page.locator("#example h2")).to_have_count(0)
    intro = page.locator("#example p:not(#play-note):not(:has(a))")
    expect(intro).to_have_count(2)
    expect(intro.first).to_contain_text("sample GPX file")
    expect(intro.last).to_contain_text("elevation profile")
    expect(page.locator("#limits")).to_contain_text("No navigation")
    expect(page.locator("#limits")).to_contain_text("No background tracking")
    expect(page.locator("#limits")).to_contain_text("No activity recording")
    download_line = page.locator("#example p:has(a[download])")
    expect(download_line).to_have_text("Download the MSR 2027.gpx used in this demo.")
    download = download_line.get_by_role("link", name="MSR 2027.gpx", exact=True)
    expect(download).to_be_visible()
    with page.expect_download() as save:
        download.click()
    assert save.value.suggested_filename == "MSR 2027.gpx"
    sample = Path(__file__).resolve().parents[1] / "src/assets/msr.gpx"
    assert save.value.path().read_bytes() == sample.read_bytes()
    frame = page.frame_locator("#example iframe")
    page.locator("#example iframe").scroll_into_view_if_needed()
    expect(frame.locator("#ride-title")).to_have_text("MSR 2027")
    expect(frame.locator("#ride-points")).to_contain_text("7 Waypoints")
    controls = page.get_by_role("group", name="Ride playback")
    clock = page.locator(".phone time")
    date = page.locator(".phone [data-date]")
    slider = controls.get_by_role("slider", name="Simulated position")
    expect(clock).to_have_text("03:00")
    expect(date).to_have_text("29 May")
    expect(date).to_have_css("font-size", "12px")
    expect(clock).to_have_css("font-size", "16px")
    play = controls.get_by_role("button", name="Play", exact=True)
    note = page.locator("#play-note")
    start = "Press Play to start a simulated ride."
    expect(slider).to_be_enabled()
    expect(note).to_be_visible()
    expect(note).to_have_text(start)
    expect(play).to_have_accessible_description(start)
    speeds = controls.get_by_role("radiogroup", name="Playback speed")
    expect(speeds.get_by_role("radio")).to_have_count(3)
    fastest = speeds.get_by_role("radio", name="1000×")
    expect(fastest).to_be_checked()
    expect(frame.locator("#sim-rate")).to_have_value("1000")
    assert frame.locator("body").evaluate("() => rates.at(-1)") == "1000"
    take_break = controls.get_by_role("button", name="Simulate a 30-minute break")
    reset = controls.get_by_role("button", name="Reset")
    hints = controls.locator("span:visible")
    expect(controls.get_by_role("button")).to_have_count(3)
    expect(clock).to_be_visible()
    for width in (320, 390, 810, 1200, 1440):
        page.set_viewport_size({"width": width, "height": 850})
        page.evaluate("document.fonts.ready")
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), width
        assert page.locator("header nav a").evaluate_all(
            "links => new Set(links.map(a => a.offsetTop)).size === 1"
        ), width
        assert frame.locator("body").evaluate("el => el.scrollWidth <= innerWidth"), width
        panel = controls.bounding_box()
        row = [controls.get_by_role("button", name="Play", exact=True), slider, speeds, take_break, reset]
        boxes = [item.bounding_box() for item in row]
        assert all(abs(box["y"] + box["height"]/2 - panel["y"] - panel["height"]/2) < 1
                   for box in boxes), width
        assert all(a["x"] + a["width"] <= b["x"] for a, b in zip(boxes, boxes[1:])), width
        assert boxes[1]["width"] >= 64, width
        arrow = note.locator("svg").bounding_box()
        assert abs(arrow["x"] + 6 - boxes[0]["x"] - boxes[0]["width"] / 2) < 1, width
        for control in [*speeds.get_by_role("radio").all(), take_break, reset]:
            control.hover()
            expect(hints).to_have_text([control.get_attribute("aria-label")])
            icon = control.bounding_box()
            hint = hints.bounding_box()
            offset = hint["x"] + hint["width"] / 2 - icon["x"] - icon["width"] / 2
            assert abs(offset) < 1, (width, control.get_attribute("aria-label"), offset)
            assert hint["y"] + hint["height"] <= icon["y"]
            assert 0 <= hint["x"] and hint["x"] + hint["width"] <= width
        page.mouse.move(0, 0)
        expect(hints).to_have_count(0)
        phone = page.locator("#example iframe").bounding_box()
        status = clock.bounding_box()
        stamp = date.bounding_box()
        island = page.locator(".phone .bg-black").bounding_box()
        assert status["x"] + status["width"] < stamp["x"], width
        assert stamp["x"] + stamp["width"] + 4 <= island["x"], width
        date_center = stamp["y"] + stamp["height"] / 2
        clock_center = status["y"] + status["height"] / 2
        assert abs(date_center - clock_center) < 1, width
        assert status["y"] + status["height"] <= phone["y"]
        assert phone["x"] <= status["x"] < phone["x"] + phone["width"] / 2
        text = intro.last.bounding_box()
        link = download_line.bounding_box()
        assert text["y"] + text["height"] <= link["y"], width
        gap = panel["y"] - link["y"] - link["height"]
        assert abs(gap - 40) < 1, (width, gap)
        assert abs(link["x"] - text["x"]) < 1, width
        if width < 810:
            assert panel["y"] + panel["height"] <= status["y"], width
        else:
            assert panel["x"] + panel["width"] <= phone["x"], width
            assert text["x"] + text["width"] <= phone["x"], width
    frame.locator("#ride-points").click()
    frame.locator("#map-list").get_by_role("button", name="Rest Stop Röbel", exact=True).click()
    expect(frame.locator("#point-note")).to_contain_text("lunch")
    expect(frame.locator("#point-title")).to_have_text("Rest Stop Röbel")
    assert frame.locator("body").evaluate("() => accesses") == []
    page.reload()
    page.locator("#example iframe").scroll_into_view_if_needed()
    expect(frame.locator("#ride-title")).to_have_text("MSR 2027")
    # Replace the sample with a local file, without any upload or saved ride.
    requests = []
    page.on("request", lambda request: requests.append(request.url))
    with page.expect_file_chooser() as picker:
        frame.locator("#replace").click()
    # Start just before midnight in the route's time zone, two hours ahead of UTC.
    route = Path(__file__).resolve().parents[2] / "Fixtures/waypoints/cutoffs-and-stops.gpx"
    picker.value.set_files({
        "name": route.name,
        "mimeType": "application/gpx+xml",
        "buffer": route.read_bytes().replace(b"2027-07-23T06:00:00+02:00", b"2027-07-22T23:45:00+02:00"),
    })
    expect(frame.locator("#ride-title")).to_have_text("Cutoffs and stops")
    expect(frame.locator("#sim-rate")).to_have_value("1000")
    assert frame.locator("body").evaluate("() => accesses") == []
    assert not requests, requests
    expect(clock).to_have_text("23:45")
    expect(date).to_have_text("22 Jul")
    take_break.click()
    expect(clock).to_have_text("00:15")
    expect(date).to_have_text("23 Jul")
    reset.click()
    expect(date).to_have_text("22 Jul")
    expect(frame.locator("#ride-timeline")).to_be_hidden()
    expect(frame.locator("#ride-title")).to_have_text("Cutoffs and stops")
    expect(frame.locator("#timeline")).to_be_enabled()
    page.reload()
    page.locator("#example iframe").scroll_into_view_if_needed()
    expect(frame.locator("#ride-title")).to_have_text("MSR 2027")
    # Playback should open the timeline directly from the dashboard.
    before_play = controls.bounding_box()
    play.click()
    expect(frame.locator("#ride-timeline")).to_be_visible()
    expect(note).to_be_hidden()
    assert controls.bounding_box() == before_play
    reset.click()
    expect(frame.locator("#ride-timeline")).to_be_hidden()
    expect(play).to_be_enabled()
    expect(note).to_be_visible()
    expect(play).to_have_accessible_description(start)
    frame.locator("#timeline").click()
    # The organiser lists 24:00 on Saturday, midnight at the start of Sunday.
    expect(frame.locator(".finish .deadline")).to_have_text("00:00 +1")
    # The first and last roads overlap. The initial heading must identify the outward leg.
    expect(frame.locator("#gps-notice")).to_be_hidden()
    expect(frame.locator("#sim-dock")).to_be_hidden()
    notes = frame.get_by_role("button", name="Ride notes")
    expect(notes).to_be_visible()
    notes.click()
    ride_notes = frame.locator("#ride-notes")
    expect(ride_notes).to_contain_text("Rice cakes and bananas until Röbel")
    expect(ride_notes).to_contain_text("one gel every 20 minutes")
    ride_notes.get_by_role("button", name="Close notes").click()
    # WebKit can scroll the outer page to reveal the first control of a sliding sheet.
    # Click in viewport coordinates so Playwright does not scroll the frame itself.
    page.emulate_media(reduced_motion="no-preference")
    more = frame.locator("#ride-timeline").get_by_role("button", name="More", exact=True)
    alarm = frame.get_by_role("button", name="Alarm", exact=True)
    sheet = frame.locator("#alarm-sheet")
    for width, top in [(1200, 160), (390, 300)]:
        page.set_viewport_size({"width": width, "height": 750})
        page.locator("#example iframe").evaluate(
            "(el, top) => scrollBy(0, el.getBoundingClientRect().top - top)", top
        )
        before = page.evaluate("scrollY")
        for button in (more, alarm):
            expect(button).to_be_visible()
            box = button.bounding_box()
            page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
        expect(sheet).to_be_visible()
        sheet.evaluate("el => Promise.all(el.getAnimations().map(a => a.finished))")
        assert page.evaluate("scrollY") == before, (width, before, page.evaluate("scrollY"))
        page.keyboard.press("Escape")
        expect(sheet).to_be_hidden()
        assert page.evaluate("scrollY") == before, width
    page.emulate_media(reduced_motion="reduce")
    page.set_viewport_size({"width": 1440, "height": 850})

    take_break.click()
    expect(clock).to_have_text("03:30")
    expect(note).to_be_hidden()
    expect(slider).to_have_value("0")
    expect(play).to_be_enabled()
    take_break.click()
    expect(clock).to_have_text("04:00")
    expect(slider).to_have_value("0")
    more.click()
    alarm.click()
    expect(sheet).to_be_visible()
    reset.click()
    expect(sheet).to_be_hidden()
    expect(frame.locator("#ride-timeline")).to_be_hidden()
    expect(clock).to_have_text("03:00")

    def drag_position(start, end):
        slider.scroll_into_view_if_needed()
        box = slider.bounding_box()
        y = box["y"] + box["height"] / 2
        page.mouse.move(box["x"] + box["width"] * start, y)
        page.mouse.down()
        page.mouse.move(box["x"] + box["width"] * end, y, steps=8)
        page.mouse.up()
        page.wait_for_function(
            "end => Math.abs(document.querySelector('#position').valueAsNumber - end) < 0.06", arg=end
        )

    expect(note).to_be_visible()
    drag_position(0.01, 0.75)
    expect(note).to_be_hidden()
    expect(clock).not_to_have_text("03:00")
    expect(clock).to_have_text(frame.locator("#sim-clock").text_content())
    later = clock.text_content()
    drag_position(0.75, 0.25)
    expect(clock).not_to_have_text(later)
    expect(clock).to_have_text(frame.locator("#sim-clock").text_content())
    slider.press("End")
    expect(play).to_be_disabled()
    expect(take_break).to_be_disabled()
    expect(note).to_be_hidden()
    expect(frame.locator("#leg-focus")).to_contain_text("Finished!")
    slider.press("Home")
    expect(note).to_be_hidden()
    expect(clock).to_have_text("03:00")
    # Keyboard focus must not leave a second tooltip when the pointer takes over.
    fastest.focus()
    expect(hints).to_have_text(["Set playback speed to 1000×"])
    fastest.press("Escape")
    expect(hints).to_have_count(0)
    slider.press("Home")
    fastest.focus()
    expect(hints).to_have_count(1)
    for speed in ("60", "1000", "300"):
        choice = speeds.get_by_role("radio", name=speed + "×")
        choice.hover()
        expect(hints).to_have_count(1)
        expect(hints).to_have_text(f"Set playback speed to {speed}×")
        choice.click()
        expect(choice).to_be_checked()
        expect(frame.locator("#sim-rate")).to_have_value(speed)
    take_break.hover()
    expect(hints).to_have_text(["Simulate a 30-minute break"])
    page.mouse.move(0, 0)
    expect(hints).to_have_count(0)
    play.click()
    expect(clock).not_to_have_text("03:00")
    take_break.click()
    controls.get_by_role("button", name="Pause", exact=True).click()
    reset.click()
    expect(fastest).to_be_checked()
    expect(frame.locator("#sim-rate")).to_have_value("1000")
    assert frame.locator("body").evaluate("() => rates.at(-1)") == "1000"
    expect(clock).to_have_text("03:00")
    expect(slider).to_have_value("0")
    # Even at the start, Reset must restore the website speed from the simulator default.
    speeds.get_by_role("radio", name="60×").click()
    expect(frame.locator("#sim-rate")).to_have_value("60")
    reset.click()
    expect(frame.locator("#sim-rate")).to_have_value("1000")
    page.set_viewport_size({"width": 390, "height": 844})
    drag_position(0.01, 0.5)
    expect(clock).not_to_have_text("03:00")
    assert frame.locator("body").evaluate("() => accesses") == []
    # A ride without elevation needs an average before playback can start.
    page.reload()
    page.locator("#example iframe").scroll_into_view_if_needed()
    frame.locator("#file").set_input_files(route.parents[1] / "tracks/no-elevation.gpx")
    expect(play).to_be_disabled()
    expect(note).to_be_visible()
    reason = "Disabled until you set the average speed in the Companion."
    expect(note).to_have_text(reason)
    expect(play).to_have_accessible_description(reason)
    for width in (320, 390, 1200):
        page.set_viewport_size({"width": width, "height": 850})
        button = play.bounding_box()
        arrow = note.locator("svg").bounding_box()
        assert arrow["y"] >= button["y"] + button["height"], width
        assert abs(arrow["x"] + 6 - button["x"] - button["width"] / 2) < 1, width
    frame.locator("#timeline").click()
    frame.locator("#pace").click()
    frame.locator("#speed-whole").press_sequentially("21")
    frame.get_by_role("button", name="Apply from here").click()
    expect(play).to_be_enabled()
    expect(note).to_be_hidden()
    reset.click()
    expect(play).to_be_disabled()
    expect(note).to_be_visible()
    expect(note).to_have_text(reason)
    assert not errors, errors
    assert not external, external
    plain = browser.new_page(java_script_enabled=False)
    plain.goto(base + "/companion/")
    expect(plain.locator("#overview a")).to_have_attribute("href", app)
    expect(plain.locator('#example a[download="MSR 2027.gpx"]')).to_be_visible()
    expect(plain.locator("#example noscript")).to_be_visible()
    expect(plain.locator("#limits h2")).to_be_visible()
    browser.close()
