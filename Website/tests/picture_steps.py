"""With just site-start running, use uv run Website/tests/picture_steps.py."""
# /// script
# dependencies = ["playwright"]
# ///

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
    browser.close()
