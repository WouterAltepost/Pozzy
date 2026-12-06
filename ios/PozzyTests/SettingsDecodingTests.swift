import Foundation
import Testing
@testable import Pozzy

/// Decoding and encoding for the Settings screens, from real responses of the local API
/// (seeded SQLite stack, 2026-12-02), and the row formatting.
struct SettingsDecodingTests {
    private func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    private func encode(_ value: some Encodable) throws -> [String: Any] {
        let data = try API.makeEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func `decodes the settings the screens edit`() throws {
        let values: SettingsValues = try decode(SettingsFixtures.settings)
        #expect(values.workingWindow == SettingsWorkingWindow(days: [1, 2, 3, 4, 5], start: "08:00", end: "18:00"))
        #expect(values.hourTargets["Work"] == 960)
        #expect(values.hourTargets["Study"] == 720)
        #expect(values.aiEnabled["mail_classify"] == true)
        #expect(values.aiEnabled["three_dos"] == nil)
        #expect(values.aiMonthlyBudgetUsd == 10)
        #expect(values.threeDosCount == 3)
        #expect(values.briefingTime == "07:00")
        let defaults: SettingsDefaults = try decode(SettingsFixtures.defaults)
        #expect(defaults.aiEnabled?["three_dos"] == true)
    }

    @Test func `one odd value does not block the page`() throws {
        let json = """
        {"data": {"working_window": "weird", "hour_targets": null, "ai_enabled": {"briefing": false},
          "three_dos_count": 4.0, "plan_buffer_minutes": "x", "ai_rules": ["One", "Two"], "calendar_areas": {"https://a/b_c/": "area-1"}}, "error": null}
        """
        let values: SettingsValues = try decode(json)
        #expect(values.workingWindow == nil)
        #expect(values.hourTargets.isEmpty)
        #expect(values.threeDosCount == 4)
        #expect(values.planBufferMinutes == nil)
        #expect(values.aiRules == ["One", "Two"])
        // Dictionary keys are data and stay as sent, underscores included.
        #expect(values.calendarAreas["https://a/b_c/"] == "area-1")
        #expect(values.aiContext == "")
    }

    @Test func `bodies use snake case keys and keep dictionary keys`() throws {
        let ai = try encode(SettingsAIBody(aiEnabled: ["mail_classify": false, "three_dos": true], aiMonthlyBudgetUsd: 7.5))
        #expect((ai["ai_enabled"] as? [String: Bool]) == ["mail_classify": false, "three_dos": true])
        #expect(ai["ai_monthly_budget_usd"] as? Double == 7.5)
        let targets = try encode(SettingsHourTargetsBody(hourTargets: ["Work": 960, "Study": 90]))
        #expect((targets["hour_targets"] as? [String: Int]) == ["Work": 960, "Study": 90])
        let window = try encode(SettingsWorkingWindowBody(workingWindow: SettingsWorkingWindow(days: [1, 3], start: "09:00", end: "17:30"), timezone: "Europe/Amsterdam", briefingTime: "06:45"))
        #expect(window["briefing_time"] as? String == "06:45")
        #expect((window["working_window"] as? [String: Any])?["days"] as? [Int] == [1, 3])
        let account = try encode(SettingsCalendarAccountBody(calendarUrls: ["u1"], writeCalendarUrl: nil, enabled: true))
        #expect(account["write_calendar_url"] is NSNull)
        #expect(account["calendar_urls"] as? [String] == ["u1"])
    }

    @Test func `decodes job runs, running ones without a result`() throws {
        let runs: [SettingsJobRun] = try decode(SettingsFixtures.jobRuns)
        #expect(runs.count == 6)
        #expect(runs.first?.name == "mail_sync")
        #expect(runs.first?.ok == nil)
        #expect(runs.contains { $0.ok == false && $0.message?.contains("CalDAV") == true })
    }

    @Test func `decodes the iCloud account and the mail accounts`() throws {
        let account: SettingsCalendarAccount = try decode(SettingsFixtures.calendarAccount)
        #expect(account.knownCalendars.map(\.name) == ["Home", "Work", "University"])
        #expect(account.calendarUrls.count == 2)
        #expect(account.writeCalendarUrl == account.knownCalendars.first?.url)
        #expect(account.lastSyncedAt != nil)
        let none: SettingsCalendarAccount? = try API.unwrapOptional(Data(#"{"data": null, "error": null}"#.utf8), status: 200, decoder: API.makeDecoder())
        #expect(none == nil)

        let mail: [SettingsMailAccount] = try decode(SettingsFixtures.mailAccounts)
        #expect(mail.map(\.label) == ["Personal", "Work", "Study"])
        #expect(mail[1].lastError == "AUTHENTICATIONFAILED Invalid credentials")
        #expect(mail[2].enabled == false)
        let sync: SettingsMailSyncResult = try decode(SettingsFixtures.mailSync)
        #expect(sync.accounts.count == 2)
        #expect(sync.classified?.classified == 6)
    }

    @Test func `decodes AI spend with recent calls`() throws {
        let spend: SettingsSpend = try decode(SettingsFixtures.spend)
        #expect(spend.last7Days.count == 7)
        #expect(!spend.month.byModel.isEmpty)
        #expect(spend.recent.contains { !$0.ok && $0.error != nil })
    }

    @Test func `formats working days and times`() throws {
        #expect(SettingsFormat.days([1, 2, 3, 4, 5]) == "Mon to Fri")
        #expect(SettingsFormat.days([1, 3, 5]) == "Mon, Wed, Fri")
        #expect(SettingsFormat.days([2, 1]) == "Mon, Tue")
        #expect(SettingsFormat.days([1, 2, 3, 5, 6, 7]) == "Mon to Wed, Fri to Sun")
        #expect(SettingsFormat.days(Array(1...7)) == "Every day")
        #expect(SettingsFormat.days([]) == "No days")
        #expect(SettingsFormat.window(SettingsWorkingWindow(days: [1, 2, 3, 4, 5], start: "08:00", end: "18:00")) == "Mon to Fri, 08:00 to 18:00")
        #expect(SettingsFormat.time(from: SettingsFormat.date(fromTime: "07:45")) == "07:45")
        #expect(SettingsFormat.parse("1,5") == 1.5)
        #expect(SettingsFormat.parse(" ") == nil)
        #expect(SettingsFormat.hours(960) == "16h")
        #expect(SettingsFormat.accountName("wout@alpacaai.nl") == "wout@alpacaai")
        #expect(SettingsFormat.jobName("three_do_rollover") == "Three do rollover")
        #expect(SettingsFormat.jobName("ai_cost_rollup") == "AI cost rollup")
        let now = try #require(APIDate.parse("2026-12-02T22:00:00+01:00"))
        #expect(SettingsFormat.when(try #require(APIDate.parse("2026-12-02T21:58:40+01:00")), now: now) == "21:58")
        #expect(SettingsFormat.when(try #require(APIDate.parse("2026-12-01T09:05:00+01:00")), now: now) == "Yesterday 09:05")
        #expect(SettingsFormat.when(try #require(APIDate.parse("2026-11-29T09:05:00+01:00")), now: now) == "Sun 29 Nov 09:05")
    }
}

private enum SettingsFixtures {
    static let settings = #"""
{"data": {"ai_context": "", "ai_enabled": {"briefing": true, "capture": true, "mail_classify": true, "scheduling": true, "weekly_review": true}, "ai_monthly_budget_usd": 10, "ai_rules": [], "ai_spend_daily": {}, "briefing_time": "07:00", "calendar_areas": {}, "calendar_sync_days_back": 7, "calendar_sync_days_forward": 30, "deadline_urgent_days": 3, "default_task_minutes": 60, "habit_reminders": true, "hour_targets": {"Study": 720, "Work": 960}, "mail_backfill_days": 7, "mail_classify_batch": 15, "mail_max_per_sync": 500, "mail_top_count": 5, "plan_buffer_minutes": 0, "slot_lookahead_days": 7, "three_dos_count": 3, "timezone": "Europe/Amsterdam", "week_start": 1, "working_window": {"days": [1, 2, 3, 4, 5], "end": "18:00", "start": "08:00"}}, "error": null}
"""#

    static let defaults = #"""
{"data": {"ai_context": "", "ai_enabled": {"briefing": true, "capture": true, "mail_classify": true, "scheduling": true, "three_dos": true, "weekly_review": true}, "ai_monthly_budget_usd": 10, "ai_rules": [], "ai_spend_daily": {}, "briefing_time": "07:00", "calendar_areas": {}, "calendar_sync_days_back": 7, "calendar_sync_days_forward": 30, "deadline_urgent_days": 3, "default_task_minutes": 60, "habit_reminders": true, "hour_targets": {"Work": 960}, "mail_backfill_days": 7, "mail_classify_batch": 15, "mail_max_per_sync": 500, "mail_top_count": 5, "plan_buffer_minutes": 0, "slot_lookahead_days": 7, "three_dos_count": 3, "timezone": "Europe/Amsterdam", "week_start": 1, "working_window": {"days": [1, 2, 3, 4, 5], "end": "18:00", "start": "08:00"}}, "error": null}
"""#

    static let jobRuns = #"""
{"data": [{"finished_at": null, "id": "7b6c1838-7b86-47af-a099-2bc8eb9a7c6d", "message": null, "name": "mail_sync", "ok": null, "started_at": "2026-12-02T21:58:40.973547+01:00"}, {"finished_at": "2026-12-02T21:44:40.973547+01:00", "id": "78e8b600-6856-4d60-9120-3c34826e1af0", "message": null, "name": "ai_cost_rollup", "ok": true, "started_at": "2026-12-02T21:43:40.973547+01:00"}, {"finished_at": "2026-12-02T21:29:40.973547+01:00", "id": "532fe11d-72c3-4fe1-9407-f31f5d6e6b4a", "message": "generated (deterministic)", "name": "daily_briefing", "ok": true, "started_at": "2026-12-02T21:28:40.973547+01:00"}, {"finished_at": "2026-12-02T21:14:40.973547+01:00", "id": "86cfe6cb-e3f2-44aa-aa39-0b5aa354dc7e", "message": "rolled 1 do", "name": "three_do_rollover", "ok": true, "started_at": "2026-12-02T21:13:40.973547+01:00"}, {"finished_at": "2026-12-02T20:59:40.973547+01:00", "id": "99cbbdc3-faa6-4152-bf0d-89e57d801308", "message": "CalDAV 401 Unauthorized: check ICLOUD_APP_PASSWORD", "name": "calendar_sync", "ok": false, "started_at": "2026-12-02T20:58:40.973547+01:00"}, {"finished_at": "2026-12-02T20:44:40.973547+01:00", "id": "9cfdedff-a9d3-42aa-be45-38289fe1c038", "message": "3 accounts, 4 new", "name": "mail_sync", "ok": true, "started_at": "2026-12-02T20:43:40.973547+01:00"}], "error": null}
"""#

    static let calendarAccount = #"""
{"data": {"caldav_url": "https://caldav.icloud.com", "calendar_urls": ["https://caldav.icloud.com/1234/calendars/home/", "https://caldav.icloud.com/1234/calendars/university/"], "enabled": true, "id": "ac34d0b8-7a70-4941-afbf-fa0d0ddb3307", "known_calendars": [{"name": "Home", "url": "https://caldav.icloud.com/1234/calendars/home/"}, {"name": "Work", "url": "https://caldav.icloud.com/1234/calendars/work_shared/"}, {"name": "University", "url": "https://caldav.icloud.com/1234/calendars/university/"}], "last_sync_error": null, "last_synced_at": "2026-12-02T22:01:40.966073+01:00", "name": "iCloud", "secret_ref": "env:ICLOUD_APP_PASSWORD", "username": "wouter@icloud.com", "write_calendar_url": "https://caldav.icloud.com/1234/calendars/home/"}, "error": null}
"""#

    static let mailAccounts = #"""
{"data": [{"color": "#2563eb", "created_at": "2026-12-02T22:13:40+01:00", "email": "wout.altepost@gmail.com", "enabled": true, "id": "d94eebf8-204a-4e5d-a948-15c505f10e13", "imap_host": "imap.gmail.com", "label": "Personal", "last_error": null, "last_synced_at": "2026-12-02T22:08:40.969075+01:00", "last_uid": null, "secret_ref": "env:wout.altepost@gmail.com", "sort_order": 0, "updated_at": "2026-12-02T22:13:40+01:00"}, {"color": "#dc2626", "created_at": "2026-12-02T22:13:40+01:00", "email": "wout@alpacaai.nl", "enabled": true, "id": "2ad71266-4c33-499b-9f71-ad9bf876194e", "imap_host": "imap.gmail.com", "label": "Work", "last_error": "AUTHENTICATIONFAILED Invalid credentials", "last_synced_at": null, "last_uid": null, "secret_ref": "env:wout@alpacaai.nl", "sort_order": 1, "updated_at": "2026-12-02T22:13:40+01:00"}, {"color": "#059669", "created_at": "2026-12-02T22:13:40+01:00", "email": "w.altepost@student.uva.nl", "enabled": false, "id": "14a8897c-fd6b-4ce8-9107-066e85a584ec", "imap_host": "imap.gmail.com", "label": "Study", "last_error": null, "last_synced_at": null, "last_uid": null, "secret_ref": "env:w.altepost@student.uva.nl", "sort_order": 2, "updated_at": "2026-12-02T22:13:40+01:00"}], "error": null}
"""#

    static let mailSync = #"""
{"data": {"accounts": [{"account_id": "d94eebf8-204a-4e5d-a948-15c505f10e13", "error": "No password for this account in MAIL_ACCOUNTS_JSON", "fetched": 0, "inserted": 0, "label": "Personal"}, {"account_id": "2ad71266-4c33-499b-9f71-ad9bf876194e", "error": "No password for this account in MAIL_ACCOUNTS_JSON", "fetched": 0, "inserted": 0, "label": "Work"}], "classified": {"by": "claude 0, rules 6", "classified": 6}, "counts": {"needs_reply": 0, "unclassified": 0, "unhandled": 6}}, "error": null}
"""#

    static let spend = #"""
{"data": {"budget_usd": 10, "last_7_days": [{"calls": 0, "cost": 0.0, "date": "2026-11-26"}, {"calls": 0, "cost": 0.0, "date": "2026-11-27"}, {"calls": 1, "cost": 0.0011, "date": "2026-11-28"}, {"calls": 1, "cost": 0.082, "date": "2026-11-29"}, {"calls": 1, "cost": 0.0039, "date": "2026-11-30"}, {"calls": 1, "cost": 0.012, "date": "2026-12-01"}, {"calls": 4, "cost": 0.03541, "date": "2026-12-02"}], "month": {"by_feature": [{"calls": 1, "cost": 0.0312, "failed": 0, "feature": "briefing", "input_tokens": 1500, "output_tokens": 240}, {"calls": 1, "cost": 0.012, "failed": 1, "feature": "scheduling", "input_tokens": 1800, "output_tokens": 280}, {"calls": 1, "cost": 0.00421, "failed": 0, "feature": "mail_classify", "input_tokens": 1200, "output_tokens": 200}, {"calls": 1, "cost": 0.0, "failed": 1, "feature": "classify_emails", "input_tokens": 0, "output_tokens": 0}, {"calls": 1, "cost": 0.0, "failed": 1, "feature": "daily_briefing", "input_tokens": 0, "output_tokens": 0}], "by_model": [{"calls": 3, "cost": 0.0432, "model": "claude-sonnet-4-5"}, {"calls": 2, "cost": 0.00421, "model": "claude-haiku-4-5"}], "calls": 5, "cost": 0.04741, "failed": 3, "from": "2026-12-01", "to": "2026-12-02"}, "recent": [{"cost": 0.0, "created_at": "2026-12-02T22:14:09+01:00", "error": "ClaudeCallError: ANTHROPIC_API_KEY is not set", "feature": "classify_emails", "id": "99d32246-896a-41f1-a5fa-eb820a485446", "input_tokens": 0, "model": "claude-haiku-4-5", "ok": false, "output_tokens": 0}, {"cost": 0.0, "created_at": "2026-12-02T22:13:57+01:00", "error": "ClaudeCallError: ANTHROPIC_API_KEY is not set", "feature": "daily_briefing", "id": "50736795-af41-408c-8c1f-6081aa065620", "input_tokens": 0, "model": "claude-sonnet-4-5", "ok": false, "output_tokens": 0}, {"cost": 0.00421, "created_at": "2026-12-02T21:13:40.973410+01:00", "error": null, "feature": "mail_classify", "id": "fe1a3049-a57c-4364-9d5a-6013c61076b5", "input_tokens": 1200, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 200}, {"cost": 0.0312, "created_at": "2026-12-02T16:13:40.973452+01:00", "error": null, "feature": "briefing", "id": "87d2636a-1a36-4ec9-8174-315459a6acf4", "input_tokens": 1500, "model": "claude-sonnet-4-5", "ok": true, "output_tokens": 240}, {"cost": 0.012, "created_at": "2026-12-01T20:13:40.973473+01:00", "error": "overloaded_error: Overloaded", "feature": "scheduling", "id": "aefb4a87-8b0e-4e39-81ce-9536a054b97e", "input_tokens": 1800, "model": "claude-sonnet-4-5", "ok": false, "output_tokens": 280}, {"cost": 0.0039, "created_at": "2026-11-30T20:13:40.973493+01:00", "error": null, "feature": "mail_classify", "id": "bfa7301c-4a4d-47fd-a1dd-0f59be373953", "input_tokens": 2100, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 320}, {"cost": 0.082, "created_at": "2026-11-29T19:13:40.973510+01:00", "error": null, "feature": "weekly_review", "id": "c51bab77-335d-4549-91fc-0d88530eca34", "input_tokens": 2400, "model": "claude-sonnet-4-5", "ok": true, "output_tokens": 360}, {"cost": 0.0011, "created_at": "2026-11-28T18:13:40.973530+01:00", "error": null, "feature": "capture", "id": "b031a6f4-ae65-4584-ae1d-71de01ccf8db", "input_tokens": 2700, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 400}], "today": "2026-12-02", "today_cost": 0.03541}, "error": null}
"""#
}
