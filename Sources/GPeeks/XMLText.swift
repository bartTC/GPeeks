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
                if paths.contains(path) {
                    found.append(
                        Element(
                            path: path, opening: index(open.start)..<index(open.end),
                            closing: index(start)..<index(position), range: index(open.start)..<index(position)))
                }
            } else if empty {
                guard depths.contains(stack.count + 1) else { continue }
                let path = stack.map(\.name) + [name]
                if paths.contains(path) {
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
}
