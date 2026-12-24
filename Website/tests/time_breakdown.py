"""Check the time breakdown of a GPX file, calculated in the browser with Companion's code."""
# /// script
# dependencies = ["playwright"]
# ///

import base64
import os
import re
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
    page.locator("#physics-only").click()
    expect(page.locator("#analysis .plot")).to_be_visible()

    def change(key, value, end="Enter"):
        """Click the text of a setting, change it in the field that appears, and leave the field."""
        page.locator(f"#value-{key}").click()
        entry = page.locator(f'#settings [name="{key}"]')
        expect(entry).to_be_focused()
        if key == "bike":
            entry.select_option(value)
        else:
            entry.fill(value)
        if end:
            entry.press(end)
            expect(entry).to_be_hidden()
            expect(page.locator(f"#value-{key}")).to_be_focused()

    def cells(row):
        return row.locator("th, td").all_inner_texts()

    def now():
        return dict(cells(row) for row in page.locator("#now tr").all())

    # The arrivals of the Mac's own plan, in Fixtures/route-plans/cutoffs-and-stops.md.
    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(page.locator("#name")).to_have_text("Cutoffs and stops")
    expect(page.get_by_label("From the start")).to_be_checked()
    expect(rows.last.locator("td").nth(5)).to_have_text("18:12:14")
    page.get_by_label("For each leg").check()
    table = [cells(row) for row in rows.all()]
    assert [(row[0], row[8][:5]) for row in table] == [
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
        assert riding + fatigue + stopped + breaks == seconds(row[6]), row
        assert seconds(before[8]) + seconds(row[6]) == seconds(row[8]), row
        assert breaks == seconds(before[7] or "–"), row
        # Five minutes per hour are a twelfth of the riding.
        assert abs(stopped - (riding + fatigue) / 12) <= 1, row
    assert table[2][7] == "0:45:00" and table[4][7] == "8:00:00"
    # 11:25 is a quarter of an hour after CP2, and 10:00 long before CP3.
    assert table[3][10].startswith("+0:14:") and table[5][10].startswith("−12:48:")

    # The finish cut-off is at 20:00 on the next day, 19 h 47 min after the arrival.
    assert table[-1][9] == "20:00:00 +1" and table[-1][10].startswith("+19:47:")
    expect(page.locator("#clock")).to_have_text(
        "Start 06:00, arrival 00:12 +1, cut-off 20:00 +1, margin +19 h 48 min"
    )
    assert now()["Margin in the plan"] == table[-1][10]
    # The Mac's plan has 18:12 h in total.
    expect(page.locator("#summary dt")).to_have_text(["Total"])
    expect(page.locator("#summary dd")).to_have_text(["18 h 12 min"])

    # A file edited in the meantime can be chosen again under the same name.
    with page.expect_file_chooser():
        file.click()
    expect(file).to_have_value("")
    expect(result).to_be_visible()

    page.get_by_label("From the start").check()
    finish = cells(rows.last)
    assert finish[5] == "8:45:00"
    assert sum(map(seconds, finish[2:6])) == seconds(finish[6])
    assert seconds("06:00:00") + seconds(finish[6]) == seconds(finish[8])

    page.get_by_role("button", name="Forecast", exact=True).click()
    # Without stopped time and breaks the rider needs the riding alone, whatever the position.
    planned = seconds(finish[6])
    riding, fatigue, stopped, breaks = map(seconds, finish[2:6])
    assert seconds(now()["= Duration"]) == planned
    position.press("End")
    assert seconds(now()["= Duration"]) == riding + fatigue
    assert seconds(now()["Left out so far"]) == stopped + breaks
    page.get_by_label("Takes the breaks").check()
    assert seconds(now()["= Duration"]) == planned - stopped
    page.get_by_label("Takes the stopped time").check()
    for key in ("End", "Home", "PageUp"):
        position.press(key)
        assert abs(seconds(now()["= Duration"]) - planned) <= 1, key

    page.get_by_role("button", name="Breakdown", exact=True).click()
    # The average is calculated until one is entered. At 10 km/h the 200.2 km take 20 h 1 min
    # of riding, whatever part of it is fatigue, and the stopped time is a twelfth on top.
    average = page.locator("#value-speed")
    idle = page.locator("#settings .idle")
    calculate = page.get_by_role("button", name="Calculate the average")
    expect(average).to_have_text("= 22.9 km/h")
    expect(idle).to_have_count(0)
    expect(calculate).to_be_hidden()
    change("speed", "10")
    slow = cells(rows.last)
    assert abs(seconds(slow[2]) + seconds(slow[3]) - 72072) <= 60, slow
    expect(average).to_have_text("10 km/h")
    # The settings in grey keep the entered average and the duration. Stopped time does not.
    greyed = {"power": "200", "mass": "70", "bike": "road", "maxSpeed": "60", "fatigue": "3", "offset": "2"}
    expect(idle).to_have_count(len(greyed))
    for key, value in greyed.items():
        expect(page.locator(f"#value-{key}")).to_have_class(re.compile(r"\bidle\b"))
        change(key, value)
        expect(average).to_have_text("10 km/h")
        assert cells(rows.last)[6] == slow[6], key
    change("pauseMinutes", "10")
    expect(average).to_have_text("10 km/h")
    assert abs(seconds(cells(rows.last)[6]) - seconds(slow[6]) - 72072 / 12) <= 60
    # The average can be calculated again, from the settings as they are now.
    calculate.click()
    expect(average).to_have_text(re.compile(r"^= (?!22\.9)"))
    expect(idle).to_have_count(0)
    page.get_by_role("button", name="Reset to the file").click()
    expect(average).to_have_text("= 22.9 km/h")
    # An empty entry means the same.
    change("speed", "10")
    change("speed", "")
    expect(average).to_have_text("= 22.9 km/h")
    assert seconds(cells(rows.last)[6]) == planned

    # The same file without fatigue and stopped time is shorter by what the page calls lost.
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
    assert cells(rows.last)[6] == lost["Duration without both"]
    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(page.locator("#losses dd").first).to_have_text(lost["Fatigue"])

    # The settings are text until they are clicked. Changing them does the same as another file.
    texts = page.locator("#settings [data-setting] button")
    unchanged = ["150 W", "90 kg", "Gravel bike", "45 km/h", "5 min", "1 %", "0 km/h", "= 22.9 km/h"]
    expect(texts).to_have_text(unchanged)
    expect(page.locator("#settings :is(input, select):visible")).to_have_count(0)
    expect(page.get_by_role("button", name="Average power 150 W", exact=True)).to_be_visible()
    in_file = page.locator("#summary dt", has_text="With the values in the file")
    reset = page.get_by_role("button", name="Reset to the file")
    expect(in_file).to_have_count(0)
    expect(reset).to_be_hidden()
    change("fatigue", "0")
    change("pauseMinutes", "0")
    expect(page.locator("#value-fatigue")).to_have_text("0 %")
    assert cells(rows.last)[6] == lost["Duration without both"]
    expect(in_file.locator("xpath=following-sibling::dd")).to_have_text("18 h 12 min")
    difference = page.locator("#summary dt", has_text="Difference")
    shorter = difference.locator("xpath=following-sibling::dd").inner_text()
    assert shorter.startswith("−") and abs(seconds(shorter[1:]) - fatigue - stopped) <= 1
    reset.click()
    expect(texts).to_have_text(unchanged)
    expect(in_file).to_have_count(0)
    # Each setting has an effect in the expected direction.
    for key, value, later in [
        ("power", "120", True),
        ("mass", "80", False),
        ("bike", "road", False),
        ("maxSpeed", "20", True),
        ("pauseMinutes", "10", True),
        ("offset", "2", False),
    ]:
        change(key, value)
        assert (seconds(cells(rows.last)[6]) > planned) == later, key
        reset.click()
        assert seconds(cells(rows.last)[6]) == planned, key
    # Escape takes the change back, and so does a value that Companion would not read.
    change("power", "300", "Escape")
    expect(texts).to_have_text(unchanged)
    change("power", "0", None)
    expect(page.locator('[name="power"]')).to_have_attribute("aria-invalid", "true")
    expect(result).to_be_hidden()
    page.locator("#name").click()
    expect(texts).to_have_text(unchanged)
    expect(result).to_be_visible()
    assert seconds(cells(rows.last)[6]) == planned
    # An empty optional setting takes Companion's default.
    change("maxSpeed", "")
    expect(page.locator("#value-maxSpeed")).to_have_text("45 km/h (default)")
    assert seconds(cells(rows.last)[6]) == planned

    # The duration to another point ends there and has the margin of that point.
    page.get_by_role("button", name="Forecast", exact=True).click()
    page.get_by_label("Duration to").select_option("CP2 tight")
    position.press("End")
    assert now()["Position"] == "100.1 km" and now()["Margin in the plan"] == table[3][10]

    # The demo route has no stopped time. Only the hour in Röbel makes a difference.
    page.get_by_role("button", name="Use the Companion demo route").click()
    expect(page.locator("#name")).to_have_text("MSR 2027")
    expect(page.locator("#clock")).to_contain_text("arrival 15:16")
    page.get_by_role("button", name="Forecast", exact=True).click()
    page.get_by_label("Takes the breaks").uncheck()
    position.press("End")
    assert now()["= Duration"] == "11:15:58" and now()["Margin to the cut-off"] == "+9:44:02"

    # Without a start time there is nothing to compare a cut-off with.
    file.set_input_files(fixtures / "waypoints/cutoffs-without-start.gpx")
    expect(page.locator("#name")).not_to_have_text("MSR 2027")
    expect(page.locator("#clock")).to_be_empty()
    assert "Margin to the cut-off" not in now()
    page.get_by_label("For each leg").check()
    assert all(cells(row)[8:] == ["", "", ""] for row in rows.all())

    # The technical notes share the desktop columns of the Companion reference lists.
    notes = page.locator("#fatigue")
    expect(notes.locator("article").first).to_be_visible()
    # No minimum page width. Only the data table may scroll horizontally.
    for width in (768, 809, 810, 1024, 1280):
        page.set_viewport_size({"width": width, "height": 800})
        sheet = page.locator("#breakdown").bounding_box()
        assert sheet["width"] <= width, (width, sheet)
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), width
        for section in notes.locator("section").all():
            title = section.get_by_role("heading", level=3).bounding_box()
            content = section.locator("article").first.bounding_box()
            assert title["x"] + title["width"] < content["x"], (width, title, content)
            assert content["x"] + content["width"] <= sheet["x"] + sheet["width"]

    # The notes on fatigue give the losses of the demo route with other settings.
    page.get_by_role("button", name="Use the Companion demo route").click()
    expect(page.locator("#name")).to_have_text("MSR 2027")
    for row, percent in zip(page.locator("#example tbody tr").all(), ("1", "2"), strict=True):
        for noted, speed_offset in zip(cells(row)[1:], ("-8", "0"), strict=True):
            change("fatigue", percent)
            change("offset", speed_offset)
            lost = seconds(losses()["Fatigue"])
            assert abs(lost - seconds(noted + ":00")) <= 30, (percent, speed_offset, lost)

    # All analysis views use the same plan. An entered average redistributes time.
    def view(name):
        page.get_by_role("button", name=name, exact=True).click()
        expect(page.locator("#analysis")).to_be_visible()
        page.set_viewport_size({"width": 768, "height": 800})
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), name
        page.set_viewport_size({"width": 1280, "height": 800})

    analysis = page.locator("#analysis")
    view("Profile")
    expect(analysis.locator(".plot")).to_have_count(6)
    analysis.get_by_role("slider").press("End")
    expect(analysis.locator(".inspector h3")).to_have_text("Stretch 3061 of 3061")
    analysis.get_by_label("Group by").select_option("quarter")
    analysis.get_by_role("button", name="Quarter 1").click()
    expect(analysis.locator(".inspector h3")).to_have_text("Stretch 1 of 3061")
    assert analysis.locator(".selection").first.get_attribute("d")
    with page.expect_download() as downloaded:
        page.locator("#export").click()
    exported = downloaded.value.path().read_text().splitlines()
    assert len(exported) == 3062 and "cumulative_s" in exported[0]
    view("Comparison")
    change("speed", "25")
    change("fatigue", "0")
    analysis.get_by_role("button", name="Keep as A").click()
    change("fatigue", "2")
    # 306.14 km at 25 km/h plus one hour in Röbel.
    assert cells(analysis.locator("table").last.locator("tr").last)[2:5] == [
        "13:14:44", "13:14:44", "0:00:00"
    ]
    assert "−" in cells(analysis.locator("tr", has_text="Röbel"))[4]
    calculate.click()
    view("Sensitivity")
    grid = analysis.locator("table").nth(1)
    expect(grid.locator("tbody tr")).to_have_count(9)
    # Zero fatigue costs no time for any offset.
    assert cells(grid.locator("tbody tr").first)[1:] == ["0:00:00"] * 9
    analysis.get_by_label("Cell value").select_option("duration")
    expect(grid.locator("tbody tr").first).not_to_contain_text("0:00:00")
    view("Physics")
    analysis.get_by_label("Descent · km/h").fill("45")
    analysis.get_by_label("Descent · km/h").press("Tab")
    slider = analysis.get_by_role("slider")
    slider.fill("120")
    expect(analysis.locator(".facts")).to_contain_text("45.00 km/h")
    slider.press("ArrowLeft")
    expect(analysis.locator(".facts")).to_contain_text("31.50 km/h")
    view("Constraints")
    analysis.get_by_label("Solve for").select_option("stop")
    analysis.get_by_label("Break at").select_option(index=3)
    analysis.get_by_role("button", name="Solve", exact=True).click()
    expect(analysis.get_by_role("status").first).to_contain_text("min")
    # Both recordings follow the same straight kilometre with a ten-second stop.
    points = "".join(
        f'<trkpt lat="0" lon="{lon}"><ele>0</ele><time>2026-01-01T10:{t}Z</time></trkpt>'
        for lon, t in [(0, "00:00"), (0.0045, "00:50"), (0.0045, "01:00"), (0.009, "01:50")]
    )
    track = f'<gpx><trk><trkseg>{points}</trkseg></trk></gpx>'.encode()
    file.set_input_files({"name":"flat.gpx","mimeType":"application/gpx+xml","buffer":track})
    expect(page.locator("#name")).not_to_have_text("MSR 2027")
    change("mass", "90")
    change("power", "150")
    change("bike", "road")
    change("speed", "36")
    view("Validation")
    recording = analysis.locator("input[type=file]")
    recording.set_input_files({"name":"ride.gpx","mimeType":"application/gpx+xml","buffer":track})
    expect(analysis.locator(".facts")).to_contain_text("Recorded moving0:01:40")
    expect(analysis.locator(".facts")).to_contain_text("Stopped estimate0:00:10")
    fit = base64.b64decode(
        "DiDEUk4AAAAuRklUuLNAAAAUAAT9BIYABIUBBIUHAoQAAMqaOwAAAAAAAAAAfQAAMsqaOwAAAAC30QAA"
        "fQAAPMqaOwAAAAC30QAAfQAAbsqaOwAAAABuowEAfQB6TA=="
    )
    recording.set_input_files({"name":"ride.fit","mimeType":"application/octet-stream","buffer":fit})
    expect(analysis.locator(".plot")).to_have_count(3)
    expect(analysis.locator(".plot").last).to_contain_text("125.00")
    recording.set_input_files({"name":"empty.fit","mimeType":"application/octet-stream","buffer":b"bad"})
    expect(analysis.locator(".plot")).to_have_count(0)
    expect(analysis.locator("p[role=status]")).to_contain_text("No matching movement")

    view("Profile")
    view("Validation")
    expect(analysis.locator(".plot")).to_have_count(0)

    # At a constant 20 km/h, 10 km take half an hour.
    file.set_input_files(fixtures / "tracks/no-elevation.gpx")
    # The estimate needs elevations, so the average is the only setting that helps here.
    expect(page.locator("#settings [data-setting]:visible")).to_have_count(1)
    expect(average).to_have_text("Not set")
    expect(result).to_be_hidden()
    change("speed", "20")
    expect(result).to_be_visible()
    assert abs(seconds(cells(rows.last)[6]) - 1800) <= 5
    expect(page.locator("#lost")).to_be_hidden()
    change("speed", "200", None)
    expect(page.locator("#speed")).to_have_attribute("aria-invalid", "true")
    expect(result).to_be_hidden()
    page.locator("#speed").press("Enter")
    expect(average).to_have_text("20 km/h")
    expect(result).to_be_visible()

    file.set_input_files(fixtures / "broken/not-xml.gpx")
    expect(message).not_to_be_empty()
    expect(page.locator("#opened")).to_be_hidden()

    file.set_input_files(fixtures / "waypoints/cutoffs-and-stops.gpx")
    expect(message).to_be_empty()
    page.add_script_tag(path=Path(__file__).resolve().parents[1] / "node_modules/axe-core/axe.min.js")
    page.locator("#value-power").click()
    violations = page.evaluate("""async () => (await axe.run(document, {
        runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']
    })).violations.map(v => [v.id, v.nodes.map(n => n.target.join(' '))])""")
    assert not violations, violations
    assert page.evaluate("localStorage.length + sessionStorage.length") == 0
    assert not errors, errors
    assert not external, external
    browser.close()
