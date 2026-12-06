import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local API (seeded SQLite stack).
struct NotesDecodingTests {
    static let list = #"""
    {"data": [{"area_id": "39b687ae-3600-48bf-b948-474924ebed29", "body": "# Chapters\n\n- Introduction\n- **Method**: panel data\n- Results\n\nSee [the guide](https://example.com).", "created_at": "2026-12-02T22:10:59+01:00", "id": "e4a592a6-f562-4021-b635-bbb4c0db950c", "pinned": true, "tags": ["thesis", "uva"], "title": "Thesis outline", "updated_at": "2026-12-02T22:10:59+01:00"},
     {"area_id": null, "body": "", "created_at": "2026-11-20T09:00:00+01:00", "id": "n2", "pinned": false, "tags": [], "title": "Empty", "updated_at": "2026-11-20T09:00:00+01:00"}], "error": null}
    """#

    static let deleted = #"{"data": {"deleted": "e4a592a6-f562-4021-b635-bbb4c0db950c"}, "error": null}"#

    @Test func `decodes the notes list`() throws {
        let notes: [NoteItem] = try API.unwrap(Data(Self.list.utf8), status: 200, decoder: API.makeDecoder())
        #expect(notes.count == 2)
        let first = notes[0]
        #expect(first.title == "Thesis outline")
        #expect(first.pinned)
        #expect(first.tags == ["thesis", "uva"])
        #expect(first.areaId == "39b687ae-3600-48bf-b948-474924ebed29")
        #expect(first.updatedAt.map(APIDate.time) == "22:10")
        #expect(notes[1].areaId == nil)
        #expect(NoteFormat.preview(first.body) == "Chapters")
        #expect(NoteFormat.preview(notes[1].body) == "No additional text")
    }

    @Test func `a delete answer decodes as ignored`() throws {
        let _: Ignored = try API.unwrap(Data(Self.deleted.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `the note body always sends the area, null when there is none`() throws {
        let data = try API.makeEncoder().encode(NoteBody(title: "T", body: "B", areaId: nil, tags: ["a"], pinned: true))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object.keys.sorted() == ["area_id", "body", "pinned", "tags", "title"])
        #expect(object["area_id"] is NSNull)
        #expect(object["tags"] as? [String] == ["a"])
        let withArea = try API.makeEncoder().encode(NoteBody(title: "T", body: "", areaId: "x", tags: [], pinned: false))
        let parsed = try #require(try JSONSerialization.jsonObject(with: withArea) as? [String: Any])
        #expect(parsed["area_id"] as? String == "x")
    }

    @Test func `previews drop markdown marks`() {
        #expect(NoteFormat.preview("\n\n## **Plan** for `today`") == "Plan for today")
        #expect(NoteFormat.preview("- [x] Read [the paper](https://x.org)") == "Read the paper")
        #expect(NoteFormat.preview("```\ncode\n```") == "code")
        #expect(NoteFormat.preview("1. First") == "First")
        #expect(NoteFormat.preview("   \n") == "No additional text")
    }

    @Test func `dates read like Notes`() throws {
        let now = try #require(APIDate.parse("2026-12-02T22:00:00+01:00"))
        #expect(NoteFormat.shortDate(APIDate.parse("2026-12-02T09:30:00+01:00"), now: now) == "09:30")
        #expect(NoteFormat.shortDate(APIDate.parse("2026-12-01T09:30:00+01:00"), now: now) == "Yesterday")
        #expect(NoteFormat.shortDate(APIDate.parse("2026-11-30T09:30:00+01:00"), now: now) == "Monday")
        #expect(NoteFormat.shortDate(APIDate.parse("2026-01-05T09:30:00+01:00"), now: now) == "5/1/26")
        #expect(NoteFormat.shortDate(nil, now: now) == "")
        #expect(NoteFormat.edited(APIDate.parse("2026-12-02T09:30:00+01:00")) == "Edited 2 Dec 2026 at 09:30")
    }

    @Test func `tags are trimmed, unhashed and unique`() {
        #expect(NoteFormat.cleanTags([" #thesis", "uva", "thesis", "", "  ", "##deep work "]) == ["thesis", "uva", "deep work"])
    }

    @Test func `filters become the list query`() {
        var filters = NoteFilters()
        #expect(filters.query.isEmpty)
        filters.areaId = "a"
        filters.tag = "thesis"
        filters.search = " plan "
        #expect(filters.query == ["area_id": "a", "tag": "thesis", "q": "plan"])
        #expect(filters.activeCount == 2)
    }

    @Test func `markdown lines become blocks`() {
        let text = """
        # Chapters

        - Introduction
        * [x] Done item
        - [ ] Open item
        2. Second


        > A quote
        ```
        let x = 1
          indented
        ```
        Plain **bold** text

        """
        #expect(NoteMarkdown.blocks(text) == [
            .heading(level: 1, text: "Chapters"),
            .gap,
            .bullet(text: "Introduction"),
            .task(done: true, text: "Done item"),
            .task(done: false, text: "Open item"),
            .numbered(number: "2", text: "Second"),
            .gap,
            .quote(text: "A quote"),
            .code(text: "let x = 1\n  indented"),
            .paragraph(text: "Plain **bold** text"),
        ])
        #expect(NoteMarkdown.blocks("").isEmpty)
        #expect(NoteMarkdown.blocks("```\nunclosed") == [.code(text: "unclosed")])
        #expect(NoteMarkdown.blocks("#nospace") == [.paragraph(text: "#nospace")])
    }

    @Test func `inline markdown keeps the text and marks bold and links`() {
        let attributed = NoteMarkdown.inline("A **Method** and [guide](https://example.com)")
        #expect(String(attributed.characters) == "A Method and guide")
        let bold = attributed.runs.first { String(attributed[$0.range].characters) == "Method" }
        #expect(bold?.inlinePresentationIntent?.contains(.stronglyEmphasized) == true)
        let link = attributed.runs.first { $0.link != nil }
        #expect(link?.link?.absoluteString == "https://example.com")
        #expect(String(NoteMarkdown.inline("**unclosed").characters).contains("unclosed"))
    }
}
