"""With just site-start running, use uv run Website/tests/docs_links.py."""
# /// script
# dependencies = ["playwright"]
# ///

from playwright.sync_api import expect, sync_playwright


with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page()
    base = "http://localhost:4321"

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

    page.goto(f"{base}/docs/contributing/")
    expect(page.locator('article a[href="../architecture/#the-map"]')).to_have_count(1)
    browser.close()
