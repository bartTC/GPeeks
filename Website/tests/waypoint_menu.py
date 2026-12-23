"""With just site-start running, use uv run Website/tests/waypoint_menu.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    page.goto(f"{base}/features/")
    feature = page.locator("#waypoint-editor")
    picture = feature.locator("[data-zoom]")
    menu = feature.locator("[data-zoom-overlay]")
    mouse = feature.locator("[data-waypoint-demo] svg")
    expect(menu).to_have_count(1)
    picture.scroll_into_view_if_needed()
    expect(mouse).to_be_visible()
    frame = picture.bounding_box()

    # Seek the loop instead of waiting for the mouse to move in real time.
    for phase, opacity in [(0.05, "0"), (0.5, "1"), (0.95, "0"), (1.5, "1")]:
        feature.evaluate("""(feature, phase) => {
            for (const animation of feature.getAnimations({subtree: true})) {
                animation.pause();
                animation.currentTime = phase * animation.effect.getTiming().duration;
            }
        }""", phase)
        expect(menu).to_have_css("opacity", opacity)
        tip = mouse.bounding_box()
        if opacity == "1":
            assert abs((tip["x"] - frame["x"]) / frame["width"] - 957 / 2160) < 0.003
            assert abs((tip["y"] - frame["y"]) / frame["height"] - 460 / 1620) < 0.003
        else:
            assert tip["x"] < frame["x"] + frame["width"] * 0.40

    # A click through the simulated menu enlarges the whole picture with the menu open.
    picture.click(position={"x": frame["width"] * 0.53, "y": frame["height"] * 0.5})
    enlarged = page.locator("dialog [data-zoom-overlay]")
    expect(enlarged).to_have_css("opacity", "1")
    assert enlarged.evaluate("menu => menu.getAnimations().length") == 0
    page.keyboard.press("Escape")
    page.locator("#cut-offs [data-zoom]").click()
    expect(page.locator("dialog")).to_be_visible()
    expect(enlarged).to_have_count(0)
    page.keyboard.press("Escape")

    page.emulate_media(reduced_motion="reduce")
    picture.scroll_into_view_if_needed()
    expect(menu).to_have_css("opacity", "1")
    expect(mouse).to_be_hidden()
    assert menu.evaluate("menu => menu.getAnimations().length") == 0
    browser.close()
