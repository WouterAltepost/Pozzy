import Foundation
import Testing
@testable import Pozzy

struct APIDateTests {
    private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int = 0) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
    }

    @Test func `Amsterdam offset with microseconds`() throws {
        let date = try #require(APIDate.parse("2026-12-01T14:30:00.250000+01:00"))
        #expect(abs(date.timeIntervalSince(utc(2026, 12, 1, 13, 30)) - 0.25) < 0.001)
    }

    @Test func `summer offset and Z`() throws {
        #expect(APIDate.parse("2026-07-01T09:00:00+02:00") == utc(2026, 7, 1, 7, 0))
        #expect(APIDate.parse("2026-07-01T09:00:00Z") == utc(2026, 7, 1, 9, 0))
    }

    @Test func `naive datetimes are UTC`() {
        #expect(APIDate.parse("2026-12-01T19:07:33") == utc(2026, 12, 1, 19, 7, 33))
    }

    @Test func `a plain date is midnight in Amsterdam`() {
        #expect(APIDate.parse("2026-12-01") == utc(2026, 11, 30, 23, 0))
    }

    @Test func `garbage is nil`() {
        #expect(APIDate.parse("yesterday") == nil)
    }

    @Test func `format round trips with the Amsterdam offset`() throws {
        let date = utc(2026, 12, 1, 13, 30)
        #expect(APIDate.format(date) == "2026-12-01T14:30:00+01:00")
        #expect(APIDate.parse(APIDate.format(date)) == date)
        #expect(APIDate.time(date) == "14:30")
    }

    @Test func `the API decoder decodes Date fields`() throws {
        struct Row: Decodable { let startsAt: Date; let createdAt: Date }
        let json = #"{"data": {"starts_at": "2026-12-01T14:30:00+01:00", "created_at": "2026-12-01T13:30:00.5"}, "error": null}"#
        let row: Row = try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
        #expect(row.startsAt == utc(2026, 12, 1, 13, 30))
        #expect(abs(row.createdAt.timeIntervalSince(utc(2026, 12, 1, 13, 30)) - 0.5) < 0.001)
    }
}
