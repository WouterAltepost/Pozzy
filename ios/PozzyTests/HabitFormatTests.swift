import Foundation
import Testing
@testable import Pozzy

struct HabitFormatTests {
    @Test(arguments: [(3.0, "3"), (2.5, "2.5"), (1.333, "1.33"), (0.0, "0"), (12.999, "13")])
    func `numbers drop trailing zeros`(value: Double, expected: String) {
        #expect(HabitFormat.number(value, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test func `numbers follow the region's decimal separator`() {
        #expect(HabitFormat.number(2.5, locale: Locale(identifier: "nl_NL")) == "2,5")
    }

    @Test func `next due reads relative to today`() throws {
        let today = try #require(Day("2026-12-01"))
        #expect(HabitFormat.nextDue(today, from: today) == "Today")
        #expect(HabitFormat.nextDue(today.adding(days: 1), from: today) == "Tomorrow")
        #expect(HabitFormat.nextDue(today.adding(days: 3), from: today) == "Fri")
        #expect(HabitFormat.nextDue(today.adding(days: 9), from: today) == "in 9 days")
    }

    @Test func `short day label`() throws {
        #expect(HabitFormat.shortDay(try #require(Day("2026-11-30"))) == "Mon 30 Nov")
    }
}
