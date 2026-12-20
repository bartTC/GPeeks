"""Run just site-build, then uv run Website/tests/accessibility.py with just site-start running."""
# /// script
# dependencies = ["playwright"]
# ///

import os
import sys
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")
website = Path(__file__).resolve().parents[1]
dist = website / "dist"
assert (dist / "index.html").exists(), "Run just site-build first"
failures = []

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(reduced_motion="reduce")
    page.add_init_script(path=website / "node_modules/axe-core/axe.min.js")
    for path in sorted(dist.rglob("*.html")):
        route = "/" + path.relative_to(dist).as_posix().removesuffix("index.html")
        if route == "/styleguide/":
            continue
        response = page.goto(base + route)
        assert response.ok or (route == "/404.html" and response.status == 404), route
        expect(page.locator("main")).to_have_count(1)
        violations = page.evaluate("""async () => {
            const result = await axe.run(document, {
                runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']
            });
            return result.violations.map(v => [v.id, v.nodes.map(n => n.target.join(' '))]);
        }""")
        for rule, targets in violations:
            failures.append(f"{route} {rule}: {', '.join(targets)}")

    assert not failures, "\n" + "\n".join(failures)

    page.goto(base + "/")
    # Option-Tab includes links in macOS WebKit.
    page.keyboard.press("Alt+Tab" if sys.platform == "darwin" else "Tab")
    expect(page.get_by_role("link", name="Skip to content")).to_be_focused()
    page.keyboard.press("Enter")
    expect(page.locator("main")).to_be_focused()

    tabs = page.get_by_role("tab")
    tabs.first.focus()
    for key, index in [("End", 3), ("Home", 0), ("ArrowRight", 1)]:
        page.keyboard.press(key)
        expect(tabs.nth(index)).to_be_focused()
        expect(tabs.nth(index)).to_have_attribute("aria-selected", "true")
    page.keyboard.press("Tab")
    zoom = page.get_by_role("tabpanel").get_by_role("button", name="Enlarge image: Garmin")
    expect(zoom).to_be_focused()
    expect(zoom).to_have_attribute("aria-haspopup", "dialog")
    for key in ["Enter", "Space"]:
        page.keyboard.press(key)
        expect(page.get_by_role("dialog")).to_be_visible()
        page.keyboard.press("Escape")
        expect(zoom).to_be_focused()

    page.goto(base + "/features/")
    supply = page.locator("#supply")
    supply.get_by_role("button", name="Water", exact=True).click()
    expect(supply.locator('[aria-live="polite"]')).to_contain_text("2 of 4")
    browser.close()
