import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The prompts an assistant's user can pick: what their text asks of the assistant. How the
    /// protocol hands them out is in MCPServerTests.
    @Suite struct MCPPromptsTests {
        /// Every word with an underscore in a text: the names of tools are written so, and nothing else is.
        private func names(in text: String) -> Set<String> {
            Set(text.matches(of: #/[a-z]+(_[a-z]+)+/#).map { String($0.output.0) })
        }

        private func report(language: String = "en", units: Units = .metric) throws -> String {
            try #require(MCPPrompts.text(of: "route_report", language: language, units: units))
        }

        /// A tool that is renamed or taken away must not stay behind in the text, and a report
        /// is not to change the route it is about, nor what the window shows.
        @Test func theReportNamesToolsThatAreThereAndOnlyRead() throws {
            let named = names(in: try report())
            #expect(
                named == [
                    "list_routes", "get_overview", "get_stages", "get_waypoints", "get_climbs", "get_daylight",
                    "get_surface", "find_supply", "get_section",
                ])
            for name in named {
                let tool = try #require(MCPTools.definitions.first { $0.name == name }, "\(name) is no tool")
                #expect(tool.readOnly, "\(name) changes something")
            }
        }

        /// The figures are GPeeks' own: the assistant copies them and works out none.
        @Test func theReportTakesEveryFigureFromATool() throws {
            let text = try report()
            #expect(text.contains("Every figure in the report is one a tool has answered."))
            #expect(text.contains("call no tool that changes the route or what the window shows"))
            // What the user asks for goes before the parts the text lists.
            let own = try #require(text.range(of: "that comes first"))
            let parts = try #require(text.range(of: "1. The name of the route"))
            #expect(own.lowerBound < parts.lowerBound)
        }

        /// Where the user has written nothing, the report is in the language GPeeks is shown in.
        @Test func theReportIsInTheLanguageOfTheApp() throws {
            #expect(try report(language: "de").contains("in German, the language of their GPeeks"))
            #expect(try report(language: "en").contains("in English, the language of their GPeeks"))
            #expect(try report(language: "fr").contains("in French, the language of their GPeeks"))
        }

        /// The tools answer in kilometres and metres whatever the app shows; the report is in what it shows.
        @Test func theReportIsInTheUnitsOfTheApp() throws {
            let metric = try report(units: .metric)
            #expect(metric.contains("Distances in kilometres and heights in metres"))
            #expect(!metric.contains("miles"))
            let imperial = try report(units: .imperial)
            #expect(imperial.contains("Distances in miles and heights in feet"))
            #expect(imperial.contains("1.609344 km"))
            #expect(imperial.contains("0.3048 m"))
            // Nothing else differs, and no tool is named in the one text only.
            #expect(names(in: imperial) == names(in: metric))
        }

        @Test func aNameNoPromptHasGivesNoText() {
            #expect(MCPPrompts.text(of: "get_overview", language: "en", units: .metric) == nil)
            #expect(MCPPrompts.text(of: "", language: "en", units: .metric) == nil)
            // Every prompt that is listed has a text.
            for prompt in MCPPrompts.definitions {
                #expect(MCPPrompts.text(of: prompt.name, language: "en", units: .metric)?.isEmpty == false)
            }
        }
    }
}
