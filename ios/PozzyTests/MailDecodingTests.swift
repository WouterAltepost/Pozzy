import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local API (seeded SQLite stack, integrations off).
struct MailDecodingTests {
    static let list = #"""
    {"data": [{"account": {"color": "#C0392B", "email": "wout@alpacaai.nl", "id": "43d532c0-7bc9-47c6-af0a-e1363bb8320f", "label": "Work"}, "account_id": "43d532c0-7bc9-47c6-af0a-e1363bb8320f", "area_id": "b540d38b-a2bb-42a7-b2fa-b6f9e747b685", "category": "client", "classified_at": "2026-12-02T21:15:43.271220+01:00", "classifier": "rules", "created_at": "2026-12-02T22:10:43+01:00", "date": "2026-12-02T21:10:43.271220+01:00", "from_email": "sanne@clientco.nl", "from_name": "Sanne de Vries", "gmail_url": "https://mail.google.com/mail/u/wout%40alpacaai.nl/#search/rfc822msgid:msg-0-1%40mail.example.com", "handled": false, "handled_at": null, "has_attachments": true, "id": "7788f7f6-354d-40ec-97c3-64d7df69181b", "labels": ["INBOX"], "message_id": "<msg-0-1@mail.example.com>", "needs_reply": true, "overrides": {"area_id": null, "category": null, "priority": null}, "priority": 1, "raw": {"area_id": "b540d38b-a2bb-42a7-b2fa-b6f9e747b685", "category": "client", "priority": 1}, "subject": "Contract renewal needs your signature today", "summary": "Sanne asks you to sign the renewed contract before 17:00 so invoicing can start.", "to_addrs": ["wout@alpacaai.nl"], "uid": 1000},
     {"account": {"color": "#2E9E6A", "email": "w.altepost@student.uva.nl", "id": "7bddde99-4c7a-4f56-bed4-efa606bfe9fb", "label": "Study"}, "account_id": "7bddde99-4c7a-4f56-bed4-efa606bfe9fb", "area_id": "39b687ae-3600-48bf-b948-474924ebed29", "category": "school", "classified_at": "2026-12-02T19:15:43.271220+01:00", "classifier": "rules", "created_at": "2026-12-02T22:10:43+01:00", "date": "2026-12-02T19:10:43.271220+01:00", "from_email": "notifications@instructure.com", "from_name": "UvA Canvas", "gmail_url": "https://mail.google.com/mail/u/w.altepost%40student.uva.nl/#search/rfc822msgid:msg-1-2%40mail.example.com", "handled": false, "handled_at": null, "has_attachments": false, "id": "c2b9246d-5e82-4d3e-89cf-94b6dcc1ffb6", "labels": ["INBOX"], "message_id": "<msg-1-2@mail.example.com>", "needs_reply": false, "overrides": {"area_id": null, "category": "finance", "priority": 2}, "priority": 2, "raw": {"area_id": "39b687ae-3600-48bf-b948-474924ebed29", "category": "school", "priority": 3}, "subject": "Assignment 3 due Friday: Econometrics", "summary": "Reminder that Assignment 3 for Econometrics is due Friday 23:59.", "to_addrs": ["w.altepost@student.uva.nl"], "uid": 1001}], "error": null}
    """#

    static let detail = #"""
    {"data": {"account": {"color": "#C0392B", "email": "wout@alpacaai.nl", "id": "43d532c0-7bc9-47c6-af0a-e1363bb8320f", "label": "Work"}, "account_id": "43d532c0-7bc9-47c6-af0a-e1363bb8320f", "area_id": "b540d38b-a2bb-42a7-b2fa-b6f9e747b685", "category": "client", "classified_at": "2026-12-02T21:15:43.271220+01:00", "classifier": "rules", "created_at": "2026-12-02T22:10:43+01:00", "date": "2026-12-02T21:10:43.271220+01:00", "from_email": "sanne@clientco.nl", "from_name": "Sanne de Vries", "gmail_url": "https://mail.google.com/mail/u/wout%40alpacaai.nl/#search/rfc822msgid:msg-0-1%40mail.example.com", "handled": false, "handled_at": null, "has_attachments": true, "id": "7788f7f6-354d-40ec-97c3-64d7df69181b", "labels": ["INBOX"], "message_id": "<msg-0-1@mail.example.com>", "needs_reply": true, "overrides": {"area_id": null, "category": null, "priority": null}, "priority": 1, "raw": {"area_id": "b540d38b-a2bb-42a7-b2fa-b6f9e747b685", "category": "client", "priority": 1}, "snippet": "Sanne asks you to sign the renewed contract before 17:00 so invoicing can start.\n\nHi Wouter,\n\nBest,\nSanne de Vries", "subject": "Contract renewal needs your signature today", "summary": "Sanne asks you to sign the renewed contract before 17:00 so invoicing can start.", "task_id": "ec8bbe3f-87ad-402a-9d38-649e84baa1b0", "to_addrs": ["wout@alpacaai.nl"], "uid": 1000}, "error": null}
    """#

    static let task = #"""
    {"data": {"created": true, "task": {"area_id": "b540d38b-a2bb-42a7-b2fa-b6f9e747b685", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:10:50+01:00", "description": "From: Sanne de Vries <sanne@clientco.nl>\nAccount: Work", "due_date": "2026-12-04", "estimated_minutes": null, "id": "ec8bbe3f-87ad-402a-9d38-649e84baa1b0", "important": true, "quadrant": "schedule", "scheduled_end": null, "scheduled_start": null, "source": "email", "source_ref": "7788f7f6-354d-40ec-97c3-64d7df69181b", "status": "todo", "tags": ["email"], "title": "Contract renewal needs your signature today", "updated_at": "2026-12-02T22:10:50+01:00", "urgent": false}}, "error": null}
    """#

    static let sync = #"""
    {"data": {"accounts": [{"account_id": "7b696684-35f8-4696-a8f9-0ffb5a7f46cd", "error": "No password for this account in MAIL_ACCOUNTS_JSON", "fetched": 0, "inserted": 0, "label": "Personal"}, {"account_id": "43d532c0-7bc9-47c6-af0a-e1363bb8320f", "error": null, "fetched": 4, "inserted": 3, "label": "Work"}], "classified": {"by": "claude 0, rules 3", "classified": 3}, "counts": {"needs_reply": 2, "unclassified": 0, "unhandled": 7}}, "error": null}
    """#

    static let accounts = #"""
    {"data": [{"color": "#2F5FB3", "created_at": "2026-12-02T22:10:43+01:00", "email": "wout.altepost@gmail.com", "enabled": true, "id": "7b696684-35f8-4696-a8f9-0ffb5a7f46cd", "imap_host": "imap.gmail.com", "label": "Personal", "last_error": "No password for this account in MAIL_ACCOUNTS_JSON", "last_synced_at": null, "last_uid": null, "secret_ref": null, "sort_order": 0, "updated_at": "2026-12-02T22:10:51+01:00"}], "error": null}
    """#

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    private func encode(_ body: some Encodable) throws -> [String: Any] {
        let data = try API.makeEncoder().encode(body)
        return try #require(try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any])
    }

    @Test func `decodes the inbox list without snippet or task`() throws {
        let emails: [MailMessage] = try decode(Self.list)
        #expect(emails.count == 2)
        let first = emails[0]
        #expect(first.sender == "Sanne de Vries")
        #expect(first.account?.label == "Work")
        #expect(first.account?.color == "#C0392B")
        #expect(first.priority == 1)
        #expect(first.category == "client")
        #expect(first.needsReply)
        #expect(first.hasAttachments)
        #expect(!first.handled)
        #expect(first.snippet == nil)
        #expect(first.taskId == nil)
        #expect(!first.hasOverride)
        #expect(first.raw.priority == 1)
        #expect(first.gmailLink?.host == "mail.google.com")
        #expect(Day(first.date) == Day("2026-12-02"))
        #expect(APIDate.time(first.date) == "21:10")

        let second = emails[1]
        #expect(second.hasOverride)
        #expect(second.overrides.category == "finance")
        #expect(second.overrides.priority == 2)
        #expect(second.overrides.areaId == nil)
        #expect(second.raw.priority == 3)
    }

    @Test func `decodes the detail with its snippet and task`() throws {
        let email: MailMessage = try decode(Self.detail)
        #expect(email.snippet?.hasPrefix("Sanne asks") == true)
        #expect(email.taskId == "ec8bbe3f-87ad-402a-9d38-649e84baa1b0")
        #expect(email.preview == "Sanne asks you to sign the renewed contract before 17:00 so invoicing can start.")
    }

    @Test func `a write answer keeps the snippet and task the screen knew`() throws {
        let detail: MailMessage = try decode(Self.detail)
        let emails: [MailMessage] = try decode(Self.list)
        var patched = try #require(emails.first)
        patched.handled = true
        let merged = patched.merged(over: detail)
        #expect(merged.handled)
        #expect(merged.snippet == detail.snippet)
        #expect(merged.taskId == detail.taskId)
    }

    @Test func `decodes accounts, task results and sync results`() throws {
        let accounts: [MailInboxAccount] = try decode(Self.accounts)
        #expect(accounts.first?.label == "Personal")
        #expect(accounts.first?.lastError?.hasPrefix("No password") == true)
        #expect(accounts.first?.lastSyncedAt == nil)

        let result: MailTaskResult = try decode(Self.task)
        #expect(result.created)
        #expect(result.task.title == "Contract renewal needs your signature today")
        #expect(result.task.dueDate == Day("2026-12-04"))

        let sync: MailSyncResult = try decode(Self.sync)
        #expect(sync.counts.unhandled == 7)
        #expect(sync.counts.needsReply == 2)
        #expect(MailFormat.syncSummary(sync) == "Synced: 3 new, 3 classified (claude 0, rules 3). Failed: Personal.")
    }

    @Test func `patch bodies send one field and clear with an explicit null`() throws {
        #expect(try encode(MailEmailPatchBody.handled(true)) as NSDictionary == ["handled": true])
        #expect(try encode(MailEmailPatchBody.priority(2)) as NSDictionary == ["priority_override": 2])
        let cleared = try encode(MailEmailPatchBody.priority(nil))
        #expect(cleared.keys.sorted() == ["priority_override"])
        #expect(cleared["priority_override"] is NSNull)
        #expect(try encode(MailEmailPatchBody.area("x")) as NSDictionary == ["area_override_id": "x"])
        let all = try encode(MailEmailPatchBody.clearOverrides)
        #expect(all.keys.sorted() == ["area_override_id", "category_override", "priority_override"])
        #expect(all.values.allSatisfy { $0 is NSNull })
    }

    @Test func `task body is empty without a due date`() throws {
        #expect(try encode(MailTaskBody(dueDate: nil)).isEmpty)
        #expect(try encode(MailTaskBody(dueDate: "2026-12-04")) as NSDictionary == ["due_date": "2026-12-04"])
    }

    @Test func `filters become the list query`() {
        var filters = MailFilters()
        #expect(filters.query == ["handled": "0"])
        #expect(filters.activeCount == 0)
        filters.mode = .all
        filters.accountId = "a"
        filters.category = "school"
        filters.areaId = "b"
        filters.priority = 1
        filters.reply = .needsReply
        filters.search = "  contract "
        #expect(filters.query == ["handled": "all", "account_id": "a", "category": "school", "area_id": "b", "priority": "1", "needs_reply": "1", "q": "contract"])
        #expect(filters.activeCount == 5)
        filters.resetSheet()
        #expect(filters.activeCount == 0)
        #expect(filters.query == ["handled": "all", "q": "contract"])
        #expect(MailMode.inbox.includes(handled: false))
        #expect(!MailMode.inbox.includes(handled: true))
        #expect(MailMode.handled.includes(handled: true))
        #expect(MailMode.all.includes(handled: false))
    }

    @Test func `list dates read like Apple Mail`() throws {
        let now = try #require(APIDate.parse("2026-12-02T22:00:00+01:00"))
        #expect(MailFormat.when(try #require(APIDate.parse("2026-12-02T08:05:00+01:00")), now: now) == "08:05")
        #expect(MailFormat.when(try #require(APIDate.parse("2026-12-01T23:59:00+01:00")), now: now) == "Yesterday")
        #expect(MailFormat.when(try #require(APIDate.parse("2026-11-28T10:00:00+01:00")), now: now) == "Saturday")
        #expect(MailFormat.when(try #require(APIDate.parse("2026-11-20T10:00:00+01:00")), now: now) == "20/11/26")
        #expect(MailFormat.full(try #require(APIDate.parse("2026-12-02T08:05:00+01:00"))) == "2 Dec 2026 at 08:05")
    }

    @Test func `initials and previews`() {
        #expect(MailFormat.initials(name: "Sanne de Vries", email: "s@x.nl") == "SV")
        #expect(MailFormat.initials(name: "", email: "noreply@github.com") == "N")
        #expect(MailFormat.initials(name: "Bunq", email: "noreply@bunq.com") == "B")
        #expect(MailFormat.initials(name: "", email: "wout.altepost@gmail.com") == "WA")
        #expect(MailFormat.initials(name: "", email: "") == "?")
        #expect(MailFormat.preview(summary: "Same", subject: "Same", snippet: "\n\n  First line\nSecond") == "First line")
        #expect(MailFormat.preview(summary: nil, subject: "S", snippet: nil) == "")
        #expect(MailFormat.preview(summary: "Short", subject: "S", snippet: "Body") == "Short")
        #expect(MailFormat.categoryTitle(nil) == "Other")
        #expect(MailFormat.priorityTitle(nil) == "Normal")
    }
}
