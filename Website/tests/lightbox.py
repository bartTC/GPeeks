"""With just site-start running, use uv run Website/tests/lightbox.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os

from playwright.sync_api import expect, sync_playwright


def widest(image):
    return image.evaluate("""img => {
        const last = img.srcset.split(',').pop().trim().split(' ')[0];
        return new URL(last, location.href).href;
    }""")


base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(viewport={"width": 1050, "height": 700})
    requests = []
    page.on("request", lambda request: requests.append(request.url))
    # Hold the decode separately from the transfer, even on a warm cache.
    page.add_init_script("""
        const decode = HTMLImageElement.prototype.decode;
        HTMLImageElement.prototype.decode = async function () {
            await decode.call(this);
            if (this.closest('#lightbox') && window.holdDecode) {
                await new Promise(resolve => window.releaseDecode = resolve);
            }
        };
    """)
    page.goto(f"{base}/features/")
    profile = page.locator("#daylight img").first
    stops = page.locator("#stops img").first
    dialog = page.locator("#lightbox")
    viewer = dialog.locator(".viewer")
    large = viewer.locator("img").first
    spinner = dialog.locator('[role="status"]')
    assert widest(profile) not in requests and widest(stops) not in requests

    page.evaluate("window.holdDecode = true")
    profile.click()
    expect(dialog).to_be_visible()
    page.wait_for_function("typeof window.releaseDecode === 'function'")
    expect(spinner).to_be_visible()
    expect(viewer).to_be_hidden()
    expect(dialog).to_have_css("background-color", "rgba(0, 0, 0, 0)")
    assert dialog.evaluate("d => getComputedStyle(d, '::backdrop').backgroundColor") == "rgba(0, 0, 0, 0)"
    page.keyboard.press("Escape")
    expect(dialog).to_be_hidden()

    # Finishing the first picture must not reveal the next one early.
    pending = []
    page.route(widest(stops), lambda route: pending.append(route))
    page.evaluate("window.holdDecode = false")
    with page.expect_request(widest(stops)):
        stops.press("Enter")
    expect(spinner).to_be_visible()
    page.evaluate("window.releaseDecode()")
    expect(viewer).to_be_hidden()
    expect(spinner).to_be_visible()
    pending[0].continue_()
    expect(large).to_be_visible()
    expect(large).to_have_attribute("alt", stops.get_attribute("alt"))
    expect(spinner).to_be_hidden()
    assert large.evaluate("img => img.complete && img.naturalWidth === 2160")
    large.click()
    expect(dialog).to_be_hidden()

    # The smaller picture still works if the full-size file is unavailable.
    page.emulate_media(reduced_motion="reduce")
    other = page.locator("#supply img").first
    page.route(widest(other), lambda route: route.abort())
    other.press("Space")
    expect(large).to_be_visible()
    expect(large).to_have_js_property("currentSrc", other.evaluate("img => img.currentSrc"))
    expect(viewer).to_have_css("animation-name", "none")
    expect(spinner).to_be_hidden()
    dialog.get_by_role("button", name="Close").click()
    expect(dialog).to_be_hidden()
    browser.close()
