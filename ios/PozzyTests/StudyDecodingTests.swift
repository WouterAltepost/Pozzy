import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local stack (`api/scripts/local_ios_stack.py`).
struct StudyDecodingTests {
    static let courses = """
    {"data":[{"code":"ECO240","deadlines":[{"course_code":"ECO240","course_id":"1082b51c-08f2-40e0-86ad-bd80985b00b2","course_name":"Behavioural Economics","done":true,"due_at":"2026-11-30T17:00:00+01:00","id":"09e5fdaf-7f1b-4261-8d44-f65f8e376f11","task_id":"27342350-3c89-4eb7-a256-86c6ee8aa95e","title":"Reading response","type":"assignment"},{"course_code":"ECO240","course_id":"1082b51c-08f2-40e0-86ad-bd80985b00b2","course_name":"Behavioural Economics","done":false,"due_at":"2026-12-08T13:30:00+01:00","id":"abeef82e-e716-4c89-8346-0a962585b983","task_id":"67340db9-74da-497e-bac5-08841cb4be36","title":"Group presentation","type":"presentation"}],"ects":5.0,"id":"1082b51c-08f2-40e0-86ad-bd80985b00b2","name":"Behavioural Economics","period":"Block 2","status":"active"},{"code":null,"deadlines":[{"course_code":null,"course_id":"8b0194f8-c863-4534-9235-e5526632f6b5","course_name":"Thesis seminar","done":false,"due_at":"2027-01-15T12:00:00+01:00","id":"8beb3946-ba47-4d18-aeac-5e373205cb32","task_id":"ed8ad691-0e36-4dd6-acb1-ecb54624ab0a","title":"Proposal draft","type":"other"}],"ects":null,"id":"8b0194f8-c863-4534-9235-e5526632f6b5","name":"Thesis seminar","period":"Block 3","status":"planned"}],"error":null}
    """

    /// `POST /api/study/courses` answers without `deadlines`.
    static let createdCourse = """
    {"data":{"code":"FIN301","ects":6.0,"id":"7e0358ec-28a7-4c7b-940d-1a6f5e9376c4","name":"Corporate Finance","period":"Block 2","status":"active"},"error":null}
    """

    static let deadlines = """
    {"data":[{"course_code":"FIN301","course_id":"7e0358ec-28a7-4c7b-940d-1a6f5e9376c4","course_name":"Corporate Finance","done":false,"due_at":"2026-12-03T23:59:00+01:00","id":"998fa1e2-942c-419b-9e1f-4393f9b6ac63","task_id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","title":"Problem set 4","type":"assignment"},{"course_code":null,"course_id":"8b0194f8-c863-4534-9235-e5526632f6b5","course_name":"Thesis seminar","done":false,"due_at":"2027-01-15T12:00:00+01:00","id":"8beb3946-ba47-4d18-aeac-5e373205cb32","task_id":null,"title":"Proposal draft","type":"other"}],"error":null}
    """

    static let applications = """
    {"data":[{"applied_at":"2026-12-02","company":"Adyen","id":"15668544-b2aa-4b1d-af27-70edb0d5e933","link":"https://careers.adyen.com","next_step":"Phone screen","next_step_date":"2026-12-04","notes":null,"role":"Finance intern","status":"applied"},{"applied_at":null,"company":"Rabobank","id":"7fa512a3-286e-4207-8211-ceaef7a0e3ff","link":null,"next_step":null,"next_step_date":null,"notes":null,"role":null,"status":"rejected"}],"error":null}
    """

    static let linkedTask = """
    {"data":{"area_id":"297f849a-b377-49df-91c3-a54d06a8f187","calendar_uid":null,"completed_at":null,"created_at":"2026-12-02T22:11:04+01:00","description":null,"due_date":"2026-12-03","estimated_minutes":null,"id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","important":true,"quadrant":"do","scheduled_end":null,"scheduled_start":null,"source":"manual","source_ref":"deadline:998fa1e2-942c-419b-9e1f-4393f9b6ac63","status":"todo","tags":["deadline","FIN301"],"title":"Problem set 4 (FIN301)","updated_at":"2026-12-02T22:11:04+01:00","urgent":true},"error":null}
    """

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    @Test func `decodes courses with their deadlines`() throws {
        let courses: [StudyCourse] = try decode(Self.courses)
        #expect(courses.count == 2)
        #expect(courses[0].code == "ECO240")
        #expect(courses[0].ects == 5)
        #expect(courses[0].status == .active)
        #expect(courses[0].deadlines?.count == 2)
        #expect(courses[0].deadlines?.first?.done == true)
        #expect(courses[1].code == nil)
        #expect(courses[1].ects == nil)
        #expect(courses[1].status == .planned)
        #expect(StudyFormat.courseMeta(courses[0]) == "ECO240 · Block 2 · 5 ECTS · 2 deadlines")
        #expect(StudyFormat.courseMeta(courses[1]) == "Block 3 · 1 deadline")
    }

    @Test func `a created course has no deadline list`() throws {
        let course: StudyCourse = try decode(Self.createdCourse)
        #expect(course.deadlines == nil)
        #expect(course.name == "Corporate Finance")
    }

    @Test func `decodes deadlines with Amsterdam due times and the linked task`() throws {
        let deadlines: [StudyDeadline] = try decode(Self.deadlines)
        let first = deadlines[0]
        #expect(first.dueAt == utc(2026, 12, 3, 22, 59))
        #expect(first.dueDay == Day("2026-12-03"))
        #expect(APIDate.time(first.dueAt) == "23:59")
        #expect(first.type == .assignment)
        #expect(first.taskId == "e674ee34-f491-453d-a432-1f2cfb49cc5f")
        #expect(first.courseLabel == "FIN301")
        #expect(deadlines[1].courseLabel == "Thesis seminar")
        #expect(deadlines[1].taskId == nil)
    }

    @Test func `decodes applications with optional days`() throws {
        let rows: [StudyApplication] = try decode(Self.applications)
        #expect(rows[0].status == .applied)
        #expect(rows[0].appliedAt == Day("2026-12-02"))
        #expect(rows[0].nextStepDate == Day("2026-12-04"))
        #expect(rows[0].link == "https://careers.adyen.com")
        #expect(rows[1].status == .rejected)
        #expect(rows[1].role == nil)
        #expect(rows[1].nextStepDate == nil)
    }

    @Test func `decodes the linked task`() throws {
        let task: StudyLinkedTask = try decode(Self.linkedTask)
        #expect(task.title == "Problem set 4 (FIN301)")
        #expect(task.status == "todo")
        #expect(task.dueDate == Day("2026-12-03"))
        #expect(task.urgent && task.important)
    }

    @Test func `edit bodies send cleared fields as null`() throws {
        let course = StudyCourseBody(name: "Stats", code: nil, period: nil, ects: nil, status: .passed)
        let courseJSON = try JSONSerialization.jsonObject(with: API.makeEncoder().encode(course)) as? [String: Any]
        #expect(courseJSON?["code"] is NSNull)
        #expect(courseJSON?["ects"] is NSNull)
        #expect(courseJSON?["status"] as? String == "passed")

        let app = StudyApplicationBody(company: "ING", role: nil, link: nil, status: .interview, appliedAt: Day("2026-12-01"), nextStep: nil, nextStepDate: nil, notes: nil)
        let appJSON = try JSONSerialization.jsonObject(with: API.makeEncoder().encode(app)) as? [String: Any]
        #expect(appJSON?["applied_at"] as? String == "2026-12-01")
        #expect(appJSON?["next_step_date"] is NSNull)
        #expect(appJSON?["notes"] is NSNull)
    }

    @Test func `a deadline body sends the due time with the Amsterdam offset`() throws {
        let body = StudyDeadlineBody(courseId: "c1", title: "Essay", dueAt: utc(2026, 12, 3, 22, 59), type: .exam)
        let json = try JSONSerialization.jsonObject(with: API.makeEncoder().encode(body)) as? [String: Any]
        #expect(json?["due_at"] as? String == "2026-12-03T23:59:00+01:00")
        #expect(json?["course_id"] as? String == "c1")
        #expect(json?["type"] as? String == "exam")
    }

    @Test func `urgency follows the web app's thresholds`() throws {
        let today = try #require(Day("2026-12-02"))
        #expect(StudyFormat.urgency(try #require(Day("2026-12-01")), today: today) == .overdue)
        #expect(StudyFormat.urgency(try #require(Day("2026-12-05")), today: today) == .soon)
        #expect(StudyFormat.urgency(try #require(Day("2026-12-06")), today: today) == .later)
        #expect(StudyFormat.urgency(try #require(Day("2026-12-01")), today: today, done: true) == .done)
        #expect(StudyFormat.stepIsSoon(Day("2026-12-04"), today: today))
        #expect(!StudyFormat.stepIsSoon(Day("2026-12-05"), today: today))
    }

    @Test func `day labels`() throws {
        let today = try #require(Day("2026-12-02"))
        #expect(StudyFormat.day(try #require(Day("2026-12-03")), today: today) == "Thu 3 Dec")
        #expect(StudyFormat.day(try #require(Day("2027-01-15")), today: today) == "Fri 15 Jan 2027")
        #expect(StudyFormat.relative(try #require(Day("2026-12-03")), today: today) == "Tomorrow")
        #expect(StudyFormat.relative(try #require(Day("2026-12-09")), today: today) == "in 7 days")
        #expect(StudyFormat.relative(try #require(Day("2026-11-29")), today: today) == "3 days ago")
        #expect(StudyFormat.number(7.5) == "7.5")
        #expect(StudyFormat.number(6) == "6")
    }
}
