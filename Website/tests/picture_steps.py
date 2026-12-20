"""With just site-start running, use uv run Website/tests/picture_steps.py."""
# /// script
# dependencies = ["playwright"]
# ///

import re

from playwright.sync_api import expect, sync_playwright


with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    # Hold the second picture even on a warm cache. The third can finish first.
    page.add_init_script("""
        const decode = HTMLImageElement.prototype.decode;
        const waiting = new Promise(resolve => window.releasePicture = resolve);
        HTMLImageElement.prototype.decode = async function () {
            await decode.call(this);
            if (this.matches(':is([data-conversation], #stops, #supply) img:nth-child(2)')) await waiting;
        };
    """)
    page.goto("http://localhost:4321/mcp/")
    demo = page.locator("[data-conversation]").first
    images = demo.locator("img")
    buttons = demo.get_by_role("button")
    chat = demo.locator(".transcript")
    assert images.evaluate_all("images => images.every(image => image.loading === 'eager')")

    chat.evaluate("chat => chat.scrollTop = chat.querySelectorAll('h3')[1].offsetTop")
    expect(buttons.nth(1)).to_have_attribute("aria-pressed", "true")
    expect(images.nth(0)).to_have_css("opacity", "1")
    buttons.nth(2).click()
    expect(images.nth(2)).to_have_css("opacity", "1")
    page.evaluate("window.releasePicture()")
    page.evaluate("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")
    expect(images.nth(2)).to_have_css("opacity", "1")
    buttons.nth(1).click()
    expect(images.nth(1)).to_have_css("opacity", "1")

    page.goto("http://localhost:4321/features/")
    stops = page.locator("#stops")
    stops.get_by_role("button", name="1 h stop").click()
    expect(stops.locator("img").first).to_have_css("opacity", "1")

    supply = page.locator("#supply")
    pictures = supply.locator("img")
    captions = supply.locator("[aria-live] p")
    supply.get_by_role("button", name="Water").click()
    expect(pictures.first).to_have_css("opacity", "1")
    expect(captions.first).to_be_visible()
    supply.get_by_role("button", name="Filter").click()
    expect(pictures.nth(2)).to_have_css("opacity", "1")
    expect(captions.nth(2)).to_be_visible()
    page.evaluate("window.releasePicture()")
    expect(stops.locator("img").nth(1)).to_have_css("opacity", "1")
    expect(pictures.nth(2)).to_have_css("opacity", "1")
    supply.get_by_role("button", name="Add").click()
    expect(pictures.nth(3)).to_have_css("opacity", "1")
    expect(captions.nth(3)).to_be_visible()

    daylight = page.locator("#daylight")
    starts = daylight.get_by_role("group", name="Start time")
    views = daylight.get_by_role("group", name="View", exact=True)
    active = daylight.locator("img:not([inert])")
    caption = daylight.locator("[aria-live] p:visible")
    for view in ("Stages", "Profile"):
        previous = starts.locator('[aria-pressed="true"]').inner_text()
        views.get_by_role("button", name=view).press("Enter")
        expect(starts.get_by_role("button", name=previous)).to_have_attribute("aria-pressed", "true")
        for start, arrival in [("08:00", "20:15"), ("06:00", "18:15"), ("03:30", "18:30")]:
            starts.get_by_role("button", name=start).click()
            expect(views.get_by_role("button", name=view)).to_have_attribute("aria-pressed", "true")
            expect(active).to_have_count(1)
            expect(active).to_have_attribute("src", re.compile(f"{view.lower()}-{start.replace(':', '')}"))
            expect(active).to_have_attribute("height", "710")
            expect(caption).to_contain_text(arrival)
    for width in (1280, 390):
        page.set_viewport_size({"width": width, "height": 800})
        frame = active.bounding_box()
        dots = views.bounding_box()
        bottom = frame["y"] + frame["height"]
        assert frame["y"] < dots["y"] < dots["y"] + dots["height"] < bottom < starts.bounding_box()["y"]
        views.get_by_role("button", name="Stages").click()
        expect(page.locator("dialog")).not_to_be_visible()
        views.get_by_role("button", name="Profile").click()

    galleries = [
        ("#map", "#profile", "Choose your map", ["Apple Maps", "Satellite", "OpenStreetMap", "CyclOSM"]),
        ("#gradient", "#section", "Find the steepest stretches", ["Gradient", "Average"]),
    ]
    for width in (1280, 390):
        page.set_viewport_size({"width": width, "height": 800})
        for selector, neighbour, title, labels in galleries:
            gallery = page.locator(selector)
            gallery.scroll_into_view_if_needed()
            controls = gallery.get_by_role("group", name=title)
            expect(controls.get_by_role("button")).to_have_count(len(labels))
            frame = gallery.locator("img").first.bounding_box()
            bar = controls.bounding_box()
            assert frame["y"] < bar["y"] < bar["y"] + bar["height"] < frame["y"] + frame["height"]
            if width == 1280:
                top = gallery.locator("h3").bounding_box()["y"]
                assert abs(top - page.locator(f"{neighbour} h3").bounding_box()["y"]) < 1
            for index, label in enumerate(labels):
                button = controls.get_by_role("button", name=label, exact=True)
                button.click()
                expect(button).to_have_attribute("aria-pressed", "true")
                expect(gallery.locator("img").nth(index)).to_have_css("opacity", "1")
                expect(gallery.locator("img:not([inert])")).to_have_count(1)
                expect(page.locator("dialog")).not_to_be_visible()

    views = page.get_by_role("group", name="GPeeks views")
    waypoints = views.get_by_role("button", name="Waypoints", exact=True)
    check = views.get_by_role("button", name="Waypoint check")
    route = page.locator("main").get_by_role("img", name="The first three rest stops")
    overlay = page.locator("main [data-zoom-overlay]")
    captions = page.locator("main [aria-live] p")
    device = page.locator("#devices")
    explore = page.get_by_role("link", name="Explore features")
    for width in (1280, 390):
        # Load at the target width so WebKit finishes reflow before measuring the switch.
        page.set_viewport_size({"width": width, "height": 800})
        page.goto("http://localhost:4321/")
        expect(waypoints).to_have_attribute("aria-pressed", "true")
        expect(page.locator("main")).not_to_contain_text("Managing waypoints is at the heart")
        device.get_by_role("tab", name="Garmin").click()
        device.get_by_role("button", name="Waypoints").click()
        route.evaluate("img => img.decode()")
        page.evaluate("document.fonts.ready")
        views.scroll_into_view_if_needed()
        expect(captions.first).to_be_visible()
        expect(overlay).not_to_be_visible()
        positions = {item: item.bounding_box() for item in (route, views, device, explore)}
        positions[overlay] = positions[route]
        check.click()
        expect(overlay).to_be_visible()
        expect(route).to_have_css("opacity", "1")
        expect(captions.last).to_be_visible()
        expect(captions.first).not_to_be_visible()
        # WebKit rounds fractional pixels differently as the responsive images load.
        for item, before in positions.items():
            after = item.bounding_box()
            assert all(abs(after[key] - before[key]) < 1 for key in before), (width, before, after)
        expect(device.get_by_role("tab", name="Garmin")).to_have_attribute("aria-selected", "true")
        expect(device.get_by_role("button", name="Waypoints")).to_have_attribute("aria-pressed", "true")
        route.click()
        expect(page.get_by_role("dialog").get_by_role("img", name="Hammerhead Karoo Check")).to_be_visible()
        page.keyboard.press("Escape")
        waypoints.click()
        expect(overlay).not_to_be_visible()
        route.click()
        expect(page.get_by_role("dialog").get_by_role("img")).to_have_count(1)
        page.keyboard.press("Escape")
    browser.close()
