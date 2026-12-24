"""With just site-start running, use uv run Website/tests/docs_links.py."""
# /// script
# dependencies = ["playwright"]
# ///

import os

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")

with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()

    # Product links share one decorative mark. Navigation stays plain.
    for path in ("/", "/mcp/", "/companion/", "/features/"):
        page.goto(base + path)
        links = page.locator('main a[href^="/docs/"]')
        assert links.count() > 0
        for link in links.all():
            expect(link.locator('svg[aria-hidden="true"]')).to_have_count(1)
        expect(page.locator('main a.text-link:not([href^="/docs/"]) svg')).to_have_count(0)
        expect(page.locator('header a[href^="/docs/"] svg, footer a[href^="/docs/"] svg')).to_have_count(0)
        # A link in the credits keeps the space before it.
        expect(page.locator("footer")).to_contain_text("© OpenStreetMap contributors, under")
        expect(page.locator("footer")).to_contain_text("Mapzen. All services and their terms")

    expect(page.locator('#heights a')).to_have_accessible_name("How elevation data works")
    expect(page.locator('#gpx a')).to_have_accessible_name("How saving a GPX file works")
    page.locator("#heights a svg").click()
    expect(page).to_have_url(f"{base}/docs/elevation-data/")
    expect(page.locator("article a svg")).to_have_count(0)

    page.goto(f"{base}/mcp/#control")
    cards = page.locator("#control")
    expect(cards.locator("a h3, a p, h3 a")).to_have_count(0)
    links = cards.get_by_role("link")
    expect(links).to_have_text(["How Undo works", "How saving works", "How data access works"])
    for width in (1280, 390):
        page.set_viewport_size({"width": width, "height": 800})
        positions = []
        for heading, link in zip(cards.locator("h3").all(), links.all(), strict=True):
            copy = heading.locator("+ div").bounding_box()
            y = link.bounding_box()["y"]
            assert y > copy["y"] + copy["height"]
            positions.append(y)
        if width == 1280:
            assert max(positions) - min(positions) < 1

    page.goto(f"{base}/docs/")
    expect(page.locator('main a[href^="/docs/"] svg')).to_have_count(0)
    intro = page.get_by_text("GPeeks is open source, and so is the reasoning")
    expect(page.locator("main .page > svg")).to_have_count(0)
    for width in (320, 810, 1280):
        page.set_viewport_size({"width": width, "height": 800})
        assert abs(intro.bounding_box()["x"] - page.locator("main section ul").first.bounding_box()["x"]) < 1
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")

    first = page.locator("main section").first
    expect(first.locator("h2")).to_have_text("Changelog")
    # The titles say enough. Only the browser and search engines get a description.
    expect(first.locator("li a > span:first-child")).to_have_text(["GPeeks for Mac", "GPeeks Companion", "GPeeks Skill"])
    expect(page.locator('main a[href="/features/"]')).to_have_count(0)
    for index, app in enumerate(("mac", "companion", "skill")):
        first.locator("a").nth(index).click()
        expect(page).to_have_url(f"{base}/docs/{app}-changelog/")
        article = page.locator("article")
        expect(article.locator("time").first).to_be_visible()
        expect(article).not_to_contain_text("Unreleased")
        title = f"{app.title()} Changelog"
        expect(page.locator("main h1")).to_have_text(title)
        expect(page).to_have_title(f"{title} · GPeeks")
        assert page.locator('meta[name="description"]').get_attribute("content").startswith("What’s new in")
        # The left column leads to all three and marks the one that is open.
        logs = page.locator('[data-contents] li a[href$="-changelog/"]')
        expect(logs).to_have_text(["Mac Changelog", "Companion Changelog", "Skill Changelog"])
        expect(page.locator('[data-contents] a[aria-current="page"]')).to_have_text(title)
        expect(page.locator('[data-contents] > a[href$="/docs/"]')).to_have_text("← Overview")
        # Following the headings of the article leaves that mark alone.
        page.mouse.wheel(0, 2000)
        page.wait_for_function("scrollY > 0")
        page.evaluate("() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)))")
        expect(page.locator('[data-contents] a[aria-current="page"]')).to_have_text(title)
        if app != "mac":
            expect(article.locator("h2 + ul")).to_have_count(article.locator("h2").count())
            expect(article.locator("li > time")).to_have_count(article.locator("li").count())
        if "SITE_URL" in os.environ:
            # The static build must contain only real releases and months.
            expect(article.locator("h2 span")).to_have_count(0)
        for width in (320, 810, 1280):
            page.set_viewport_size({"width": width, "height": 800})
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        page.goto(f"{base}/docs/")

    page.goto(f"{base}/docs/external-services/")
    article = page.locator("article")
    expect(article.get_by_role("link", name="Data on the Mac and on the network")).to_have_attribute(
        "href", "../data-on-disk/"
    )
    skill = article.get_by_role("link", name="Use the GPeeks skill")
    expect(skill).to_have_count(1)
    skill.click()
    expect(page).to_have_url(f"{base}/mcp/#skill")
    expect(page.locator('#skill a[download="gpeeks.zip"]')).to_be_visible()

    comparison = page.locator("#skill details")
    table = comparison.locator("table")
    expect(table).to_be_hidden()
    for width in (320, 810, 1280):
        page.set_viewport_size({"width": width, "height": 800})
        comparison.locator("summary").press("Enter")
        expect(table).to_be_visible()
        expect(table.get_by_role("columnheader")).to_have_text(["MCP", "GPeeks skill"])
        assert table.evaluate("el => el.scrollWidth <= el.parentElement.clientWidth")
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        comparison.locator("summary").press("Space")
        expect(table).to_be_hidden()

    page.goto(f"{base}/docs/contributing/")
    expect(page.locator('article a[href="../architecture/#the-map"]')).to_have_count(1)
    # Freeze the animation clock so the check is independent of the frame rate.
    page.clock.install(time="2026-01-01T12:00:00Z")
    page.goto(f"{base}/docs/architecture/")
    page.evaluate("document.fonts.ready")
    page.clock.pause_at("2026-01-01T12:01:00Z")
    contents = page.locator("[data-contents]")
    link = contents.locator('a[href="#the-map"]')
    target = page.locator("#the-map")
    inset = contents.evaluate("nav => parseFloat(getComputedStyle(nav).top)")
    distance = target.bounding_box()["y"] - inset
    link.evaluate("a => a.click()")
    page.clock.run_for(150)
    # Halfway through a 300 ms cubic ease-out, about 7/8 of the distance is covered.
    progress = page.evaluate("scrollY") / distance
    assert 0.82 < progress < 0.90, progress
    expect(link).to_have_attribute("aria-current", "location")
    page.clock.run_for(170)
    expect(page).to_have_url(f"{base}/docs/architecture/#the-map")
    expect(target).to_be_focused()
    assert abs(target.bounding_box()["y"] - contents.bounding_box()["y"]) < 1

    # Reduced motion follows the native anchor without waiting for another frame.
    # Load the page anew: an open one learns of the setting only with its next frame, and a
    # click before that starts the animation, which the paused clock never finishes.
    page.emulate_media(reduced_motion="reduce")
    page.goto(f"{base}/docs/architecture/")
    contents.locator("li a").first.evaluate("a => a.click()")
    assert abs(page.locator("article h2").first.bounding_box()["y"] - inset) < 1

    # A direct link should leave the same space above the heading.
    page.goto(f"{base}/docs/architecture/#the-map")
    assert abs(target.bounding_box()["y"] - inset) < 1
    browser.close()
