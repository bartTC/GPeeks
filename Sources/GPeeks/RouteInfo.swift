import CryptoKit
import Foundation

/// What GPeeks works out for the open route, as a JSON file next to the GPX file: the time
/// estimate, night and day, the stages, the climbs, the surface and the suggested places of
/// supply. Written for an assistant with the skill in Contrib/Skills, which reads the GPX file
/// for what the athlete set and this file for what follows from it. GPeeks only writes it.
/// Documentation/file-format.md has every key.
enum RouteInfo {
    /// The setting: keep the file next to the GPX file.
    static let writeKey = "routeInfoFile"
    static var write: Bool { UserDefaults.standard.bool(forKey: writeKey) }

    /// route.gpx has route.gpeeks.json.
    static func url(for gpx: URL) -> URL {
        gpx.deletingLastPathComponent().appendingPathComponent(
            gpx.deletingPathExtension().lastPathComponent + ".gpeeks.json")
    }

    /// The SHA-256 of the GPX file as it is on disk, in hex: the file's numbers belong to that file.
    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func quoted(_ text: String) -> String {
        let data = try? JSONSerialization.data(
            withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }

    /// One object of the file on one line, its keys in the order they are added. What is nil is left out.
    struct Line {
        private(set) var pairs: [String] = []
        private let dates: ISO8601DateFormatter

        init(_ zone: TimeZone) {
            dates = ISO8601DateFormatter()
            dates.formatOptions = [.withInternetDateTime]
            dates.timeZone = zone
        }

        private mutating func put(_ key: String, _ value: String) { pairs.append(RouteInfo.quoted(key) + ": " + value) }
        mutating func text(_ key: String, _ value: String?) { if let value { put(key, RouteInfo.quoted(value)) } }
        mutating func flag(_ key: String, _ value: Bool?) { if let value { put(key, value ? "true" : "false") } }
        mutating func int(_ key: String, _ value: Int?) { if let value { put(key, String(value)) } }
        /// Rounded to whole units.
        mutating func whole(_ key: String, _ value: Double?) {
            if let value, value.isFinite { put(key, String(Int(value.rounded()))) }
        }
        mutating func number(_ key: String, _ value: Double?, digits: Int) {
            if let value, value.isFinite { put(key, String(format: "%.\(digits)f", value)) }
        }
        mutating func km(_ key: String, _ metres: Double?) { number(key, metres.map { $0 / 1000 }, digits: 2) }
        mutating func date(_ key: String, _ value: Date?) {
            if let value { put(key, RouteInfo.quoted(dates.string(from: value))) }
        }
        mutating func raw(_ key: String, _ json: String) { put(key, json) }

        var json: String { "{" + pairs.joined(separator: ", ") + "}" }
    }

    /// A list of objects, one on each line.
    static func list(_ lines: [Line]) -> String {
        lines.isEmpty ? "[]" : "[\n" + lines.map(\.json).joined(separator: ",\n") + "\n]"
    }

    /// The name a surface has in the file.
    static func name(_ surface: SurfaceKind) -> String {
        switch surface {
        case .asphalt: return "asphalt"
        case .cobbles: return "cobbles"
        case .compacted: return "compacted"
        case .gravel: return "gravel"
        case .natural: return "dirt"
        case .unknown: return "unknown"
        }
    }

    /// For an assistant, where the surface is not known: why, and what the user can do about it.
    static let surfaceHint =
        "The surface is not known: the OpenStreetMap data of this region is not on this Mac. "
        + "The estimate takes asphalt everywhere. To have it, choose Surface among the colours "
        + "in GPeeks' toolbar and agree to download the map data."

    static func name(_ state: CutoffState) -> String {
        switch state {
        case .ok: return "ok"
        case .tight: return "tight"
        case .late: return "late"
        }
    }
}

extension ViewerModel {
    /// The settings the estimate ran on, with the names of <gpeeks:settings>: those of the file,
    /// or where it has none those GPeeks took for it, checked as the estimate checks them.
    private func used(_ settings: FileSettings) -> FileSettings {
        var used = settings
        if used.sport.onFoot { used.foot = used.foot.checked(for: used.sport) } else { used.ride = used.ride.checked }
        return used
    }

    /// The settings the estimate ran on, as one object with the names of <gpeeks:settings>.
    var infoSettings: RouteInfo.Line { infoSettings(of: fileSettings) }

    /// The same for other settings: those an assistant tries (MCPTools).
    func infoSettings(of tried: FileSettings) -> RouteInfo.Line {
        var settings = RouteInfo.Line(timeZone)
        for (key, value) in used(tried).attributes(in: timeZone) {
            if key != "start", value == "true" || value == "false" || Double(value) != nil {
                settings.raw(key, value)
            } else {
                settings.text(key, value)
            }
        }
        return settings
    }

    /// The whole route in numbers: its length and heights, and where there is an estimate the
    /// moving time, breaks, planned stops, the finish and what its cut-off leaves.
    func infoTotals(of track: GPXTrack) -> RouteInfo.Line {
        infoTotals(of: track, times: times, cutoff: finishCutoff)
    }

    /// The same for other times and another cut-off of the finish: those of settings an assistant tries.
    func infoTotals(of track: GPXTrack, times: RouteTimes?, cutoff: Date?) -> RouteInfo.Line {
        let total = track.totalDistance
        var totals = RouteInfo.Line(timeZone)
        totals.km("km", total)
        totals.whole("ascent_m", track.ascent)
        totals.whole("descent_m", track.descent)
        totals.whole("min_ele_m", track.minElevation)
        totals.whole("max_ele_m", track.maxElevation)
        if let times {
            let moving = times.estimate.movingTime
            totals.whole("moving_s", moving)
            totals.whole("breaks_s", times.estimate.elapsedTime(at: total) - moving)
            totals.whole("stops_s", times.stopTime(before: total))
            totals.whole("elapsed_s", times.elapsed(at: total))
            totals.date("finish", times.clockTime(at: total))
            totals.date("cutoff", cutoff)
            if let reserve = times.reserve(before: cutoff, at: total) {
                totals.whole("reserve_s", reserve.seconds)
                totals.text("reserve", RouteInfo.name(reserve.state))
            }
            if times.start != nil { totals.whole("night_moving_s", times.nightMovingTime(in: track.fullRange)) }
        }
        return totals
    }

    /// Height and moving time since the start at every step along a part of the track, and at
    /// its end: what the moving time is made of, so that the times can be worked out anew for
    /// other stops and breaks.
    func infoProfile(of track: GPXTrack, in range: ClosedRange<Double>, step: Double) -> [RouteInfo.Line] {
        guard track.totalDistance > 0 else { return [] }
        var marks = Array(stride(from: range.lowerBound, through: range.upperBound, by: step))
        if let last = marks.last, range.upperBound - last >= 1 { marks.append(range.upperBound) }
        return marks.map { distance in
            var row = RouteInfo.Line(timeZone)
            row.km("km", distance)
            row.whole("ele_m", track.points[track.pointIndex(at: distance)].elevation)
            row.whole("moving_s", estimate?.movingTime(at: distance))
            return row
        }
    }

    /// A waypoint with where it is and when the athlete is there. `id` is what an assistant
    /// names it by (MCPTools); the file has none.
    func infoWaypoint(_ waypoint: Waypoint, id: String? = nil) -> RouteInfo.Line {
        infoWaypoint(waypoint, id: id, times: times)
    }

    /// The same for other times: those of settings an assistant tries.
    func infoWaypoint(_ waypoint: Waypoint, id: String?, times: RouteTimes?) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.text("id", id)
        row.text("name", waypoint.name)
        row.text("kind", waypoint.kind.rawValue)
        row.number("lat", waypoint.coordinate.latitude, digits: 6)
        row.number("lon", waypoint.coordinate.longitude, digits: 6)
        if let distance = waypoint.distance {
            row.km("km", distance)
        } else {
            row.flag("off_track", true)
        }
        if waypoint.hidden { row.flag("hidden", true) }
        row.flag("ends_stage", waypoint.endsStage && !waypoint.hidden && waypoint.distance != nil)
        if let distance = waypoint.distance {
            row.whole("elapsed_s", times?.elapsed(at: distance))
            let arrival = times?.clockTime(at: distance)
            row.date("arrival", arrival)
            if let stop = waypoint.stop, stop > 0 {
                row.whole("stop_s", stop)
                row.date("departure", arrival?.addingTimeInterval(stop))
            }
        }
        row.date("cutoff", waypoint.cutoff)
        if let reserve = times?.reserve(before: waypoint.cutoff, at: waypoint.distance) {
            row.whole("reserve_s", reserve.seconds)
            row.text("reserve", RouteInfo.name(reserve.state))
        }
        return row
    }

    /// The table of stages, a row for each.
    func infoStages(of track: GPXTrack) -> [RouteInfo.Line] {
        stages.map { stage in
            var row = RouteInfo.Line(timeZone)
            row.text("end", stage.waypoint?.name ?? "finish")
            row.km("from_km", stage.range.lowerBound)
            row.km("to_km", stage.range.upperBound)
            let stats = track.stats(in: stage.range)
            row.whole("ascent_m", stats.ascent)
            row.whole("descent_m", stats.descent)
            row.whole("moving_s", estimate?.movingTime(in: stage.range))
            if startDate != nil { row.whole("night_moving_s", nightMovingTime(in: stage.range)) }
            row.whole("elapsed_s", elapsed(at: stage.range.upperBound))
            row.date("arrival", clockTime(at: stage.range.upperBound))
            return row
        }
    }

    /// A climb or a descent, with when the athlete is at its foot and at its top.
    func infoClimb(_ climb: Climb) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.int("number", climb.id)
        row.km("from_km", climb.startDistance)
        row.km("to_km", climb.endDistance)
        row.whole("gain_m", climb.gain)
        row.number("grade", climb.averageGrade, digits: 1)
        row.number("max_grade", climb.maxGrade, digits: 1)
        row.int("category", climb.category)
        row.int("same_as", climb.sameAs)
        row.whole("moving_s", estimate?.movingTime(in: climb.range))
        row.date("at_start", clockTime(at: climb.startDistance))
        row.date("at_end", clockTime(at: climb.endDistance))
        return row
    }

    /// A part of the track covered at dusk, dawn or night.
    func infoDark(_ span: DarkSpan) -> RouteInfo.Line { infoDark(span, times: times) }

    func infoDark(_ span: DarkSpan, times: RouteTimes?) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.text("kind", span.isNight ? "night" : "twilight")
        row.km("from_km", span.range.lowerBound)
        row.km("to_km", span.range.upperBound)
        row.date("at_start", times?.clockTime(at: span.range.lowerBound))
        row.date("at_end", times?.clockTime(at: span.range.upperBound))
        return row
    }

    /// A sunset or sunrise on the way.
    func infoSun(_ event: SunEvent) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.text("event", event.rising ? "sunrise" : "sunset")
        row.km("km", event.distance)
        row.date("time", event.time)
        return row
    }

    /// A part of the track with one surface.
    func infoSurface(_ span: SurfaceSpan) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.text("kind", RouteInfo.name(span.kind))
        row.km("from_km", span.range.lowerBound)
        row.km("to_km", span.range.upperBound)
        return row
    }

    /// A place of supply beside the track.
    func infoSupply(_ place: SupplyPlace) -> RouteInfo.Line {
        var row = RouteInfo.Line(timeZone)
        row.km("km", place.distance)
        row.whole("offset_m", place.offset)
        row.text("kind", place.kind.rawValue)
        row.text("name", place.name.isEmpty ? nil : place.name)
        row.number("lat", place.latitude, digits: 6)
        row.number("lon", place.longitude, digits: 6)
        row.int("rank", place.rank)
        row.text("hours", place.hours)
        row.date("arrival", place.arrival)
        row.flag("open", place.open)
        row.text("osm", place.id < 0 ? "way/\(-place.id)" : "node/\(place.id)")
        return row
    }

    /// The file's text for the route as the window has it now; sha256 is that of the GPX file
    /// on disk. Nil without a track. Units are metric whatever the app shows: km, metres, seconds.
    func routeInfo(track name: String, sha256: String) -> Data? {
        guard let track else { return nil }
        var text = "{\n\"track\": " + RouteInfo.quoted(name)
        text += ",\n\"sha256\": " + RouteInfo.quoted(sha256)
        text += ",\n\"time_zone\": " + RouteInfo.quoted(timeZone.identifier)
        text += ",\n\"settings\": " + infoSettings.json
        text += ",\n\"surface_known\": " + (surfaceSpans.isEmpty ? "false" : "true")
        if surfaceSpans.isEmpty {
            // For an assistant: what the user can do about it, should the surface matter.
            text += ",\n\"surface_hint\": " + RouteInfo.quoted(RouteInfo.surfaceHint)
        }
        text += ",\n\"totals\": " + infoTotals(of: track).json
        // Every kilometre, and the finish.
        text += ",\n\"profile\": " + RouteInfo.list(infoProfile(of: track, in: track.fullRange, step: 1000))
        text += ",\n\"waypoints\": " + RouteInfo.list(waypoints.map { infoWaypoint($0) })
        text += ",\n\"stages\": " + RouteInfo.list(infoStages(of: track))
        text += ",\n\"climbs\": " + RouteInfo.list(climbs.map(infoClimb))
        text += ",\n\"descents\": " + RouteInfo.list(descents.map(infoClimb))
        text += ",\n\"dark\": " + RouteInfo.list(darkSpans.map(infoDark))
        text += ",\n\"sun\": " + RouteInfo.list(sunEvents.map(infoSun))
        text += ",\n\"surface\": " + RouteInfo.list(surfaceSpans.map(infoSurface))
        if SupplySettings.shown, supplyLoaded {
            let chosen = SupplySettings.kinds
            let kinds = SupplyLoader.kinds.filter(chosen.contains).map { RouteInfo.quoted($0.rawValue) }
            text += ",\n\"supply\": {\"kinds\": [" + kinds.joined(separator: ", ") + "]"
            text += String(format: ", \"reach_m\": %.0f", SupplySettings.reach)
            text += ", \"places\": " + RouteInfo.list(shownSupply.map(infoSupply)) + "}"
        }
        return Data((text + "\n}\n").utf8)
    }
}
