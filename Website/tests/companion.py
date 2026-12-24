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
    for width in (320, 390, 810, 1200, 1440):
        page.set_viewport_size({"width": width, "height": 850})
        page.evaluate("document.fonts.ready")
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), width
        assert page.locator("header nav a").evaluate_all(
            "links => new Set(links.map(a => a.offsetTop)).size === 1"
        ), width
        assert frame.locator("body").evaluate("el => el.scrollWidth <= innerWidth"), width
    frame.locator("#ride-points").click()
    frame.locator("#map-list").get_by_role("button", name="Rest Stop Röbel", exact=True).click()
    expect(frame.locator("#point-note")).to_contain_text("lunch")
    expect(frame.locator("#point-title")).to_have_text("Rest Stop Röbel")
    assert frame.locator("body").evaluate("() => accesses") == []
    page.reload()
    page.locator("#example iframe").scroll_into_view_if_needed()
    frame.locator("#timeline").click()
    frame.locator("#sim-toggle").click()
    frame.locator("#sim-next").click()
    frame.locator("#sim-close").click()
    expect(frame.locator(".target .reached-name")).to_contain_text("Feldberg")
    assert frame.locator("body").evaluate("() => accesses") == []
    assert not errors, errors
    assert not external, external
    plain = browser.new_page(java_script_enabled=False)
    plain.goto(base + "/companion/")
    expect(plain.locator("#overview a")).to_have_attribute("href", app)
    expect(plain.locator("#example noscript")).to_be_visible()
    expect(plain.locator("#limits h2")).to_be_visible()
    browser.close()
