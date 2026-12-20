"""After just site-build, run python3 Website/tests/metadata.py."""

import json
import plistlib
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from xml.etree import ElementTree


class Head(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.meta = {}
        self.links = {}
        self.graph = []
        self.in_json = False
        self.feed(path.read_text().split("</head>")[0])

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if tag == "meta":
            self.meta[values.get("property") or values.get("name")] = values.get("content")
        elif tag == "link":
            self.links[values["rel"]] = values["href"]
        elif tag == "script":
            self.in_json = values.get("type") == "application/ld+json"

    def handle_endtag(self, tag):
        if tag == "script":
            self.in_json = False

    def handle_data(self, data):
        if self.in_json:
            self.graph.extend(json.loads(data)["@graph"])


root = Path(__file__).resolve().parents[2]
dist = root / "Website/dist"
product = json.loads((root / "Product.json").read_text())
info = plistlib.loads((root / "Info.plist").read_bytes())
site = product["website"].rstrip("/") + "/"
assert product["name"] == info["CFBundleDisplayName"]
assert f"Sitemap: {site}sitemap-index.xml" in (dist / "robots.txt").read_text()


def locations(path):
    return [node.text for node in ElementTree.parse(path).findall("./*/{*}loc")]


urls = []
for sitemap in locations(dist / "sitemap-index.xml"):
    assert sitemap.startswith(site)
    urls.extend(locations(dist / sitemap.removeprefix(site)))

pages = {urljoin(site, path.relative_to(dist).as_posix().removesuffix("index.html")): path
         for path in dist.rglob("index.html")}
assert sorted(urls) == sorted(pages)
assert not (dist / "styleguide").exists()
error = Head(dist / "404.html")
assert not error.graph and "canonical" not in error.links
for url, path in pages.items():
    head = Head(path)
    assert head.links["canonical"] == head.meta["og:url"] == url
    assert urljoin(url, head.links["sitemap"]) == site + "sitemap-index.xml"
    assert (dist / urlsplit(head.meta["og:image"]).path.lstrip("/")).is_file()
    node = head.graph[0]
    assert node["url"] == url and node["name"]
    assert node["description"] == head.meta["description"] == head.meta["og:description"]
    if url == site:
        website, app = head.graph
        assert website["@type"] == "WebSite" and app["@type"] == "SoftwareApplication"
        assert app["name"] == product["name"] and app["description"] == product["description"]
        assert app["sameAs"] == product["repository"]
        assert app["operatingSystem"] == f'macOS {info["LSMinimumSystemVersion"].removesuffix(".0")} or later'
    elif url == site + "docs/":
        assert node["@type"] == "CollectionPage"
    elif url.startswith(site + "docs/"):
        assert node["@type"] == "TechArticle" and node["headline"] == node["name"]
    else:
        assert node["@type"] == "WebPage"
