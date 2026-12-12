import AppKit
import UniformTypeIdentifiers

/// The route as a text to take along on the phone, where a GPS device shows only a part of
/// what a waypoint says: first the notes on the route as a whole, then the way from start to
/// finish with the waypoints that are shown, then every waypoint of the file where some are
/// hidden or off the route. Made by
/// ViewerModel.routePlan; written as Markdown for a file and as formatted text for Notes.
struct RoutePlan {
    struct Entry {
        enum Kind { case start, waypoint, sun, finish }
        var kind: Kind
        /// Metres from the start of the track; nil for a waypoint off the route.
        var distance: Double?
        var title: String
        /// What stands after the title, each a short text: how far from the entry before, the
        /// kind, the arrival, the cut-off, the stop.
        var facts: [String] = []
        /// Where a stage ends: its length, ascent and moving time.
        var stage: String?
        var note: String?
        /// The place in Google Maps.
        var link: URL?

        /// "km 12.3", or nothing off the route.
        var position: String? { distance.map(Format.position) }
    }

    /// The name of the route.
    var title: String
    /// Of the whole route: length, ascent, start, time.
    var facts: [String]
    /// The athlete's notes on the route as a whole, below its figures; nil without any.
    var notes: String?
    /// Start, the shown waypoints in route order with sunsets and sunrises among them, finish.
    var timeline: [Entry]
    /// Every waypoint of the file; empty where the timeline has them all.
    var all: [Entry]

    private static let separator = " · "

    // MARK: Markdown

    /// A list for each part, an entry an item: what a phone shows well, which a table is not.
    var markdown: String {
        var text = "# " + Self.escaped(title) + "\n\n"
        if !facts.isEmpty { text += facts.joined(separator: Self.separator) + "\n\n" }
        if let notes { text += Self.markdown(notes: notes) + "\n\n" }
        text += timeline.map(Self.markdown).joined()
        if !all.isEmpty {
            text += "\n## " + L("All Waypoints") + "\n\n" + all.map(Self.markdown).joined()
        }
        return text
    }

    private static func markdown(_ entry: Entry) -> String {
        var name = escaped(entry.title)
        if let link = entry.link { name = "[" + name + "](" + link.absoluteString + ")" }
        let head = [entry.position, name].compactMap { $0 }.joined(separator: separator)
        // The sun is no place to stop at: it stands back behind the waypoints.
        var text = "- " + (entry.kind == .sun ? "*" + head + "*" : "**" + head + "**")
        if !entry.facts.isEmpty { text += separator + entry.facts.joined(separator: separator) }
        // Items of their own below the entry: a line break within an item is shown as an
        // empty line by some programs and as none by others.
        for line in [entry.stage, entry.note].compactMap({ $0 }) {
            text += "\n  - " + escaped(line.replacingOccurrences(of: "\n", with: " "))
        }
        return text + "\n"
    }

    /// The lines of a text of the user's, a line break of any kind between them.
    private static func lines(of text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    /// The notes as they were typed: every line a line again, which Markdown makes of two
    /// spaces at the end of the line before, and an empty line a new paragraph, which needs
    /// none. A line that begins as a list item is one in Markdown too, and reads the same; one
    /// that would be a heading, a quotation or a rule is made plain.
    private static func markdown(notes: String) -> String {
        let plain = lines(of: notes).map { line -> String in
            var text = escaped(line.trimmingCharacters(in: .whitespaces))
            let rule = !text.isEmpty && text.allSatisfy { "-=".contains($0) }
            if rule || text.hasPrefix("#") || text.hasPrefix(">") { text = "\\" + text }
            return text
        }
        return plain.indices.map { index in
            let last = index == plain.count - 1 || plain[index + 1].isEmpty
            return plain[index] + (plain[index].isEmpty || last ? "" : "  ")
        }.joined(separator: "\n")
    }

    /// A text of the user's with the signs that mean something to Markdown made plain.
    private static func escaped(_ text: String) -> String {
        var result = ""
        for character in text {
            // < as well: a name in angle brackets would be taken for HTML and not be shown.
            if "\\*_[]`<".contains(character) { result.append("\\") }
            result.append(character)
        }
        return result
    }

    // MARK: HTML

    /// For Notes, which keeps its notes as HTML and takes a heading, bold text and links from
    /// it. No lists as in the Markdown: Notes sets their items close together, and the phone
    /// is read at a glance from the bike. So an entry is a few short lines, the first in bold
    /// with where and what, and an empty line parts it from the next.
    var html: String {
        let gap = "<div><br></div>\n"
        var text = "<h1>" + Self.html(title) + "</h1>\n"
        if !facts.isEmpty { text += "<div>" + Self.html(facts.joined(separator: Self.separator)) + "</div>\n" }
        if let notes {
            // An empty line of the notes is an empty line here too.
            text += gap + Self.lines(of: notes).map { $0.isEmpty ? gap : "<div>" + Self.html($0) + "</div>\n" }.joined()
        }
        text += gap + timeline.map { Self.html($0) + gap }.joined()
        if !all.isEmpty {
            text += "<h2>" + Self.html(L("All Waypoints")) + "</h2>\n" + gap + all.map { Self.html($0) + gap }.joined()
        }
        return text
    }

    private static func html(_ entry: Entry) -> String {
        var name = html(entry.title)
        if let link = entry.link { name = "<a href=\"" + html(link.absoluteString) + "\">" + name + "</a>" }
        let head = [entry.position.map(html), name].compactMap { $0 }.joined(separator: separator)
        var lines = [entry.kind == .sun ? "<i>" + head + "</i>" : "<b>" + head + "</b>"]
        if !entry.facts.isEmpty { lines.append(html(entry.facts.joined(separator: separator))) }
        lines += [entry.stage, entry.note].compactMap { $0 }.map {
            html($0).replacingOccurrences(of: "\n", with: "<br>")
        }
        return lines.map { "<div>" + $0 + "</div>\n" }.joined()
    }

    /// A text with the signs that mean something to HTML made plain.
    private static func html(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// The AppleScript that has Notes make a note of the route plan and show it. Notes can be
    /// told in no other way to take a formatted text: what is shared with it arrives plain.
    var notesScript: String {
        let body = html.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return """
            tell application "Notes"
                set made to make new note with properties {body:"\(body)"}
                show made
                activate
            end tell
            """
    }

    // MARK: Formatted text

    /// For Notes and whatever else takes formatted text: a paragraph for each line, an empty one
    /// between the entries, the name of a waypoint as the link to its place.
    var attributed: NSAttributedString {
        let body = NSFont.systemFont(ofSize: 14)
        let bold = NSFont.boldSystemFont(ofSize: 14)
        let text = NSMutableAttributedString()
        func add(_ string: String, _ font: NSFont, link: URL? = nil) {
            var attributes: [NSAttributedString.Key: Any] = [.font: font]
            if let link { attributes[.link] = link }
            text.append(NSAttributedString(string: string, attributes: attributes))
        }
        func add(_ entry: Entry) {
            let head = entry.kind == .sun ? body : bold
            if let position = entry.position { add(position + Self.separator, head) }
            add(entry.title, head, link: entry.link)
            if !entry.facts.isEmpty { add(Self.separator + entry.facts.joined(separator: Self.separator), body) }
            for line in [entry.stage, entry.note].compactMap({ $0 }) { add("\n" + line, body) }
            add("\n\n", body)
        }
        add(title + "\n", NSFont.boldSystemFont(ofSize: 24))
        if !facts.isEmpty { add(facts.joined(separator: Self.separator) + "\n", body) }
        if let notes { add("\n" + Self.lines(of: notes).joined(separator: "\n") + "\n", body) }
        add("\n", body)
        timeline.forEach(add)
        if !all.isEmpty {
            add(L("All Waypoints") + "\n\n", NSFont.boldSystemFont(ofSize: 18))
            all.forEach(add)
        }
        return text
    }
}

extension RoutePlan {
    /// Puts the route plan on a clipboard in every form, so that what it is pasted into takes
    /// the one it can show: formatted text as HTML or RTF, an editor of plain text the Markdown.
    func write(to pasteboard: NSPasteboard) {
        let text = attributed
        pasteboard.clearContents()
        pasteboard.setString(html, forType: .html)
        if let rtf = text.rtf(from: NSRange(location: 0, length: text.length)) {
            pasteboard.setData(rtf, forType: .rtf)
        }
        pasteboard.setString(markdown, forType: .string)
    }
}

extension ViewerModel {
    /// The route plan of the open route as it is now; nil without a route.
    var routePlan: RoutePlan? {
        guard let track else { return nil }
        let total = track.totalDistance
        let stages = stages

        /// When the athlete is there: the time of day, or without a start time the time since the start.
        func arrival(at distance: Double) -> String? {
            if let time = clockTime(at: distance) { return L("Arrival") + " " + clock(time) }
            if distance > 0, let elapsed = elapsed(at: distance) {
                return String(format: L("after %@"), Format.duration(elapsed))
            }
            return nil
        }
        /// The figures of the stage that ends at a waypoint, or for nil at the finish.
        func stage(endingAt waypoint: Waypoint?) -> String? {
            guard let stage = stages.first(where: { $0.waypoint?.id == waypoint?.id }) else { return nil }
            var figures = [Format.km(stage.range.upperBound - stage.range.lowerBound)]
            if track.hasElevation { figures.append(Format.gain(track.stats(in: stage.range).ascent)) }
            if let estimate { figures.append(Format.duration(estimate.movingTime(in: stage.range))) }
            return L("Stage") + ": " + figures.joined(separator: " · ")
        }
        func facts(of waypoint: Waypoint, after previous: Double?) -> [String] {
            var facts: [String] = []
            if let distance = waypoint.distance, let previous { facts.append("+" + Format.km(distance - previous)) }
            facts.append(waypoint.kind.title)
            if let distance = waypoint.distance, let arrival = arrival(at: distance) { facts.append(arrival) }
            if let cutoff = waypoint.cutoff { facts.append(L("Cut-off") + " " + clock(cutoff)) }
            if let stop = waypoint.stop, stop > 0 {
                facts.append(String(format: L("Stop %@"), Format.stop(stop)))
                // When the athlete moves on, as the table of stages has it.
                if let distance = waypoint.distance, let time = clockTime(at: distance) {
                    facts.append(L("Departure") + " " + clock(time.addingTimeInterval(stop)))
                }
            }
            return facts
        }
        /// The name in one line: a line break in it would end the entry.
        func title(of waypoint: Waypoint) -> String {
            waypoint.name.components(separatedBy: .newlines).joined(separator: " ")
        }
        func note(of waypoint: Waypoint) -> String? {
            waypoint.note.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        }

        let finishCutoffFact = finishCutoff.map { L("Finish time") + " " + clock($0) }
        var timeline = [
            RoutePlan.Entry(kind: .start, distance: 0, title: L("Start"), facts: startDate.map { [clock($0)] } ?? [])
        ]
        // The sun goes down and comes up where the athlete is then; at a stop, after its waypoint.
        var sun = fileSettings.dayNight && startDate != nil ? sunEvents[...] : []
        func addSun(before distance: Double) {
            while let event = sun.first, event.distance < distance {
                timeline.append(
                    RoutePlan.Entry(
                        kind: .sun, distance: event.distance,
                        title: (event.rising ? L("Sunrise") : L("Sunset")) + " " + clock(event.time)))
                sun.removeFirst()
            }
        }
        var previous = 0.0
        for waypoint in shownWaypoints {
            guard let distance = waypoint.distance else { continue }
            addSun(before: distance)
            timeline.append(
                RoutePlan.Entry(
                    kind: .waypoint, distance: distance, title: title(of: waypoint),
                    facts: facts(of: waypoint, after: previous), stage: stage(endingAt: waypoint),
                    note: note(of: waypoint), link: waypoint.mapsURL))
            previous = distance
        }
        addSun(before: .infinity)
        timeline.append(
            RoutePlan.Entry(
                kind: .finish, distance: total, title: L("Finish"),
                facts: ["+" + Format.km(total - previous)] + [arrival(at: total), finishCutoffFact].compactMap { $0 },
                stage: stage(endingAt: nil)))

        var all: [RoutePlan.Entry] = []
        if waypoints.contains(where: { $0.hidden || $0.distance == nil }) {
            all = waypoints.map {
                RoutePlan.Entry(
                    kind: .waypoint, distance: $0.distance, title: title(of: $0), facts: facts(of: $0, after: nil),
                    note: note(of: $0), link: $0.mapsURL)
            }
        }

        var summary = [Format.km(total)]
        if track.hasElevation { summary.append(Format.gain(track.ascent)) }
        if let elapsed = elapsed(at: total) { summary.append(Format.duration(elapsed)) }
        let name = trackName.isEmpty ? fileURL?.deletingPathExtension().lastPathComponent ?? "" : trackName
        return RoutePlan(
            title: name, facts: summary,
            notes: hasNotes ? notes.trimmingCharacters(in: .whitespacesAndNewlines) : nil, timeline: timeline, all: all)
    }

    /// From the menu: the route plan on the clipboard, to paste where it is wanted.
    func copyRoutePlan() {
        routePlan?.write(to: .general)
    }

    /// From the menu: the system's menu of where to share to, with the route plan as formatted
    /// text, which Notes makes a note of.
    func shareRoutePlan() {
        guard let sheet = routePlan, let view = window?.contentView else { return }
        let picker = NSSharingServicePicker(items: [sheet.attributed])
        // Below the toolbar, at its share button's end of the window.
        let corner = NSRect(x: view.bounds.maxX - 90, y: view.isFlipped ? 0 : view.bounds.maxY - 1, width: 1, height: 1)
        picker.show(relativeTo: corner, of: view, preferredEdge: .minY)
    }

    /// From the menu: a new note in Notes with the route plan, formatted. The first time the
    /// system asks whether GPeeks may control Notes.
    func makeNoteOfRoutePlan() {
        guard let sheet = routePlan else { return }
        var problem: NSDictionary?
        NSAppleScript(source: sheet.notesScript)?.executeAndReturnError(&problem)
        if let problem {
            let text = problem[NSAppleScript.errorMessage] as? String ?? ""
            errorMessage = String(format: L("The note could not be made: %@"), text)
        }
    }

    /// From the menu: the route plan as a Markdown file, beside the GPX file unless the user
    /// chooses another place.
    func saveRoutePlan() {
        guard let sheet = routePlan, let source = fileURL else { return }
        let panel = NSSavePanel()
        panel.title = L("Save Route Plan")
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.directoryURL = source.deletingLastPathComponent()
        panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent + ".md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try sheet.markdown.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = String(format: L("Saving failed: %@"), error.localizedDescription)
        }
    }
}
