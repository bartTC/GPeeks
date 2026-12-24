"""Check the time breakdown of a GPX file, calculated in the browser with Companion's code."""
# /// script
# dependencies = ["playwright"]
# ///

import os
from pathlib import Path
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright

base = os.environ.get("SITE_URL", "http://localhost:4321")
fixtures = Path(__file__).resolve().parents[2] / "Fixtures"


def seconds(text):
    """"2:26:34" or "07:37:55 +1" in seconds, a dash as zero."""
    if text == "–":
        return 0
    time, _, days = text.partition(" +")
    hours, minutes, rest = map(int, time.split(":"))
    return int(days or 0) * 86400 + hours * 3600 + minutes * 60 + rest


with sync_playwright() as playwright:
    browser = playwright.webkit.launch()
    page = browser.new_page(locale="en-GB")
    errors, external = [], []
    page.on("pageerror", lambda error: errors.append(str(error)))

    def check_origin(request):
        url = urlsplit(request.url)
        if url.scheme in ("http", "https") and url.netloc != urlsplit(base).netloc:
            external.append(request.url)

    page.on("request", check_origin)
    response = page.goto(base + "/docs/time-breakdown/")
    assert response.ok, response.status
    file, message = page.locator("#file"), page.locator("#message")
    result, rows = page.locator("#result"), page.locator("#waypoints tbody tr")
    position = page.get_by_role("slider", name="Position on the route")
    expect(result).to_be_hidden()

    def cells(row):
        return row.locator("th, td").all_inner_texts()

    def now():
        return dict(cells(row) for row in page.locator("#now tr").all())

    # The arrivals of the Mac's own plan, in Fixtures/route-plans/cutoffs-and-stops.md.
    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(page.locator("#name")).to_have_text("Cutoffs and stops")
    table = [cells(row) for row in rows.all()]
    assert [(row[0], row[6][:5]) for row in table] == [
        ("Start", "06:00"),
        ("CP1 easy", "07:37"),
        ("Lunch", "09:31"),
        ("CP2 tight", "11:10"),
        ("Hotel", "13:22"),
        ("CP3 missed", "22:48"),
        ("Finish", "00:12"),
    ], table
    # The parts of a leg lead from one arrival to the next. A break delays only what follows.
    for before, row in zip(table, table[1:]):
        riding, fatigue, stopped, breaks = map(seconds, row[2:6])
        assert seconds(before[6]) + riding + fatigue + stopped + breaks == seconds(row[6]), row
        assert breaks == seconds(before[7] or "–"), row
        # Five minutes per hour are a twelfth of the riding.
        assert abs(stopped - (riding + fatigue) / 12) <= 1, row
    assert table[2][7] == "0:45:00" and table[4][7] == "8:00:00"
    # 11:25 is a quarter of an hour after CP2, and 10:00 long before CP3.
    assert table[3][9].startswith("+0:14:") and table[5][9].startswith("−12:48:")

    # The finish cut-off is at 20:00 on the next day, 19 h 47 min after the arrival.
    assert table[-1][8] == "20:00:00 +1" and table[-1][9].startswith("+19:47:")
    expect(page.locator("#summary")).to_contain_text("20:00 +1")
    assert now()["Margin in the plan"] == table[-1][9]

    # A file edited in the meantime can be chosen again under the same name.
    with page.expect_file_chooser():
        file.click()
    expect(file).to_have_value("")
    expect(result).to_be_visible()

    page.get_by_label("From the start").check()
    finish = cells(rows.last)
    assert finish[5] == "8:45:00"
    assert seconds("06:00:00") + sum(map(seconds, finish[2:6])) == seconds(finish[6])

    # Without stopped time and breaks the rider needs the riding alone, whatever the position.
    planned = seconds(finish[6])
    riding, fatigue, stopped, breaks = map(seconds, finish[2:6])
    assert seconds(now()["= Arrival"]) == planned
    position.press("End")
    assert seconds(now()["= Arrival"]) == seconds("06:00:00") + riding + fatigue
    assert seconds(now()["Left out so far"]) == stopped + breaks
    page.get_by_label("Takes the breaks").check()
    assert seconds(now()["= Arrival"]) == planned - stopped
    page.get_by_label("Takes the stopped time").check()
    for key in ("End", "Home", "PageUp"):
        position.press(key)
        assert abs(seconds(now()["= Arrival"]) - planned) <= 1, key

    # At 10 km/h the 200.2 km take 20 h 1 min of riding, whatever part of it is fatigue.
    speed = page.get_by_label("Moving average in km/h")
    speed.fill("10")
    slow = cells(rows.last)
    assert abs(seconds(slow[2]) + seconds(slow[3]) - 72072) <= 60, slow
    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(speed).to_have_value("22.9")

    # The same file without fatigue and stopped time arrives earlier by what the page calls lost.
    def losses():
        terms = page.locator("#losses dt").all_inner_texts()
        return dict(zip(terms, page.locator("#losses dd").all_inner_texts()))

    lost = losses()
    assert fatigue > 0 and seconds(lost["Fatigue"]) == fatigue
    assert seconds(lost["Together"]) == fatigue + stopped
    gpx = (fixtures / "waypoints/cutoffs-and-stops.gpx").read_text()
    assert gpx.count(' fatigue="1"') == 1 and gpx.count(' pause="5"') == 1
    rested = gpx.replace(' fatigue="1"', ' fatigue="0"').replace(' pause="5"', ' pause="0"')
    file.set_input_files(
        {"name": "rested.gpx", "mimeType": "application/gpx+xml", "buffer": rested.encode()}
    )
    expect(page.locator("#losses dd").first).to_have_text("0:00:00")
    assert cells(rows.last)[6] == lost["Arrival without both"]
    assert cells(rows.last)[9] == lost["Margin without both"]
    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(page.locator("#losses dd").first).to_have_text(lost["Fatigue"])

    # The arrival at another point ends there and has the cut-off of that point.
    page.get_by_label("Arrival at").select_option("CP2 tight")
    position.press("End")
    assert now()["Position"] == "100.1 km" and now()["Cut-off"] == "11:25:00"

    # The demo route has no stopped time. Only the hour in Röbel makes a difference.
    page.get_by_role("button", name="Use the Companion demo route").click()
    expect(page.locator("#name")).to_have_text("MSR 2027")
    expect(page.locator("#summary")).to_contain_text("21:41")
    page.get_by_label("Takes the breaks").uncheck()
    position.press("End")
    assert now()["= Arrival"] == "20:41:19" and now()["Margin"] == "+3:18:41"

    # Without a start time there is nothing to compare a cut-off with.
    file.set_input_files(fixtures / "waypoints/cutoffs-without-start.gpx")
    expect(page.locator("#name")).not_to_have_text("MSR 2027")
    expect(page.locator("#summary dt")).to_have_text(["Time from the start"])
    page.get_by_label("For each leg").check()
    assert all(cells(row)[8:] == ["", ""] for row in rows.all())

    # The losses in the notes on fatigue are those of the demo route with other settings.
    demo = (Path(__file__).resolve().parents[1] / "src/assets/msr.gpx").read_text()
    assert demo.count(' fatigue="2"') == 1 and demo.count(' offset="-8"') == 1
    for row, fatigue in zip(page.locator("#example tbody tr").all(), (1, 2), strict=True):
        for noted, offset in zip(cells(row)[1:], (-8, 0), strict=True):
            name = f"Fatigue {fatigue}, offset {offset}"
            gpx = demo.replace(' fatigue="2"', f' fatigue="{fatigue}"')
            gpx = gpx.replace(' offset="-8"', f' offset="{offset}"')
            file.set_input_files(
                {"name": f"{name}.gpx", "mimeType": "application/gpx+xml", "buffer": gpx.encode()}
            )
            expect(page.locator("#settings")).to_contain_text(f"{fatigue} % per hour")
            expect(page.locator("#settings")).to_contain_text(f"{offset} km/h")
            assert abs(seconds(losses()["Fatigue"]) - seconds(noted + ":00")) <= 30, name

    # At a constant 20 km/h, 10 km take half an hour.
    file.set_input_files(fixtures / "tracks/no-elevation.gpx")
    expect(speed).to_have_value("")
    expect(result).to_be_hidden()
    speed.fill("20")
    expect(result).to_be_visible()
    assert abs(seconds(cells(rows.last)[6]) - 1800) <= 5
    expect(page.locator("#lost")).to_be_hidden()
    speed.fill("200")
    expect(page.locator("#speed-note")).to_have_text("Enter a moving average from 0.1 to 99.9 km/h.")
    expect(result).to_be_hidden()

    file.set_input_files(fixtures / "broken/not-xml.gpx")
    expect(message).to_have_text("This is not a GPX file with a track or route.")
    expect(page.locator("#opened")).to_be_hidden()

    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(message).to_be_empty()
    for width in (320, 390, 810, 1200):
        page.set_viewport_size({"width": width, "height": 850})
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), width
    page.add_script_tag(path=Path(__file__).resolve().parents[1] / "node_modules/axe-core/axe.min.js")
    violations = page.evaluate("""async () => (await axe.run(document, {
        runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']
    })).violations.map(v => [v.id, v.nodes.map(n => n.target.join(' '))])""")
    assert not violations, violations
    assert page.evaluate("localStorage.length + sessionStorage.length") == 0
    assert not errors, errors
    assert not external, external
    browser.close()
