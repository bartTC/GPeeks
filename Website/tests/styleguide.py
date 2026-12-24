"""With just site-start running, use uv run Website/tests/styleguide.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os
import re
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

website = Path(__file__).resolve().parents[1]
components = website / "src" / "components"
names = sorted(file.stem for file in components.glob("*.astro"))
design = (website / "DESIGN.md").read_text()
catalogue = design.split("\n## Components\n")[1].split("\n## ")[0]
groups = re.findall(r"^### (.+)$", catalogue, re.MULTILINE)
entries = re.findall(r"^#### (.+)$", catalogue, re.MULTILINE)
assert sorted(entries) == names
assert len(groups) == len(set(groups))
theme = (website / "src/styles/global.css").read_text()

base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(reduced_motion="reduce")
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    response = page.goto(f"{base}/styleguide/")
    assert response.ok
    expect(page.locator("html")).to_have_attribute("lang", "en")
    examples = page.locator("[data-example]")
    assert examples.evaluate_all("nodes => nodes.map(n => n.id)") == entries
    assert page.locator("[data-group] h3").all_text_contents() == groups
    assert page.locator("[data-jump]").all_text_contents() == entries
    assert page.locator("[data-group]").evaluate_all("groups => groups.every(g => g.querySelector('a'))")
    for selector in (".purpose", ".rules"):
        texts = examples.locator(selector).all_text_contents()
        assert len(texts) == len(names) and all(t.strip() for t in texts)
    assert examples.locator(".rules a").evaluate_all(
        "links => links.every(a => !a.hash || document.getElementById(a.hash.slice(1)))"
    )
    assert examples.evaluate_all("nodes => nodes.every(n => n.querySelector('.preview').childElementCount)")
    # IDs in the Astro dev toolbar's shadow roots belong to separate trees.
    ids = page.evaluate("Array.from(document.querySelectorAll('[id]'), node => node.id)")
    assert len(set(ids)) == len(ids)

    page.get_by_role("button", name="Colour", exact=True).click()
    colours = re.findall(r"--(color-[\w-]+):\s*([^;]+);", theme)
    assert colours and page.locator("[data-colour]").evaluate_all(
        "nodes => nodes.map(n => [n.dataset.colour, n.querySelector('code').textContent])"
    ) == [list(pair) for pair in colours]
    page.locator("#show-Typography").click()
    expect(page.locator("#Colour")).to_be_hidden()
    sizes = re.findall(r"--(text-[\w-]+)--line-height:", theme)
    assert sizes and page.locator(".specimen code").all_text_contents() == sizes
    display = page.locator(".specimen .sample").first
    desktop = display.evaluate("node => parseFloat(getComputedStyle(node).fontSize)")
    page.set_viewport_size({"width": 390, "height": 800})
    assert display.evaluate("node => parseFloat(getComputedStyle(node).fontSize)") < desktop
    page.locator("#show-Spacing").click()
    expect(page.locator("[data-length]").first).to_have_text("4 px")
    page.locator("#show-Grid").click()
    for width, count in ((320, 1), (810, 2), (1280, 12)):
        page.set_viewport_size({"width": width, "height": 800})
        expect(page.locator("[data-grid] > div:visible")).to_have_count(count)
        expect(page.locator("[data-grid-size]")).to_contain_text(f"{count} column")
        assert page.locator("[data-grid]").evaluate("node => node.scrollWidth <= node.clientWidth")
    page.locator("#show-Grid").click()

    showcase = page.locator("#FeatureShowcase .preview")
    showcase.get_by_role("button", name="Pick out the climbs").click()
    expect(showcase.locator("#sample-climbs-picture img")).to_be_visible()
    expect(showcase.locator("img:visible")).to_have_count(1)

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
    steps.get_by_text("Design rules", exact=True).click()
    expect(steps.locator(".rules")).to_contain_text("alternate")
    steps.get_by_text("Source code · PictureSteps.astro").click()
    expect(steps.locator("pre")).to_contain_text("import Pagination")
    steps.get_by_role("link", name="Pagination", exact=True).click()
    expect(page.locator("#Pagination")).to_be_in_viewport()
    expect(search).to_have_value("")

    select = page.get_by_role("combobox", name="Filter by page")
    select.select_option("MCP")
    expect(page.locator("#MCPTools")).to_be_visible()
    expect(page.locator("#Gallery")).to_be_hidden()
    select.select_option("Companion")
    expect(page.locator("#ReferenceList")).to_be_visible()
    expect(page.locator("#DemoSection")).to_be_visible()
    expect(page.locator("#MCPTools")).to_be_hidden()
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
