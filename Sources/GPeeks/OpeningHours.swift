import Foundation

/// OpenStreetMap's opening_hours, as far as GPeeks reads it: days of the week with times,
/// "off", and 24/7. Whatever else is in it (months, public holidays alone, sunrise, weeks)
/// makes the whole text unreadable, so that nothing is claimed that may be wrong.
struct OpeningHours {
    private struct Rule {
        /// Monday is 0; nil for every day.
        var days: Set<Int>?
        /// Minutes of the day; an end past 1440 runs into the next day.
        var spans: [(from: Int, to: Int)]
        /// Adds to the rules before it instead of replacing them for its days.
        var additional: Bool
    }

    private var rules: [Rule] = []

    private static let dayNames = ["mo", "tu", "we", "th", "fr", "sa", "su"]

    init?(_ text: String) {
        var text = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !text.contains("\""), !text.contains("||") else { return nil }
        // A comma after a time and before a day starts a rule that adds to the others.
        text = text.replacingOccurrences(
            of: #"(?<=\d|off|closed)\s*,\s*(?=(mo|tu|we|th|fr|sa|su|ph)\b)"#, with: ";+", options: .regularExpression)
        for var part in text.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) where !part.isEmpty
        {
            let additional = part.hasPrefix("+")
            if additional { part = String(part.dropFirst()).trimmingCharacters(in: .whitespaces) }
            var days: Set<Int>?
            var holidaysOnly = false
            if let match = part.range(
                of: #"^(mo|tu|we|th|fr|sa|su|ph)(\s*[-,]\s*(mo|tu|we|th|fr|sa|su|ph))*(?![a-z])"#,
                options: .regularExpression)
            {
                var found = Set<Int>()
                for piece in part[match].split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                    let ends = piece.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
                    if ends.count == 1 {
                        if let day = Self.dayNames.firstIndex(of: ends[0]) { found.insert(day) }
                    } else if ends.count == 2, let from = Self.dayNames.firstIndex(of: ends[0]),
                        let to = Self.dayNames.firstIndex(of: ends[1])
                    {
                        var day = from
                        while true {
                            found.insert(day)
                            if day == to { break }
                            day = (day + 1) % 7
                        }
                    } else {
                        return nil
                    }
                }
                // Which days are public holidays is not known here: such a rule is left out.
                holidaysOnly = found.isEmpty
                days = found
                part = String(part[match.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            }
            var spans: [(from: Int, to: Int)] = []
            switch part {
            case "off", "closed": break
            case "", "open", "24/7", "00:00-24:00": spans = [(0, 1440)]
            default:
                for piece in part.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                    guard piece.range(of: #"^\d{1,2}:\d{2}\s*-\s*\d{1,2}:\d{2}$"#, options: .regularExpression) != nil
                    else { return nil }
                    let numbers = piece.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                    guard numbers.count == 4, numbers[0] <= 24, numbers[2] <= 24, numbers[1] < 60, numbers[3] < 60
                    else { return nil }
                    let from = numbers[0] * 60 + numbers[1]
                    var to = numbers[2] * 60 + numbers[3]
                    if to <= from { to += 1440 }
                    spans.append((from, to))
                }
            }
            if !holidaysOnly { rules.append(Rule(days: days, spans: spans, additional: additional)) }
        }
        if rules.isEmpty { return nil }
    }

    /// The times a place is open on a day of the week, Monday being 0.
    private func spans(on day: Int) -> [(from: Int, to: Int)] {
        var spans: [(from: Int, to: Int)] = []
        for rule in rules where rule.days?.contains(day) ?? true {
            spans = rule.additional ? spans + rule.spans : rule.spans
        }
        return spans
    }

    func isOpen(at date: Date, in zone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let day = ((parts.weekday ?? 2) + 5) % 7
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if spans(on: day).contains(where: { $0.from <= minute && minute < $0.to }) { return true }
        // Still open from the evening before.
        return spans(on: (day + 6) % 7).contains { $0.to > 1440 && minute < $0.to - 1440 }
    }
}
