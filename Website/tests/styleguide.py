"""With just site-start running, use uv run Website/tests/styleguide.py."""
# /// script
# dependencies = ["playwright"]
# ///

import re
from pathlib import Path

from playwright.sync_api import expect, sync_playwright


components = Path(__file__).resolve().parents[1] / "src" / "components"
names = sorted(file.stem for file in components.glob("*.astro"))

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(reduced_motion="reduce")
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    response = page.goto("http://localhost:4321/styleguide/")
    assert response.ok
    expect(page.locator("html")).to_have_attribute("lang", "en")
    examples = page.locator("[data-example]")
    assert sorted(examples.evaluate_all("nodes => nodes.map(n => n.id)")) == names
    assert sorted(page.locator("[data-jump]").all_text_contents()) == names
    assert examples.evaluate_all("nodes => nodes.every(n => n.querySelector('.preview').childElementCount)")
    ids = page.locator("[id]").evaluate_all("nodes => nodes.map(n => n.id)")
    assert len(set(ids)) == len(ids)

    search = page.get_by_role("searchbox", name="Search components")
    search.fill("picturesteps")
    expect(page.get_by_role("status")).to_have_text("1 result")
    expect(page.locator("[data-example]:visible")).to_have_count(1)
    page.locator('[data-jump="PictureSteps"]').click()
    steps = page.locator("#PictureSteps")
    steps.get_by_role("button", name="06:00").click()
    steps.get_by_role("button", name="Stages").click()
    active = steps.locator("img:not([inert])")
    expect(active).to_have_attribute("src", re.compile("stages-0600"))
    active.click()
    expect(page.get_by_role("dialog")).to_be_visible()
    page.keyboard.press("Escape")
    steps.locator("summary").click()
    expect(steps.locator("pre")).to_contain_text("import Pagination")
    steps.get_by_role("link", name="Pagination", exact=True).click()
    expect(page.locator("#Pagination")).to_be_in_viewport()
    expect(search).to_have_value("")

    select = page.get_by_role("combobox", name="Filter by page")
    select.select_option("MCP")
    expect(page.locator("#MCPTools")).to_be_visible()
    expect(page.locator("#Gallery")).to_be_hidden()
    select.select_option("unused")
    expect(page.locator("#DividerBand")).to_be_visible()
    expect(page.locator("#Header")).to_be_hidden()
    select.select_option("")
    expect(page.get_by_role("status")).to_have_text(f"{len(names)} results")
    expect(page.locator("[data-example]:visible")).to_have_count(len(names))
    for width in (390, 1280):
        page.set_viewport_size({"width": width, "height": 800})
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    assert not errors, errors
    browser.close()
