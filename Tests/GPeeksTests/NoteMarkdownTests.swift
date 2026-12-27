import Foundation
import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct NoteMarkdownTests {
        @Test func previewWhileTyping() {
            for sample in [
                "**Last *boat*** [Map](https://example.org/a_(b))",
                "![🚲 Ferry](https://example.org/boat.png)",
                "> 1. Pier\n>    - *Ticket*\n>    - Café & 水",
                "| Pier | Time |\n| --- | --- |\n| A | 17:45 |",
                "```text\n<gate> A & B\n```",
                "[Gate](https://[) ![Pier](%) [link][missing]",
                "e\u{301} · 👩🏽‍🚴 · مرحبا · 東京 · **\u{301}**",
            ] {
                for end in sample.indices {
                    let partial = "Start\n\n" + sample[...end]
                    #expect(NoteMarkdown.plain(partial).hasPrefix("Start"))
                    #expect(NoteMarkdown.preview(partial).characters.starts(with: "Start"))
                }
            }
        }

        @Test func notesWithoutVisibleMarkdownKeepTheirText() {
            for source in ["[Pier]: https://example.org/", "###"] {
                #expect(NoteMarkdown.plain(source) == source)
                #expect(String(NoteMarkdown.preview(source).characters) == source)
            }
        }

        @Test func nestedQuotesAndLongRunsOfDelimitersStayReadable() {
            for prefix in [
                String(repeating: "> ", count: 125), String(repeating: "[", count: 512),
                String(repeating: "*", count: 4096), "---\n\n",
            ] {
                let source = prefix + "Ferry"
                #expect(NoteMarkdown.plain(source).hasSuffix("Ferry"))
                #expect(String(NoteMarkdown.preview(source).characters).hasSuffix("Ferry"))
            }
        }

        @Test func longNotesFallBackToPlainTextWithoutTruncation() {
            let source = "**Gate**🚲" + String(repeating: "a", count: 32_758)
            #expect(NoteMarkdown.plain(source).hasPrefix("Gate"))
            #expect(NoteMarkdown.preview(source).characters.starts(with: "Gate"))
            #expect(NoteMarkdown.plain(source + "!") == source + "!")
            #expect(NoteMarkdown.preview(source + "!") == AttributedString(source + "!"))
        }

        @Test func compactNotesKeepLabelsAndBlockBoundaries() {
            let note = "# Refill\n\n- *First* [well](https://example.com)\n- ![Bridge](https://example.com/bridge.jpg)"
            #expect(NoteMarkdown.plain(note) == "Refill First well Bridge")
            #expect(NoteMarkdown.plain("Water & <no> food · 10:30") == "Water & <no> food · 10:30")
        }

        @Test func previewPreservesStructureAndInlineStyles() throws {
            let note = NoteMarkdown.preview(
                "# Ferry\n**Last** at *18:30*\n[Map](https://example.com)\n\n- Cash\n- Ticket")
            #expect(String(note.characters) == "Ferry\nLast at 18:30\nMap\n• Cash\n• Ticket")
            for label in ["Last", "Ferry"] {
                let range = try #require(note.range(of: label))
                #expect(note[range].inlinePresentationIntent?.contains(.stronglyEmphasized) == true)
            }
            let time = try #require(note.range(of: "18:30"))
            #expect(note[time].inlinePresentationIntent?.contains(.emphasized) == true)
            let map = try #require(note.range(of: "Map"))
            #expect(note[map].link?.absoluteString == "https://example.com")
        }

        @Test func onlyClickableLinksAreUnderlined() throws {
            let note = NoteMarkdown.preview("[Map](https://example.com) or https://example.org [File](file:///tmp/x)")
            for label in ["Map", "https://example.org"] {
                let range = try #require(note.range(of: label))
                #expect(note[range].swiftUI.underlineStyle == .single)
            }
            for label in ["or", "File"] {
                let range = try #require(note.range(of: label))
                #expect(note[range].swiftUI.underlineStyle == nil)
            }
        }

        @Test func imagePreviewAndUnsupportedLinksAreInert() {
            let note = NoteMarkdown.preview(
                "![Well](https://example.com/x.png) [File](file:///tmp/x) [Run](custom:go) [Relative](x)")
            #expect(note.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
            #expect(String(note.characters).contains("Well (example.com)"))
            #expect(String(note.characters).hasSuffix("File Run Relative"))
        }

        @Test func nestedBlocksDoNotRepeatTheParentListNumber() {
            let source = "1. Pier\n2. Ticket\n   > Bikes\n   > > Walk\n   - Cash\n3. Board"
            let preview = String(NoteMarkdown.preview(source).characters)
            #expect(preview == "1. Pier\n2. Ticket\n    ▏Bikes\n    ▏▏Walk\n    • Cash\n3. Board")
        }

        @Test func tableKeepsCellsAndRowsSeparate() {
            let note = NoteMarkdown.preview("| Ticket | Price |\n| --- | ---: |\n| Bike | €2 |")
            #expect(String(note.characters) == "Ticket    ·    Price\nBike    ·    €2")
        }
    }
}
