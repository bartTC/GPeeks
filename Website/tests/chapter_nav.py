"""With just site-start running, use uv run Website/tests/chapter_nav.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    nav = page.locator(".chapter-nav")
    back = nav.locator('a[href="#top"]')
    header = page.locator("header#top")

    for path, target in [("features", "waypoints"), ("mcp", "connect"), ("companion", "limits")]:
        url = f"{base}/{path}/"
        for width in (1920, 1440, 1280, 810, 390):
            page.set_viewport_size({"width": width, "height": 750})
            page.goto(url)
            page.evaluate("document.fonts.ready")
            expect(header.locator("nav a")).to_have_text(
                ["Features", "MCP", "Companion", "Documentation"]
            )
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
    # Each chapter starts with its explanation on the left. The grey panel follows it.
    page.goto(f"{base}/features/")
    panels = page.locator(".feature-chapter > .feature-panel")
    expect(panels).to_have_count(8)
    expect(page.locator("#mcp .on-dark")).to_be_visible()
    expect(page.locator("#files article")).to_have_count(6)
    expect(page.locator("#mcp .feature-panel, #files .feature-panel")).to_have_count(0)
    for width in (1440, 810, 390):
        page.set_viewport_size({"width": width, "height": 850})
        for i, panel in enumerate(panels.all()):
            background = panel.evaluate("""node => {
                const style = getComputedStyle(node, '::before');
                return [style.clipPath, parseFloat(style.left), parseFloat(style.width)];
            }""")
            clip, left, size = background
            assert clip.startswith("polygon(")
            if i == 0:
                copy = panel.locator("#map")
                image = panel.locator("#map-picture")
            else:
                copy = panel.locator(".feature-copy")
                image = panel.locator(".feature-copy + div")
            text, picture = copy.bounding_box(), image.bounding_box()
            if width >= 1200 or (i == 0 and width >= 810):
                right = i in (3, 6)
                assert (text["x"] > picture["x"]) == right
                assert (left > 0) == right
                assert abs(size - panel.bounding_box()["width"] * 0.6) < 1
            else:
                assert text["y"] < picture["y"]
    browser.close()
