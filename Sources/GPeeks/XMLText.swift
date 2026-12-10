import Foundation

/// Locates elements in the original XML text without serialising unknown content.
/// Comments, CDATA, processing instructions and quoted attributes are skipped as units.
/// XMLParser remains responsible for validating a GPX file on opening.
enum XMLText {
    struct Element {
        let path: [String]
        let opening: Range<String.Index>
        let closing: Range<String.Index>?
        let range: Range<String.Index>
    }

    private struct Open {
        let name: String
        let start: Int
        let end: Int
    }

    static func elements(in text: String, paths: Set<[String]>) -> [Element] {
        let bytes = Array(text.utf8)
        var stack: [Open] = []
        var found: [Element] = []
        var position = 0
        let depths = Set(paths.map(\.count))
        func index(_ offset: Int) -> String.Index { text.utf8.index(text.utf8.startIndex, offsetBy: offset) }
        func after(_ marker: [UInt8], from start: Int) -> Int {
            var at = start
            while at + marker.count <= bytes.count {
                if bytes[at..<(at + marker.count)].elementsEqual(marker) { return at + marker.count }
                at += 1
            }
            return bytes.count
        }
        while position < bytes.count {
            guard bytes[position] == 60 else {
                position += 1
                continue
            }
            let start = position
            guard position + 1 < bytes.count else { break }
            if bytes[position + 1] == 33 {
                if bytes[position...].starts(with: [60, 33, 45, 45]) {
                    position = after([45, 45, 62], from: position + 4)
                } else if bytes[position...].starts(with: Array("<![CDATA[".utf8)) {
                    position = after([93, 93, 62], from: position + 9)
                } else {
                    // A DOCTYPE can contain a quoted '>' or an internal declaration subset.
                    position += 2
                    var quote: UInt8?
                    var brackets = 0
                    while position < bytes.count {
                        let byte = bytes[position]
                        position += 1
                        if let current = quote {
                            if byte == current { quote = nil }
                        } else if byte == 34 || byte == 39 {
                            quote = byte
                        } else if byte == 91 {
                            brackets += 1
                        } else if byte == 93 {
                            brackets = max(0, brackets - 1)
                        } else if byte == 62, brackets == 0 {
                            break
                        }
                    }
                }
                continue
            }
            if bytes[position + 1] == 63 {
                position = after([63, 62], from: position + 2)
                continue
            }
            let closes = bytes[position + 1] == 47
            let nameStart = position + (closes ? 2 : 1)
            var nameEnd = nameStart
            while nameEnd < bytes.count, ![9, 10, 13, 32, 47, 62].contains(bytes[nameEnd]) { nameEnd += 1 }
            let name = String(decoding: bytes[nameStart..<nameEnd], as: UTF8.self)
            position = nameEnd
            var quote: UInt8?
            while position < bytes.count {
                let byte = bytes[position]
                position += 1
                if let current = quote {
                    if byte == current { quote = nil }
                } else if byte == 34 || byte == 39 {
                    quote = byte
                } else if byte == 62 {
                    break
                }
            }
            guard position > start, bytes[position - 1] == 62 else { return [] }
            let empty = position >= 2 && bytes[position - 2] == 47
            if closes {
                guard let open = stack.popLast(), open.name == name else { return [] }
                guard depths.contains(stack.count + 1) else { continue }
                let path = stack.map(\.name) + [name]
                if paths.contains(path) || paths.contains(Array(path.dropLast()) + ["*"]) {
                    found.append(
                        Element(
                            path: path, opening: index(open.start)..<index(open.end),
                            closing: index(start)..<index(position), range: index(open.start)..<index(position)))
                }
            } else if empty {
                guard depths.contains(stack.count + 1) else { continue }
                let path = stack.map(\.name) + [name]
                if paths.contains(path) || paths.contains(Array(path.dropLast()) + ["*"]) {
                    found.append(
                        Element(
                            path: path, opening: index(start)..<index(position), closing: nil,
                            range: index(start)..<index(position)))
                }
            } else {
                stack.append(Open(name: name, start: start, end: position))
            }
        }
        return found
    }

    static func elements(in text: String, path: [String]) -> [Element] {
        elements(in: text, paths: [path])
    }
    struct Attribute {
        let name: String
        let range: Range<String.Index>
        let value: Range<String.Index>
    }

    /// Attribute boundaries in an already located opening tag. Values are skipped as quoted
    /// units, so a word such as lat= inside another attribute's value is never an attribute.
    static func attributes(in tag: String) -> [Attribute] {
        let bytes = Array(tag.utf8)
        var at = 1
        var found: [Attribute] = []
        func space(_ byte: UInt8) -> Bool { [9, 10, 13, 32].contains(byte) }
        func index(_ offset: Int) -> String.Index { tag.utf8.index(tag.utf8.startIndex, offsetBy: offset) }
        while at < bytes.count, !space(bytes[at]), bytes[at] != 62, bytes[at] != 47 { at += 1 }
        while at < bytes.count {
            while at < bytes.count, space(bytes[at]) { at += 1 }
            guard at < bytes.count, bytes[at] != 47, bytes[at] != 62 else { break }
            let start = at
            while at < bytes.count, !space(bytes[at]), bytes[at] != 61 { at += 1 }
            let name = String(decoding: bytes[start..<at], as: UTF8.self)
            while at < bytes.count, space(bytes[at]) { at += 1 }
            guard at < bytes.count, bytes[at] == 61 else { break }
            at += 1
            while at < bytes.count, space(bytes[at]) { at += 1 }
            guard at < bytes.count, bytes[at] == 34 || bytes[at] == 39 else { break }
            let quote = bytes[at]
            at += 1
            let value = at
            while at < bytes.count, bytes[at] != quote { at += 1 }
            guard at < bytes.count else { break }
            at += 1
            found.append(Attribute(name: name, range: index(start)..<index(at), value: index(value)..<index(at - 1)))
        }
        return found
    }

    private final class Text: NSObject, XMLParserDelegate {
        var value = ""
        func parser(_ parser: XMLParser, foundCharacters string: String) { value += string }
        func parser(_ parser: XMLParser, foundCDATA data: Data) { value += String(decoding: data, as: UTF8.self) }
    }

    /// Decode character data without mistaking CDATA or XML entities for literal text.
    static func decoded(_ fragment: String) -> String? {
        let parser = XMLParser(data: Data(("<value>" + fragment + "</value>").utf8))
        let text = Text()
        parser.delegate = text
        guard parser.parse() else { return nil }
        return text.value
    }

    static func content(of element: Element, in text: String) -> String? {
        guard let closing = element.closing else { return "" }
        return decoded(String(text[element.opening.upperBound..<closing.lowerBound]))
    }

    static func lineStart(before index: String.Index, in text: String) -> String.Index {
        var start = index
        while start > text.startIndex, case let previous = text.index(before: start),
            text[previous] == " " || text[previous] == "\t"
        { start = previous }
        return start
    }

    static func withWhitespace(_ range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var end = range.upperBound
        while end < text.endIndex, text[end] == " " || text[end] == "\t" { end = text.index(after: end) }
        if end < text.endIndex, text[end] == "\r" { end = text.index(after: end) }
        if end < text.endIndex, text[end] == "\n" { end = text.index(after: end) }
        return lineStart(before: range.lowerBound, in: text)..<end
    }

    static func afterOpeningLine(_ end: String.Index, in text: String) -> String.Index {
        var at = end
        while at < text.endIndex, text[at] == " " || text[at] == "\t" { at = text.index(after: at) }
        if at < text.endIndex, text[at] == "\r" { at = text.index(after: at) }
        if at < text.endIndex, text[at] == "\n" { at = text.index(after: at) }
        return at
    }

}
