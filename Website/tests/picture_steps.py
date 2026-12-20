"""With just site-start running, use uv run Website/tests/picture_steps.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os
import re

from playwright.sync_api import expect, sync_playwright


base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    # Hold the second picture even on a warm cache. The third can finish first.
    page.add_init_script("""
        const decode = HTMLImageElement.prototype.decode;
        const waiting = new Promise(resolve => window.releasePicture = resolve);
        HTMLImageElement.prototype.decode = async function () {
            await decode.call(this);
            if (window.holdBasics && this.matches('#map-picture img:nth-child(2), #profile-picture img')) {
                window.waitingFor = this.parentElement.id;
                await waiting;
            }
            if (this.matches(':is([data-conversation], #stops, #supply) img:nth-child(2)')) await waiting;
        };
    """)
    page.goto(f"{base}/mcp/")
    demo = page.locator("[data-conversation]").first
    images = demo.locator("img")
    buttons = demo.locator("button[aria-pressed]")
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

    page.goto(f"{base}/features/")
    stops = page.locator("#stops")
    stops.get_by_role("button", name="1 h stop", exact=True).click()
    expect(stops.locator("img").first).to_have_css("opacity", "1")

    supply = page.locator("#supply")
    pictures = supply.locator("img")
    captions = supply.locator(".grid.text-center > p")
    supply.get_by_role("button", name="Water", exact=True).click()
    expect(pictures.first).to_have_css("opacity", "1")
    expect(captions.first).to_be_visible()
    supply.get_by_role("button", name="Filter", exact=True).click()
    expect(pictures.nth(2)).to_have_css("opacity", "1")
    expect(captions.nth(2)).to_be_visible()
    page.evaluate("window.releasePicture()")
    expect(stops.locator("img").nth(1)).to_have_css("opacity", "1")
    expect(pictures.nth(2)).to_have_css("opacity", "1")
    supply.get_by_role("button", name="Add", exact=True).click()
    expect(pictures.nth(3)).to_have_css("opacity", "1")
    expect(captions.nth(3)).to_be_visible()

    daylight = page.locator("#daylight")
    starts = daylight.get_by_role("group", name="Start time")
    views = daylight.get_by_role("group", name="View", exact=True)
    active = daylight.locator("img:not([inert])")
    caption = daylight.locator(".grid.text-center > p:visible")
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

    basics = page.locator("#analysis")
    # Delay a map view and a topic. Neither should clear the picture or win a later race.
    page.goto(f"{base}/features/")
    page.evaluate("window.holdBasics = true")
    current = basics.locator("img:visible")
    apple = basics.locator("#map-picture img").first
    expect(apple).to_have_css("animation-name", "none")
    basics.get_by_role("button", name="Satellite", exact=True).click()
    page.wait_for_function("window.waitingFor === 'map-picture'")
    expect(apple).to_be_visible()
    basics.get_by_role("button", name="OpenStreetMap", exact=True).click()
    osm = basics.locator("#map-picture img").nth(2)
    expect(osm).to_be_visible()
    expect(osm).to_have_css("animation-name", "none")
    basics.locator("#profile h3 button").click()
    page.wait_for_function("window.waitingFor === 'profile-picture'")
    expect(osm).to_be_visible()
    basics.locator("#climbs h3 button").click()
    expect(basics.locator("#climbs-picture img")).to_be_visible()
    page.evaluate("window.releasePicture()")
    page.evaluate("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")
    expect(current).to_have_count(1)
    expect(current).to_have_attribute("src", re.compile("climbs"))
    expect(current).to_have_css("animation-name", "none")

    topics = ["map", "profile", "climbs", "surface", "gradient", "section"]
    for width in (1280, 810, 390, 320):
        page.set_viewport_size({"width": width, "height": 800})
        page.goto(f"{base}/features/")
        expect(basics.get_by_role("heading", level=3)).to_have_count(len(topics))
        expect(basics.locator("#map h3 button")).to_have_attribute("aria-expanded", "true")
        for topic in topics:
            row = basics.locator(f"#{topic}")
            button = row.locator("h3 button")
            if topic != "map":
                button.press("Enter")
            expect(button).to_have_attribute("aria-expanded", "true")
            expect(basics.locator('button[aria-expanded="true"]')).to_have_count(1)
            expect(basics.locator("p:visible")).to_have_count(1)
            expect(row.locator("p")).to_be_visible()
            expect(basics.locator("img:visible")).to_have_count(1)
            picture = basics.locator(f"#{topic}-picture img:visible")
            expect(picture).to_be_visible()
            assert basics.evaluate("node => node.scrollWidth <= node.clientWidth")
            frame = picture.bounding_box()
            text = row.bounding_box()
            if width >= 810:
                assert frame["x"] > text["x"] + text["width"]
            else:
                assert frame["y"] >= text["y"] + text["height"] - 1
            if topic in ("map", "gradient"):
                labels = (["Apple Maps", "Satellite", "OpenStreetMap", "CyclOSM"]
                          if topic == "map" else ["Gradient", "Average"])
                for index, label in enumerate(labels):
                    control = row.get_by_role("button", name=label, exact=True)
                    control.click()
                    expect(control).to_have_attribute("aria-pressed", "true")
                    expect(basics.locator(f"#{topic}-picture img").nth(index)).to_be_visible()
                    expect(page.locator("dialog")).not_to_be_visible()
        picture.click()
        expect(page.get_by_role("dialog").locator("img")).to_have_attribute("alt", picture.get_attribute("alt"))
        page.keyboard.press("Escape")

    page.goto(f"{base}/features/#climbs")
    expect(basics.locator("#climbs-picture img")).to_be_visible()
    page.goto(f"{base}/features/#surface")
    expect(basics.locator("#surface-picture img")).to_be_visible()

    # Swiping the picture changes the topic, including on a map with several styles.
    page.goto(f"{base}/features/#map")
    photo = basics.locator("#map-picture")
    expect(photo).to_be_visible()
    photo.dispatch_event("touchstart", {"touches": [{"identifier": 0, "clientX": 200, "clientY": 80}]})
    photo.dispatch_event("touchend", {"changedTouches": [{"identifier": 0, "clientX": 80, "clientY": 90}]})
    expect(basics.locator("#profile-picture img")).to_be_visible()

    static = browser.new_page(java_script_enabled=False)
    static.goto(f"{base}/features/")
    expect(static.locator("#analysis p:visible")).to_have_count(len(topics))
    expect(static.locator("#analysis img:visible")).to_have_count(1)
    expect(static.locator("#mcp img").last).to_be_visible()
    static.close()

    # The route changes as soon as the agent starts explaining the edits.
    page.set_viewport_size({"width": 1280, "height": 900})
    page.goto(f"{base}/features/#mcp")
    pair = page.locator("#mcp")
    before, after = pair.locator("img").all()
    thinking = pair.get_by_text("Thinking…", exact=True)
    expect(thinking).to_be_visible(timeout=20000)
    expect(before).to_be_visible()
    expect(after).to_be_hidden()
    expect(thinking).to_be_hidden()
    assert after.is_visible() and not before.is_visible()
    expect(pair.locator('[x-ref="reply"]')).to_contain_text("Sure!")
    expect(after).to_be_visible()

    page.emulate_media(reduced_motion="reduce")
    page.reload()
    expect(after).to_be_visible()
    expect(before).to_be_hidden()
    expect(thinking).to_be_hidden()
    page.emulate_media(reduced_motion="no-preference")

    views = page.get_by_role("group", name="GPeeks views")
    waypoints = views.get_by_role("button", name="Waypoints", exact=True)
    check = views.get_by_role("button", name="Waypoint check")
    route = page.locator("main").get_by_role("button", name="The first three rest stops")
    overlay = page.locator("main [data-zoom-overlay]")
    captions = page.locator("main .grid.text-center > p")
    device = page.locator("#devices")
    explore = page.get_by_role("link", name="Explore features")
    for width in (1280, 390):
        # Load at the target width so WebKit finishes reflow before measuring the switch.
        page.set_viewport_size({"width": width, "height": 800})
        page.goto(f"{base}/")
        expect(waypoints).to_have_attribute("aria-pressed", "true")
        invitation = page.locator("main section").filter(has=explore)
        expect(invitation.get_by_role("heading")).to_have_text("There’s more to your route.")
        expect(invitation.get_by_role("button")).to_have_count(0)
        expect(explore).to_have_attribute("href", "/features/")
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        expect(page.locator("main")).not_to_contain_text("Managing waypoints is at the heart")
        expect(device.get_by_role("group", name="Device screen").get_by_role("button")).to_have_text(["Waypoints", "Map"])
        expect(device.get_by_role("button", name="Waypoints", exact=True)).to_have_attribute("aria-pressed", "true")
        expect(device.get_by_role("button", name="Hammerhead Karoo showing the cut-offs")).to_be_visible()
        device.get_by_role("button", name="Map", exact=True).click()
        expect(device.get_by_role("button", name="Hammerhead Karoo showing the MSR route")).to_be_visible()
        device.get_by_role("tab", name="Garmin").click()
        expect(device.get_by_role("button", name="Garmin Edge 1050 showing the food stop")).to_be_visible()
        device.get_by_role("button", name="Waypoints", exact=True).click()
        expect(device.get_by_role("button", name="Garmin Edge 1050 listing course points")).to_be_visible()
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
        expect(device.get_by_role("button", name="Waypoints", exact=True)).to_have_attribute("aria-pressed", "true")
        route.click()
        expect(page.get_by_role("dialog").get_by_role("img", name="Hammerhead Karoo Check")).to_be_visible()
        page.keyboard.press("Escape")
        waypoints.click()
        expect(overlay).not_to_be_visible()
        route.click()
        expect(page.get_by_role("dialog").get_by_role("img")).to_have_count(1)
        page.keyboard.press("Escape")
    browser.close()
