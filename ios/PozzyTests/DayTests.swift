import Foundation
import Testing
@testable import Pozzy

struct DayTests {
    @Test func `parses and prints ISO days`() throws {
        let day = try #require(Day("2026-12-01"))
        #expect(day.iso == "2026-12-01")
        #expect(Day("2026-13-01") == nil)
        #expect(Day("nonsense") == nil)
    }

    @Test func `Monday is index 0 and Sunday is 6`() throws {
        #expect(try #require(Day("2026-11-30")).weekdayIndex == 0)
        #expect(try #require(Day("2026-12-06")).weekdayIndex == 6)
    }

    @Test(arguments: ["2026-11-30", "2026-12-02", "2026-12-06"])
    func `monday of the week`(raw: String) throws {
        #expect(try #require(Day(raw)).monday == Day("2026-11-30"))
    }

    @Test func `adding days crosses months and DST`() throws {
        #expect(try #require(Day("2026-10-24")).adding(days: 2) == Day("2026-10-26"))
        #expect(try #require(Day("2026-12-31")).adding(days: 1) == Day("2027-01-01"))
        #expect(try #require(Day("2026-03-01")).adding(days: -1) == Day("2026-02-28"))
    }

    @Test func `ISO week numbers start on Monday`() throws {
        #expect(try #require(Day("2026-12-01")).isoWeek == 49)
        #expect(try #require(Day("2027-01-01")).isoWeek == 53)
    }

    @Test func `ordering and distance`() throws {
        let a = try #require(Day("2026-11-29"))
        let b = try #require(Day("2026-12-01"))
        #expect(a < b)
        #expect(a.days(until: b) == 2)
    }
}
