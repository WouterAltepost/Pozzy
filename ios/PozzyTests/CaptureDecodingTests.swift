import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers of the local API with AI off (the rule parser proposed them):
/// `GET /api/captures` and `POST /api/captures/<id>/confirm`.
struct CaptureDecodingTests {
    static let list = #"""
    {"data": [{"created_at": "2026-12-02T22:11:16+01:00", "id": "280b2b4a-b2bb-41c6-ba15-f8aeeca05e3f", "parsed_type": "task", "processed_at": null, "proposal": {"confidence": 0.5, "fields": {"area": null, "description": null, "due_date": "2026-12-03", "estimated_minutes": 15, "important": false, "tags": [], "title": "call dentist 15 min urgent", "urgent": true}, "reason": "Default: a task", "source": "deterministic", "type": "task"}, "raw_text": "call dentist tomorrow 15 min urgent", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "efcd5640-2043-4bbe-b069-bfcc8a60ec73", "parsed_type": "goal", "processed_at": null, "proposal": {"confidence": 0.7, "fields": {"area": null, "target_value": 3.0, "title": "run 3x", "week": "next"}, "reason": "Prefixed with goal:", "source": "deterministic", "type": "goal"}, "raw_text": "goal: run 3x next week", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "2e78b66a-b133-4ed7-9543-0d8f8e08f70c", "parsed_type": "event", "processed_at": null, "proposal": {"confidence": 0.6, "fields": {"area": null, "description": null, "end": "2026-12-08T10:00:00+01:00", "start": "2026-12-08T09:00:00+01:00", "title": "standup"}, "reason": "Prefixed with event: and has a time", "source": "deterministic", "type": "event"}, "raw_text": "event: standup tue 09:00", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "475e028d-49ed-4f72-9112-1fd03e7eda7e", "parsed_type": "note", "processed_at": null, "proposal": {"confidence": 0.7, "fields": {"area": null, "body": "widgets on the lock screen", "tags": [], "title": "idea for Pozzy"}, "reason": "Prefixed with note:", "source": "deterministic", "type": "note"}, "raw_text": "note: idea for Pozzy\nwidgets on the lock screen", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "f59fdd18-068c-4ede-b714-958b9bb9e056", "parsed_type": "tracker", "processed_at": null, "proposal": {"confidence": 0.6, "fields": {"date": "2026-12-02", "note": null, "tracker": "Water", "value": 1.5}, "reason": "Starts with a tracker name", "source": "deterministic", "type": "tracker"}, "raw_text": "Water 1.5", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "f04a1840-e154-4dd2-aa43-e7b3c58ecca8", "parsed_type": null, "processed_at": null, "proposal": null, "raw_text": "buy a new bike lamp", "result_ref": null, "status": "new", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "6352076b-4fc7-41b0-bcb1-3c3a1c9b2039", "parsed_type": null, "processed_at": "2026-12-02T22:11:16.546128+01:00", "proposal": null, "raw_text": "discard me", "result_ref": null, "status": "discarded", "updated_at": "2026-12-02T22:11:16+01:00"}, {"created_at": "2026-12-02T22:11:16+01:00", "id": "b184be88-6546-4fdd-85b5-753c4d338634", "parsed_type": "task", "processed_at": "2026-12-02T22:11:16.630922+01:00", "proposal": {"confidence": 0.5, "confirmed": true, "fields": {"area": null, "description": null, "due_date": "2026-12-04", "estimated_minutes": null, "important": false, "tags": [], "title": "pick up parcel", "urgent": false}, "reason": "Default: a task", "source": "deterministic", "type": "task"}, "raw_text": "pick up parcel friday", "result_ref": "task:9ca3b74c-9360-41b0-868c-566f3b7c6560", "status": "processed", "updated_at": "2026-12-02T22:11:16+01:00"}], "error": null}
    """#

    static let confirmed = #"""
    {"data": {"capture": {"created_at": "2026-12-02T22:11:16+01:00", "id": "b184be88-6546-4fdd-85b5-753c4d338634", "parsed_type": "task", "processed_at": "2026-12-02T22:11:16.630922+01:00", "proposal": {"confidence": 0.5, "confirmed": true, "fields": {"area": null, "description": null, "due_date": "2026-12-04", "estimated_minutes": null, "important": false, "tags": [], "title": "pick up parcel", "urgent": false}, "reason": "Default: a task", "source": "deterministic", "type": "task"}, "raw_text": "pick up parcel friday", "result_ref": "task:9ca3b74c-9360-41b0-868c-566f3b7c6560", "status": "processed", "updated_at": "2026-12-02T22:11:16+01:00"}, "created": {"area_id": null, "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:11:16+01:00", "description": null, "due_date": "2026-12-04", "estimated_minutes": null, "id": "9ca3b74c-9360-41b0-868c-566f3b7c6560", "important": false, "quadrant": "eliminate", "scheduled_end": null, "scheduled_start": null, "source": "capture", "source_ref": "b184be88-6546-4fdd-85b5-753c4d338634", "status": "todo", "tags": [], "title": "pick up parcel", "updated_at": "2026-12-02T22:11:16+01:00", "urgent": false}}, "error": null}
    """#

    static func decodeList() throws -> [CaptureItem] {
        try API.unwrap(Data(list.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the inbox with every proposal type`() throws {
        let items = try Self.decodeList()
        #expect(items.count == 8)
        #expect(items.map(\.proposal?.type) == [.task, .goal, .event, .note, .tracker, nil, nil, .task])
        #expect(items.filter { $0.status == .new }.count == 6)

        let task = try #require(items[0].proposal?.fields)
        #expect(task.dueDate == Day("2026-12-03"))
        #expect(task.estimatedMinutes == 15)
        #expect(task.urgent == true)

        #expect(items[1].proposal?.fields?.targetValue == 3)
        #expect(items[1].proposal?.fields?.week == "next")
        #expect(items[3].rawText.contains("\n"))
        #expect(items[3].proposal?.fields?.body == "widgets on the lock screen")
        #expect(items[4].proposal?.fields?.value == 1.5)
        #expect(items[4].proposal?.fields?.date == Day("2026-12-02"))
        #expect(items[6].status == .discarded)
        #expect(items[7].resultRef == "task:9ca3b74c-9360-41b0-868c-566f3b7c6560")
        #expect(items[7].proposal?.confirmed == true)
    }

    @Test func `proposal lines and outcomes`() throws {
        let items = try Self.decodeList()
        #expect(CaptureFormat.proposalLine(items[0]) == "Task: call dentist 15 min urgent")
        #expect(CaptureFormat.proposalLine(items[4]) == "Habit: Water 1.5")
        #expect(CaptureFormat.proposalLine(items[5]) == "Not proposed yet")
        #expect(CaptureFormat.outcome(items[6]) == "Discarded")
        #expect(CaptureFormat.outcome(items[7]) == "Task created")
    }

    @Test func `decodes a confirm and says what was created`() throws {
        let result: CaptureConfirmResult = try API.unwrap(Data(Self.confirmed.utf8), status: 200, decoder: API.makeDecoder())
        #expect(result.capture.status == .processed)
        #expect(result.created.title == "pick up parcel")
        #expect(CaptureFormat.created(result) == "Created task “pick up parcel”")
    }

    @Test func `an event proposal round trips in Amsterdam time`() throws {
        let items = try Self.decodeList()
        let draft = CaptureDraft(proposal: items[2].proposal)
        #expect(draft.kind == .event)
        #expect(APIDate.time(draft.start) == "09:00")
        #expect(APIDate.time(draft.end) == "10:00")
        #expect(draft.problem == nil)
        let json = try encode(draft.confirmBody)
        #expect(json["type"] as? String == "event")
        let fields = try #require(json["fields"] as? [String: Any])
        #expect(fields["start"] as? String == "2026-12-08T09:00:00+01:00")
        #expect(fields["end"] as? String == "2026-12-08T10:00:00+01:00")
        #expect(fields["title"] as? String == "standup")
        #expect(fields["area"] is NSNull)
        #expect(!fields.keys.contains("due_date"))
    }

    @Test func `a time without an offset is Amsterdam wall time`() throws {
        let naive = try #require(CaptureFormat.dateTime("2026-12-08T09:00:00"))
        #expect(APIDate.format(naive) == "2026-12-08T09:00:00+01:00")
        let summer = try #require(CaptureFormat.dateTime("2026-07-01T09:00"))
        #expect(APIDate.format(summer) == "2026-07-01T09:00:00+02:00")
        let exact = try #require(CaptureFormat.dateTime("2026-12-08T08:00:00Z"))
        #expect(APIDate.time(exact) == "09:00")
        #expect(CaptureFormat.dateTime(nil) == nil)
    }

    @Test func `a task draft sends the task schema with nulls`() throws {
        let items = try Self.decodeList()
        var draft = CaptureDraft(proposal: items[0].proposal)
        #expect(draft.hasDue)
        #expect(draft.minutesText == "15")
        draft.tagsText = "health, #calls"
        let fields = try #require(try encode(draft.confirmBody)["fields"] as? [String: Any])
        #expect(fields["due_date"] as? String == "2026-12-03")
        #expect(fields["estimated_minutes"] as? Int == 15)
        #expect(fields["urgent"] as? Bool == true)
        #expect(fields["tags"] as? [String] == ["health", "calls"])
        #expect(fields["description"] is NSNull)
        #expect(Set(fields.keys) == ["title", "description", "area", "tags", "urgent", "important", "due_date", "estimated_minutes"])

        draft.minutesText = "2000"
        #expect(draft.problem != nil)
    }

    @Test func `switching type keeps the name`() throws {
        let items = try Self.decodeList()
        var draft = CaptureDraft(proposal: items[4].proposal)
        #expect(draft.kind == .tracker)
        #expect(draft.tracker == "Water")
        #expect(draft.valueText == "1.5")
        let fields = try #require(try encode(draft.confirmBody)["fields"] as? [String: Any])
        #expect(fields["value"] as? Double == 1.5)
        #expect(fields["date"] as? String == "2026-12-02")
        #expect(fields["note"] is NSNull)

        draft.switchKind(to: .note)
        #expect(draft.title == "Water")
        draft.valueText = "abc"
        draft.switchKind(to: .tracker)
        #expect(draft.problem == "The value is a number.")
        #expect(CaptureFormat.parseNumber("1,5") == 1.5)
    }

    private func encode(_ value: some Encodable) throws -> [String: Any] {
        let data = try API.makeEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
