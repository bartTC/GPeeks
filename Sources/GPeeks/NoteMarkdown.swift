import Foundation
import SwiftUI

/// Keep the GPX text untouched. SwiftUI's Text understands inline formatting but
/// needs explicit line breaks between the blocks from Foundation's Markdown parser.
enum NoteMarkdown {
    /// Both apps format notes on the UI thread. Bound the work on pasted text
    /// in UTF-16 units to match JavaScript's String.length in Companion.
    private static func parse(_ source: String) -> AttributedString? {
        guard source.utf16.count <= 32_768,
            let parsed = try? AttributedString(markdown: source),
            !parsed.characters.isEmpty
        else { return nil }
        return parsed
    }

    /// Foundation omits the separators between blocks. A space keeps adjacent
    /// list items and table cells from running together in a short callout.
    static func plain(_ source: String) -> String {
        guard let parsed = parse(source) else { return source }
        return parsed.runs[\.presentationIntent].map { _, range in
            String(parsed[range].characters).replacingOccurrences(of: "\u{fffc}", with: L("Image"))
        }.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func preview(_ source: String) -> AttributedString {
        guard let parsed = parse(source) else { return AttributedString(source) }
        var result = AttributedString()
        var numberedItems = Set<Int>()
        for (intent, range) in parsed.runs[\.presentationIntent] {
            var separator = "\n"
            var prefix = ""
            var style: InlinePresentationIntent = []
            // Foundation includes the enclosing list item on every nested block.
            // Walk from outside in and print each item's marker only once.
            var ordered = false
            for component in (intent?.components ?? []).reversed() {
                switch component.kind {
                case .header, .tableHeaderRow: style.insert(.stronglyEmphasized)
                case .codeBlock: style.insert(.code)
                case .blockQuote: prefix += "▏"
                case .orderedList: ordered = true
                case .unorderedList: ordered = false
                case .listItem(let ordinal):
                    if numberedItems.insert(component.identity).inserted {
                        prefix += ordered ? "\(ordinal). " : "• "
                    } else {
                        prefix += "    "
                    }
                case .tableCell(let column) where column > 0: separator = "    ·    "
                default: break
                }
            }
            if !result.characters.isEmpty { result += AttributedString(separator) }
            result += AttributedString(prefix)
            for run in parsed[range].runs {
                var text = String(parsed[run.range].characters)
                var inline = run.inlinePresentationIntent ?? []
                if inline.contains(.softBreak) { text = "\n" }
                if let image = run.imageURL {
                    if text == "\u{fffc}" { text = L("Image") }
                    text = "▧ " + text
                    if let host = image.host { text += " (\(host))" }
                }
                // GPX files can come from anyone. Carry only text styles and supported
                // links into the view, never image attachments or custom URL schemes.
                var part = AttributedString(text)
                inline.formUnion(style)
                part.inlinePresentationIntent = inline
                if let url = run.link, let scheme = url.scheme?.lowercased(),
                    ["https", "http", "mailto", "tel"].contains(scheme)
                {
                    part.link = url
                    part.swiftUI.underlineStyle = .single
                }
                result += part
            }
        }
        return result
    }
}
