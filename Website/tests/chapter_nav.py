"""With just site-start running, use uv run Website/tests/chapter_nav.py."""
# /// script
# dependencies = ["playwright"]
# ///

from playwright.sync_api import expect, sync_playwright


with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    nav = page.locator(".chapter-nav")
    back = nav.locator('a[href="#top"]')
    header = page.locator("header#top")

    for path, target in [("features", "waypoints"), ("mcp", "connect")]:
        url = f"http://localhost:4321/{path}/"
        for width in (1920, 1440, 1280, 810, 390):
            page.set_viewport_size({"width": width, "height": 750})
            page.goto(url)
            page.evaluate("document.fonts.ready")
            expect(back).to_be_hidden()
            link = nav.locator(f'a[href="#{target}"]')
            x = link.bounding_box()["x"]
            link.click()
            offset = 64 if width >= 810 else 0
            page.wait_for_function(
                "([id, y]) => Math.abs(document.getElementById(id).getBoundingClientRect().top - y) < 1",
                arg=[target, offset],
            )
            expect(link).to_have_attribute("aria-current", "location")
            if width < 810:
                expect(nav).not_to_be_in_viewport()
                expect(back).to_be_hidden()
                continue
            expect(back).to_be_visible()
            assert nav.bounding_box()["y"] == 0
            arrow = back.bounding_box()
            first = nav.locator("[data-chapters] a").first.bounding_box()
            assert arrow["x"] == 8
            assert arrow["x"] + arrow["width"] + 24 <= first["x"]
            assert link.bounding_box()["x"] == x
            back.press("Enter")
            expect(header).to_be_focused()
            expect(back).to_be_hidden()
            assert page.evaluate("scrollY") == 0

        # A direct link should also clear the bar when it is sticky.
        page.set_viewport_size({"width": 1280, "height": 750})
        page.goto(url + "#" + target)
        expect(back).to_be_visible()
        back.click()
        expect(header).to_be_in_viewport()
    browser.close()
