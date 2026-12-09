import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct OpeningHoursTests {
        private let utc = TimeZone(identifier: "UTC")!

        /// A time in the week that starts on Monday, 4 January 2027.
        private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = utc
            let monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4))!
            return monday.addingTimeInterval(Double(day) * 86400 + Double(hour) * 3600 + Double(minute) * 60)
        }

        private func open(_ text: String, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Bool {
            try #require(OpeningHours(text)).isOpen(at: at(day, hour, minute), in: utc)
        }

        @Test func daysWithTimes() throws {
            let text = "Mo-Fr 08:00-18:00; Sa 09:00-13:00"
            #expect(try open(text, 0, 10))
            #expect(try !open(text, 0, 7, 59))
            #expect(try open(text, 0, 8))
            #expect(try !open(text, 0, 18))
            #expect(try open(text, 5, 12))
            #expect(try !open(text, 5, 14))
            #expect(try !open(text, 6, 12))
        }

        @Test func alwaysOpen() throws {
            #expect(try open("24/7", 6, 3))
        }

        @Test func breakAtNoon() throws {
            let text = "Mo-Fr 08:00-12:00, 14:00-18:00"
            #expect(try open(text, 2, 11))
            #expect(try !open(text, 2, 13))
            #expect(try open(text, 2, 15))
        }

        @Test func pastMidnight() throws {
            let text = "Fr 22:00-02:00"
            #expect(try open(text, 4, 23))
            #expect(try open(text, 5, 1))
            #expect(try !open(text, 5, 3))
            #expect(try !open(text, 4, 1))
        }

        @Test func aLaterRuleReplacesTheDay() throws {
            let text = "Mo-Su 08:00-20:00; We off"
            #expect(try open(text, 1, 12))
            #expect(try !open(text, 2, 12))
        }

        @Test func daysAfterACommaAddToTheOthers() throws {
            let text = "Mo-Fr 08:00-18:00, Sa 09:00-12:00"
            #expect(try open(text, 0, 10))
            #expect(try open(text, 5, 10))
            #expect(try !open(text, 5, 13))
        }

        @Test func aWeekThatWrapsAround() throws {
            let text = "Sa-Mo 10:00-12:00"
            #expect(try open(text, 5, 11))
            #expect(try open(text, 6, 11))
            #expect(try open(text, 0, 11))
            #expect(try !open(text, 1, 11))
        }

        /// The time zone of the place counts, not that of the Mac.
        @Test func inTheZoneOfThePlace() throws {
            let hours = try #require(OpeningHours("Mo 08:00-10:00"))
            let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
            // 08:30 UTC on a Monday in January is 09:30 in Berlin; 09:30 UTC is 10:30 there.
            #expect(hours.isOpen(at: at(0, 8, 30), in: berlin))
            #expect(!hours.isOpen(at: at(0, 9, 30), in: berlin))
        }

        /// What GPeeks does not understand it does not read at all, rather than read it wrongly.
        @Test(arguments: [
            "", "sunrise-sunset", "Mo-Fr 08:00-18:00; Jan-Mar off", "\"by appointment\"", "Mo 8-18", "PH off",
        ])
        func notRead(_ text: String) {
            #expect(OpeningHours(text) == nil)
        }
    }
}
