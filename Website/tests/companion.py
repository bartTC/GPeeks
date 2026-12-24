"""Check the Companion page and its isolated ride simulator in WebKit."""
# /// script
# dependencies = ["playwright"]
# ///

import os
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
    expect(page.locator("#limits")).to_contain_text("No navigation")
    expect(page.locator("#limits")).to_contain_text("No background tracking")
    expect(page.locator("#limits")).to_contain_text("No activity recording")
    frame = page.frame_locator("#example iframe")
    page.locator("#example iframe").scroll_into_view_if_needed()
    expect(frame.locator("#ride-title")).to_have_text("MSR 2027")
    expect(frame.locator("#ride-points")).to_contain_text("7 Waypoints")
    controls = page.get_by_role("group", name="Ride playback")
    clock = page.locator(".phone time")
    slider = controls.get_by_role("slider", name="Simulated position")
    expect(clock).to_have_text("03:00")
    expect(slider).to_be_enabled()
    rate = controls.get_by_role("combobox", name="Playback speed")
    expect(rate).to_have_value("500")
    expect(frame.locator("#sim-rate")).to_have_value("500")
    assert frame.locator("body").evaluate("() => rates.at(-1)") == "500"
    expect(rate.locator("option")).to_have_text(["1×", "10×", "60×", "300×", "500×", "1000×"])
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
        phone = page.locator("#example iframe").bounding_box()
        status = clock.bounding_box()
        assert status["y"] + status["height"] <= phone["y"]
        assert phone["x"] <= status["x"] < phone["x"] + phone["width"] / 2
        if width < 810:
            assert panel["y"] + panel["height"] <= phone["y"], width
        else:
            assert panel["x"] + panel["width"] <= phone["x"], width
    frame.locator("#ride-points").click()
    frame.locator("#map-list").get_by_role("button", name="Rest Stop Röbel", exact=True).click()
    expect(frame.locator("#point-note")).to_contain_text("lunch")
    expect(frame.locator("#point-title")).to_have_text("Rest Stop Röbel")
    assert frame.locator("body").evaluate("() => accesses") == []
    page.reload()
    page.locator("#example iframe").scroll_into_view_if_needed()
    next_stop = controls.get_by_role("button", name="Next waypoint")
    previous = controls.get_by_role("button", name="Previous waypoint")
    expect(previous).to_be_disabled()
    # Playback should open the timeline directly from the dashboard.
    controls.get_by_role("button", name="Play", exact=True).click()
    expect(frame.locator("#ride-timeline")).to_be_visible()
    controls.get_by_role("button", name="Reset").click()
    # The first and last roads overlap. The initial heading must identify the outward leg.
    expect(frame.locator("#gps-notice")).to_be_hidden()
    for _ in range(4):
        next_stop.click()
    expect(frame.locator(".target .reached-name")).to_contain_text("Röbel")
    expect(clock).not_to_have_text("03:00")
    at_roebel = frame.locator("#sim-clock").text_content()
    expect(clock).to_have_text(at_roebel)
    expect(frame.locator("#sim-dock")).to_be_hidden()
    previous.click()
    expect(frame.locator(".target .reached-name")).to_contain_text("Schwarz")
    expect(clock).not_to_have_text(at_roebel)
    slider.press("End")
    expect(next_stop).to_be_disabled()
    expect(frame.locator("#leg-focus")).to_contain_text("Finished!")
    slider.press("Home")
    expect(clock).to_have_text("03:00")
    rate.select_option("1000")
    expect(frame.locator("#sim-rate")).to_have_value("1000")
    controls.get_by_role("button", name="Play", exact=True).click()
    expect(clock).not_to_have_text("03:00")
    controls.get_by_role("button", name="Pause", exact=True).click()
    controls.get_by_role("button", name="Reset").click()
    expect(rate).to_have_value("500")
    expect(frame.locator("#sim-rate")).to_have_value("500")
    assert frame.locator("body").evaluate("() => rates.slice(-2)") == ["1000", "500"]
    expect(clock).to_have_text("03:00")
    expect(slider).to_have_value("0")
    page.set_viewport_size({"width": 390, "height": 844})
    next_stop.click()
    expect(frame.locator(".target .reached-name")).to_contain_text("Feldberg")
    expect(clock).not_to_have_text("03:00")
    assert frame.locator("body").evaluate("() => accesses") == []
    assert not errors, errors
    assert not external, external
    plain = browser.new_page(java_script_enabled=False)
    plain.goto(base + "/companion/")
    expect(plain.locator("#overview a")).to_have_attribute("href", app)
    expect(plain.locator("#example noscript")).to_be_visible()
    expect(plain.locator("#limits h2")).to_be_visible()
    browser.close()
