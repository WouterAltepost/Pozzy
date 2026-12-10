import Foundation
import Testing
@testable import Pozzy

/// Apple Health import (plan 0d step 4). Fixtures are real answers from the local stack
/// (`api/scripts/local_ios_stack.py` with SEED_LOCKED_IN=1, run on Wednesday 9 Dec 2026, plan
/// from Mon 30 Nov): an import of five workouts (today's run counted for Wednesday's session,
/// yesterday's as an extra run, one too short, one in the future, one with a bad duration), the
/// same workout again, a hand-logged Monday run merged with its Health twin and a duplicate,
/// the week with the extra run, attaching it to Sunday's long run (moved to Tuesday, with the
/// rule warnings), a run logged by hand for next week's session (moved here), the runs to rate,
/// a rating, and the conflict when a run already counts for a session.
struct TrainingHealthTests {
    static let importCreated = #"""
    {"data":{"created":2,"duplicate":0,"exists":0,"invalid":1,"merged":0,"results":[{"external_id":"short-1","reason":"too_short","run":null,"status":"skipped"},{"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","run":{"avg_hr":null,"date":"2026-12-08","distance_m":4000,"duration_s":1500,"effort":null,"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","id":"0d17a903-be8d-4269-ab87-ca147ed30fc7","knee_pain":null,"moved_from":null,"note":null,"pace_s_per_km":375,"session_id":null,"session_title":null,"source":"apple_health","started_at":"2026-12-08T07:00:00+01:00","warnings":[]},"status":"created"},{"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","run":{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":null,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":null,"moved_from":null,"note":null,"pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":"Easy run + strides","source":"apple_health","started_at":"2026-12-09T18:00:00+01:00","warnings":[]},"status":"created"},{"external_id":"future-1","reason":"future","run":null,"status":"skipped"},{"external_id":"bad-1","reason":"'duration_s' must be at least 30","run":null,"status":"invalid"}],"skipped":2},"error":null}
    """#

    static let importExists = #"""
    {"data":{"created":0,"duplicate":0,"exists":1,"invalid":0,"merged":0,"results":[{"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","run":{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":null,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":null,"note":null,"pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":null,"source":"apple_health","started_at":"2026-12-09T18:00:00+01:00"},"status":"exists"}],"skipped":0},"error":null}
    """#

    static let importMerged = #"""
    {"data":{"created":0,"duplicate":1,"exists":0,"invalid":0,"merged":1,"results":[{"external_id":"MERGE-1","run":{"avg_hr":140,"date":"2026-12-07","distance_m":3150,"duration_s":1130,"effort":3,"external_id":"MERGE-1","id":"d18a655a-da3e-4a27-a505-39b5b2769c73","knee_pain":0,"note":"Treadmill","pace_s_per_km":359,"session_id":null,"session_title":null,"source":"apple_health","started_at":"2026-12-07T19:00:00+01:00"},"status":"merged"},{"external_id":"DUP-1","run":{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":4,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":1,"note":"Felt easy","pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":null,"source":"apple_health","started_at":"2026-12-09T18:00:00+01:00"},"status":"duplicate"}],"skipped":0},"error":null}
    """#

    static let attach = #"""
    {"data":{"run":{"avg_hr":null,"date":"2026-12-08","distance_m":4000,"duration_s":1500,"effort":null,"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","id":"0d17a903-be8d-4269-ab87-ca147ed30fc7","knee_pain":null,"moved_from":"2026-12-13","note":null,"pace_s_per_km":375,"session_id":"f31827ed-e59e-4993-b50f-68711df2b558","session_title":"Long run","source":"apple_health","started_at":"2026-12-08T07:00:00+01:00","warnings":[{"code":"lift_same_day","message":"Pull is on Tue too: a run and a lift on one day."},{"code":"back_to_back","message":"Runs on back to back days (Easy run + strides on Wed)."}]},"session":{"category":"long","date":"2026-12-08","detail":"6 km easy, conversational.","entry_note":null,"hints":[],"id":"f31827ed-e59e-4993-b50f-68711df2b558","kind":"run","moved":true,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-13","position":0,"runs":[{"avg_hr":null,"date":"2026-12-08","distance_m":4000,"duration_s":1500,"effort":null,"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","id":"0d17a903-be8d-4269-ab87-ca147ed30fc7","knee_pain":null,"note":null,"pace_s_per_km":375,"session_id":"f31827ed-e59e-4993-b50f-68711df2b558","session_title":"Long run","source":"apple_health","started_at":"2026-12-08T07:00:00+01:00"}],"status":"done","target_distance_m":6000,"title":"Long run","tracker_id":"a10a7571-b391-4877-9fb7-2e2c6d33cb0f","week":2}},"error":null}
    """#

    static let runLoggedMoved = #"""
    {"data":{"avg_hr":null,"date":"2026-12-09","distance_m":5000,"duration_s":1800,"effort":5,"external_id":null,"id":"14c4f50a-2bf6-4e77-9baf-b16c08e40f35","knee_pain":2,"moved_from":"2026-12-16","note":null,"pace_s_per_km":360,"session_id":"233a8877-4eb3-4eff-8e08-dd1230a1e325","session_title":"Easy run + strides","source":"manual","started_at":null,"warnings":[{"code":"back_to_back","message":"Runs on back to back days (Long run on Tue)."},{"code":"shared_tick","message":"Easy run + strides is on Wed too: one tick counts for both."}]},"error":null}
    """#

    static let toRate = #"""
    {"data":[{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":null,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":null,"note":null,"pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":"Easy run + strides","source":"apple_health","started_at":"2026-12-09T18:00:00+01:00"},{"avg_hr":null,"date":"2026-12-08","distance_m":4000,"duration_s":1500,"effort":null,"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","id":"0d17a903-be8d-4269-ab87-ca147ed30fc7","knee_pain":null,"note":null,"pace_s_per_km":375,"session_id":null,"session_title":null,"source":"apple_health","started_at":"2026-12-08T07:00:00+01:00"}],"error":null}
    """#

    static let weekWithExtraRun = #"""
    {"data":{"days":[{"date":"2026-12-07","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"push","date":"2026-12-07","detail":"Chest, shoulders, triceps.","entry_note":null,"hints":[],"id":"a659fe3f-6475-4493-98e7-dad0b5a52332","kind":"gym","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-07","position":0,"runs":[],"status":"done","target_distance_m":null,"title":"Push","tracker_id":"d925b8c5-3740-4e62-9e9f-b1cbf5899386","week":2},{"category":"physio","date":"2026-12-07","detail":"Knee exercises, after Push.","entry_note":null,"hints":[],"id":"c4a913ca-22ba-4972-b59c-ead3242d1be4","kind":"physio","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-07","position":1,"runs":[],"status":"done","target_distance_m":null,"title":"Physio","tracker_id":"250c33f5-639d-43c7-a760-f9e239b277fe","week":2}],"today":false,"weekday":"Mon","work_day":false},{"date":"2026-12-08","events":[],"extra_runs":[{"avg_hr":null,"date":"2026-12-08","distance_m":4000,"duration_s":1500,"effort":null,"external_id":"A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF","id":"0d17a903-be8d-4269-ab87-ca147ed30fc7","knee_pain":null,"note":null,"pace_s_per_km":375,"session_id":null,"session_title":null,"source":"apple_health","started_at":"2026-12-08T07:00:00+01:00"}],"rest_day":false,"sessions":[{"category":"pull","date":"2026-12-08","detail":"Back, biceps.","entry_note":null,"hints":[],"id":"c4295975-18db-458d-b630-e1f0af517b81","kind":"gym","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-08","position":0,"runs":[],"status":"done","target_distance_m":null,"title":"Pull","tracker_id":"d925b8c5-3740-4e62-9e9f-b1cbf5899386","week":2}],"today":false,"weekday":"Tue","work_day":false},{"date":"2026-12-09","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"easy","date":"2026-12-09","detail":"5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.","entry_note":null,"hints":[],"id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","kind":"run","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-09","position":0,"runs":[{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":null,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":null,"note":null,"pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":"Easy run + strides","source":"apple_health","started_at":"2026-12-09T18:00:00+01:00"}],"status":"done","target_distance_m":5000,"title":"Easy run + strides","tracker_id":"a10a7571-b391-4877-9fb7-2e2c6d33cb0f","week":2}],"today":true,"weekday":"Wed","work_day":true},{"date":"2026-12-10","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"full","date":"2026-12-10","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","entry_note":null,"hints":[],"id":"51125d86-925f-483f-bd86-66ec3421f078","kind":"gym","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-10","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Full body","tracker_id":"d925b8c5-3740-4e62-9e9f-b1cbf5899386","week":2}],"today":false,"weekday":"Thu","work_day":false},{"date":"2026-12-11","events":[],"extra_runs":[],"rest_day":true,"sessions":[],"today":false,"weekday":"Fri","work_day":true},{"date":"2026-12-12","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"physio","date":"2026-12-12","detail":"Knee exercises.","entry_note":null,"hints":[],"id":"6364a40e-346b-444b-b8fd-975321b69443","kind":"physio","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-12","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Physio","tracker_id":"250c33f5-639d-43c7-a760-f9e239b277fe","week":2}],"today":false,"weekday":"Sat","work_day":false},{"date":"2026-12-13","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"long","date":"2026-12-13","detail":"6 km easy, conversational.","entry_note":null,"hints":[],"id":"f31827ed-e59e-4993-b50f-68711df2b558","kind":"run","moved":false,"note":null,"plan_id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","planned_date":"2026-12-13","position":0,"runs":[],"status":"planned","target_distance_m":6000,"title":"Long run","tracker_id":"a10a7571-b391-4877-9fb7-2e2c6d33cb0f","week":2}],"today":false,"weekday":"Sun","work_day":false}],"km_done":9.1,"km_planned":11.0,"plan":{"goal_pace_s":313,"goal_time_s":6600,"habits":{"gym":"d925b8c5-3740-4e62-9e9f-b1cbf5899386","physio":"250c33f5-639d-43c7-a760-f9e239b277fe","run":"a10a7571-b391-4877-9fb7-2e2c6d33cb0f"},"id":"db5d2519-7b86-41a0-b4a3-29f51c6699a8","name":"Project Locked In","notes":null,"race_date":"2027-02-28","race_distance_m":21098,"race_name":"Half marathon","rest_days":16,"start_date":"2026-11-30","weeks":13,"work_days":20},"sessions_done":4,"sessions_total":7,"today":"2026-12-09","week":2,"week_end":"2026-12-13","week_start":"2026-12-07"},"error":null}
    """#

    static let rated = #"""
    {"data":{"avg_hr":151,"date":"2026-12-09","distance_m":5100,"duration_s":1830,"effort":4,"external_id":"6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB","id":"bce00f8d-1740-41bc-9b35-79e249ac536e","knee_pain":1,"note":"Felt easy","pace_s_per_km":359,"session_id":"1eb910ba-ce14-4332-b00f-47b6c2f4d52d","session_title":"Easy run + strides","source":"apple_health","started_at":"2026-12-09T18:00:00+01:00"},"error":null}
    """#
    static let attachLinked = #"""
    {"data":null,"error":{"code":"run_linked","message":"This run already counts for Easy run + strides."}}
    """#

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    private let wednesday = Day(year: 2026, month: 12, day: 9)

    // MARK: - Workout to import item

    @Test func `a workout becomes an import item in whole metres, seconds and beats`() throws {
        let id = try #require(UUID(uuidString: "6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB"))
        let start = try #require(APIDate.parse("2026-12-09T18:00:00+01:00"))
        let workout = TrainingHealthWorkout(id: id, start: start, duration: 1829.5, distance: 5099.6, averageHeartRate: 150.6)
        let item = workout.importItem
        #expect(item.externalId == "6F1C2D3E-0A4B-4C5D-8E9F-0123456789AB")
        #expect(item.startedAt == start)
        #expect(item.distanceM == 5100)
        #expect(item.durationS == 1830)
        #expect(item.avgHr == 151)

        let down = TrainingHealthWorkout(id: id, start: start, duration: 1529.4, distance: 4100.4, averageHeartRate: 148.4).importItem
        #expect(down.durationS == 1529 && down.distanceM == 4100 && down.avgHr == 148)
    }

    @Test func `no heart rate is left out and no distance goes as zero`() throws {
        let id = UUID()
        let workout = TrainingHealthWorkout(id: id, start: .now, duration: 600, distance: nil, averageHeartRate: nil)
        #expect(workout.importItem.avgHr == nil)
        #expect(workout.importItem.distanceM == 0)
        #expect(workout.importItem.externalId == id.uuidString)
    }

    @Test func `the import body is what the API reads`() throws {
        let start = try #require(APIDate.parse("2026-12-08T07:00:00+01:00"))
        let id = try #require(UUID(uuidString: "A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF"))
        let body = TrainingImportBody(runs: [
            TrainingHealthWorkout(id: id, start: start, duration: 1500, distance: 4000, averageHeartRate: nil).importItem,
        ])
        let data = try API.makeEncoder().encode(body)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let runs = try #require(json["runs"] as? [[String: Any]])
        let run = try #require(runs.first)
        #expect(Set(run.keys) == ["external_id", "started_at", "distance_m", "duration_s"])
        #expect(run["external_id"] as? String == "A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF")
        #expect(run["started_at"] as? String == "2026-12-08T07:00:00+01:00")
        #expect(run["distance_m"] as? Int == 4000)
        #expect(run["duration_s"] as? Int == 1500)
    }

    @Test func `the rating body leaves out what was not set`() throws {
        let data = try API.makeEncoder().encode(TrainingRateBody(effort: 4, kneePain: nil, note: nil))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(json.keys) == ["effort"])
        let full = try API.makeEncoder().encode(TrainingRateBody(effort: 4, kneePain: 1, note: "Felt easy"))
        let fullJSON = try #require(try JSONSerialization.jsonObject(with: full) as? [String: Any])
        #expect(fullJSON["knee_pain"] as? Int == 1 && fullJSON["note"] as? String == "Felt easy")
    }

    // MARK: - Import answers

    @Test func `decodes an import with every status`() throws {
        let response: TrainingImportResponse = try decode(Self.importCreated)
        #expect(response.created == 2 && response.skipped == 2 && response.invalid == 1)
        #expect(response.merged == 0 && response.exists == 0 && response.duplicate == 0)
        #expect(response.results.map(\.status) == [.skipped, .created, .created, .skipped, .invalid])
        #expect(response.results[0].reason == "too_short" && response.results[0].run == nil)
        #expect(response.results[3].reason == "future")
        #expect(response.results[4].reason == "'duration_s' must be at least 30")

        let extra = try #require(response.results[1].run)
        #expect(extra.date == Day(year: 2026, month: 12, day: 8) && extra.distanceM == 4000)
        #expect(extra.sessionId == nil && extra.avgHr == nil && extra.isFromHealth)
        #expect(extra.externalId == "A1B2C3D4-E5F6-4711-8899-AABBCCDDEEFF")
        #expect(extra.movedFrom == nil && extra.warnings == [])

        let counted = try #require(response.results[2].run)
        #expect(counted.sessionTitle == "Easy run + strides" && counted.avgHr == 151 && counted.paceSPerKm == 359)
        #expect(counted.startedAt == APIDate.parse("2026-12-09T18:00:00+01:00"))
        #expect(response.newRuns.count == 2)
    }

    @Test func `the toast after an import says where each run went`() throws {
        let response: TrainingImportResponse = try decode(Self.importCreated)
        #expect(TrainingFormat.importMessage(response, today: wednesday)
            == "Imported 2 runs: Tue 4 km as an extra run; Wed \(TrainingFormat.km(5100)), counted for Easy run + strides")
        #expect(TrainingFormat.importSummary(response) == "2 new, 2 skipped, 1 not readable")
        // A week later the days carry their date.
        #expect(TrainingFormat.importMessage(response, today: wednesday.adding(days: 7))?.hasPrefix("Imported 2 runs: Tue 8 Dec 4 km") == true)
    }

    @Test func `the same workout again is nothing new`() throws {
        let response: TrainingImportResponse = try decode(Self.importExists)
        #expect(response.exists == 1 && response.newRuns.isEmpty)
        let run = try #require(response.results.first?.run)
        #expect(run.movedFrom == nil && run.warnings == nil && run.ruleWarnings.isEmpty)
        #expect(TrainingFormat.importMessage(response, today: wednesday) == nil)
        #expect(TrainingFormat.importSummary(response) == "No new runs, 1 already in Pozzy")
        #expect(TrainingFormat.importSummary(TrainingImportResponse(results: [])) == "No new runs in Apple Health")
    }

    @Test func `a merged run keeps what was typed and a duplicate is not new`() throws {
        let response: TrainingImportResponse = try decode(Self.importMerged)
        #expect(response.merged == 1 && response.duplicate == 1)
        let merged = try #require(response.results.first?.run)
        #expect(merged.isFromHealth && merged.distanceM == 3150 && merged.avgHr == 140)
        #expect(merged.effort == 3 && merged.kneePain == 0 && merged.note == "Treadmill")
        #expect(response.newRuns.map(\.status) == [.merged])
        #expect(TrainingFormat.importMessage(response, today: wednesday) == "Imported Mon \(TrainingFormat.km(3150)), matched with the run you logged")
        #expect(TrainingFormat.importSummary(response) == "1 new, 1 already in Pozzy")
    }

    @Test func `batches combine into one answer`() throws {
        let one: TrainingImportResponse = try decode(Self.importCreated)
        let two: TrainingImportResponse = try decode(Self.importMerged)
        let both = TrainingImportResponse.combined([one, two])
        #expect(both.results.count == 7 && both.created == 2 && both.merged == 1 && both.duplicate == 1 && both.invalid == 1)
        #expect(both.newRuns.count == 3)
    }

    // MARK: - Moves and warnings

    @Test func `the week lists an imported run that counts for no session`() throws {
        let week: TrainingWeek = try decode(Self.weekWithExtraRun)
        let tuesday = week.days[1]
        #expect(tuesday.sessions.map(\.title) == ["Pull"])
        let run = try #require(tuesday.extraRuns.first)
        #expect(run.isFromHealth && run.sessionId == nil && run.distanceM == 4000)
        #expect(week.days[2].sessions.first?.runs.first?.isFromHealth == true)
    }

    @Test func `attaching moves the session and brings the warnings`() throws {
        let result: TrainingAttachResult = try decode(Self.attach)
        #expect(result.session.title == "Long run" && result.session.status == .done)
        #expect(result.session.date == Day(year: 2026, month: 12, day: 8) && result.session.plannedDate == Day(year: 2026, month: 12, day: 13))
        #expect(result.session.moved && result.session.runs.first?.id == result.run.id)
        #expect(result.run.movedFrom == Day(year: 2026, month: 12, day: 13))
        #expect(result.run.ruleWarnings.map(\.code) == ["lift_same_day", "back_to_back"])
        #expect(TrainingFormat.attachMessage(result.run, session: result.session)
            == "Tue 4 km now counts for Long run, moved from Sun to Tue. Pull is on Tue too: a run and a lift on one day. Runs on back to back days (Easy run + strides on Wed).")
    }

    @Test func `a run that already counts elsewhere cannot be attached`() {
        #expect(throws: APIError.server(code: "run_linked", message: "This run already counts for Easy run + strides.", status: 409)) {
            let _: TrainingAttachResult = try API.unwrap(Data(Self.attachLinked.utf8), status: 409, decoder: API.makeDecoder())
        }
    }

    @Test func `a run logged by hand says where its session came from`() throws {
        let run: TrainingRun = try decode(Self.runLoggedMoved)
        #expect(run.source == "manual" && !run.isFromHealth)
        #expect(run.movedFrom == Day(year: 2026, month: 12, day: 16))
        #expect(run.ruleWarnings.map(\.code) == ["back_to_back", "shared_tick"])
        #expect(TrainingFormat.loggedMessage(run)
            == "Run logged: 5 km in 30:00. Easy run + strides moved from \(TrainingFormat.day(Day(year: 2026, month: 12, day: 16))) to \(TrainingFormat.day(wednesday)). Runs on back to back days (Long run on Tue). Easy run + strides is on Wed too: one tick counts for both.")
    }

    @Test func `a plain logged run keeps the short toast`() throws {
        var run: TrainingRun = try decode(Self.runLoggedMoved)
        run.movedFrom = nil
        run.warnings = []
        run.kneePain = 5
        #expect(TrainingFormat.loggedMessage(run) == "Run logged: 5 km in 30:00. Knee 5/10: the next longer run gets a hint.")
        run.kneePain = 2
        #expect(TrainingFormat.loggedMessage(run) == "Run logged: 5 km in 30:00")
    }

    @Test func `sentences end in a stop only when there are several`() {
        #expect(TrainingFormat.sentences(["Run deleted"]) == "Run deleted")
        #expect(TrainingFormat.sentences(["Moved", "Fri is your rest day."]) == "Moved. Fri is your rest day.")
        #expect(TrainingFormat.sentences([]) == "")
    }

    // MARK: - Rating

    @Test func `decodes the runs to rate and a rating`() throws {
        let runs: [TrainingRun] = try decode(Self.toRate)
        #expect(runs.count == 2 && runs.allSatisfy(\.isFromHealth))
        #expect(runs.allSatisfy { $0.effort == nil && $0.kneePain == nil })
        #expect(TrainingFormat.rateLine(runs[0]) == "30:30 · 5:59 /km · Easy run + strides")
        #expect(TrainingFormat.rateLine(runs[1]) == "25:00 · 6:15 /km · Extra run")

        let rated: TrainingRun = try decode(Self.rated)
        #expect(rated.effort == 4 && rated.kneePain == 1 && rated.note == "Felt easy")
        #expect(TrainingFormat.runFeel(rated) == "Effort 4 · Knee 1/10")
    }

    // MARK: - The fake source

    @Test func `the fake source hands out each workout once`() async throws {
        let now = try #require(APIDate.parse("2026-12-09T21:00:00+01:00"))
        let json = #"[{"id":"fake-today","minutes_ago":180,"distance_m":5100,"duration_s":1830,"avg_hr":151},{"id":"fake-old","started_at":"2026-11-01T08:00:00+01:00","distance_m":8000,"duration_s":2900}]"#
        let source = TrainingFakeRunSource(json: json, now: now)
        let since = now.addingTimeInterval(-TrainingHealthStore.lookBack)
        let first = try await source.workouts(after: nil, startingFrom: since)
        #expect(first.workouts.count == 1)
        let workout = try #require(first.workouts.first)
        #expect(workout.start == now.addingTimeInterval(-180 * 60))
        #expect(workout.importItem.distanceM == 5100 && workout.importItem.avgHr == 151)
        // A readable id is the same UUID every launch, so the server sees the same workout.
        let again = try await TrainingFakeRunSource(json: json, now: now).workouts(after: nil, startingFrom: since)
        #expect(again.workouts.first?.id == workout.id)
        let second = try await source.workouts(after: first.anchor, startingFrom: since)
        #expect(second.workouts.isEmpty)
    }
}

