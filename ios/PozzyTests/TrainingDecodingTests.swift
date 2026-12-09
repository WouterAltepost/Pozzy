import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local stack (`api/scripts/local_ios_stack.py` with
/// SEED_LOCKED_IN=1, run on Wednesday 9 Dec 2026): a plan from Mon 30 Nov, so week 2; last week
/// trained with the Wednesday run moved to Thursday. For the week, the prediction, the hint and
/// the options, today's run was then logged with knee pain 5 (so Sunday's long run carries a
/// knee_hold hint), the 5 km test was logged ahead on its own Sun 27 Dec (the API now refuses a
/// run dated in the future; the answer's shape is the same), and scratch calendar events were
/// added. The move, swap and skip answers come from the same stack; the no-plan answers from an
/// empty database. The habit week keeps Running, Gym and Read 20 pages of the real grid.
struct TrainingDecodingTests {
    static let overview = #"""
    {"data":{"days_to_race":81,"days_to_start":0,"knee":[{"date":"2026-12-03","distance_m":4100,"knee_pain":1},{"date":"2026-12-06","distance_m":5000,"knee_pain":2}],"next_test":{"date":"2026-12-27","id":"cb660187-e535-4cf1-aa40-59b6875c47c4","title":"5 km test"},"plan":{"goal_pace_s":313,"goal_time_s":6600,"habits":{"gym":"91eaddeb-ea31-4167-b5bb-57e85089ade4","physio":"092a24ff-c856-4a3e-91bd-da3323fc93c2","run":"b4352a99-625c-454b-944e-a31297dd4c41"},"id":"883a45ff-e01d-4633-976a-d05523712424","name":"Project Locked In","notes":null,"race_date":"2027-02-28","race_distance_m":21098,"race_name":"Half marathon","rest_days":16,"start_date":"2026-11-30","weeks":13,"work_days":20},"prediction":null,"runs":[{"avg_hr":null,"date":"2026-12-06","distance_m":5000,"duration_s":1850,"effort":5,"external_id":null,"id":"5404feb2-a6be-41f3-a605-2cadad1c0e29","knee_pain":2,"note":null,"pace_s_per_km":370,"session_id":"7213abe6-81bf-471c-95fc-12d7a201b77e","session_title":"Long run","source":"manual","started_at":null},{"avg_hr":null,"date":"2026-12-03","distance_m":4100,"duration_s":1520,"effort":4,"external_id":null,"id":"ec151c54-2d52-4b56-b710-5b299959c4c5","knee_pain":1,"note":null,"pace_s_per_km":371,"session_id":"412d0be8-d68f-4885-b771-7dfe25aa6da7","session_title":"Easy run","source":"manual","started_at":null}],"today":"2026-12-09","today_sessions":[{"category":"easy","date":"2026-12-09","detail":"5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.","entry_note":null,"hints":[],"id":"246fd47c-7c8e-4258-86c3-30af9b3f56a5","kind":"run","moved":false,"note":null,"plan_id":"883a45ff-e01d-4633-976a-d05523712424","planned_date":"2026-12-09","position":0,"runs":[],"status":"today","target_distance_m":5000,"title":"Easy run + strides","tracker_id":"b4352a99-625c-454b-944e-a31297dd4c41","week":2}],"week":2,"weeks":[{"km_done":9.1,"km_planned":9.0,"long":{"category":"long","date":"2026-12-06","done_m":5000,"id":"7213abe6-81bf-471c-95fc-12d7a201b77e","planned_m":5000,"status":"done","title":"Long run"},"sessions_done":6,"sessions_due":7,"sessions_total":7,"week":1,"week_start":"2026-11-30"},{"km_done":0.0,"km_planned":11.0,"long":{"category":"long","date":"2026-12-13","done_m":null,"id":"8886e60e-0392-47e2-a9a1-00d7870d36cb","planned_m":6000,"status":"planned","title":"Long run"},"sessions_done":3,"sessions_due":4,"sessions_total":7,"week":2,"week_start":"2026-12-07"},{"km_done":0.0,"km_planned":12.0,"long":{"category":"long","date":"2026-12-20","done_m":null,"id":"42cb0a09-426a-4bef-ba7f-1be99594c6e9","planned_m":7000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":7,"week":3,"week_start":"2026-12-14"},{"km_done":0.0,"km_planned":11.3,"long":{"category":"test","date":"2026-12-27","done_m":null,"id":"cb660187-e535-4cf1-aa40-59b6875c47c4","planned_m":5000,"status":"planned","title":"5 km test"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":4,"week_start":"2026-12-21"},{"km_done":0.0,"km_planned":16.3,"long":{"category":"long","date":"2027-01-03","done_m":null,"id":"e741e1bb-f921-4475-b6ee-39e8d090438a","planned_m":8000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":5,"week_start":"2026-12-28"},{"km_done":0.0,"km_planned":20.6,"long":{"category":"long","date":"2027-01-10","done_m":null,"id":"acc98134-5c12-42fb-8fde-15185989a0ad","planned_m":9000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":6,"week_start":"2027-01-04"},{"km_done":0.0,"km_planned":22.6,"long":{"category":"long","date":"2027-01-17","done_m":null,"id":"53d3307a-67d5-4de8-a293-7324d9112aa8","planned_m":11000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":7,"week_start":"2027-01-11"},{"km_done":0.0,"km_planned":17.3,"long":{"category":"test","date":"2027-01-24","done_m":null,"id":"c17e257a-1ba0-45f3-98bb-ac492c2b8471","planned_m":10000,"status":"planned","title":"10 km test"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":8,"week_start":"2027-01-18"},{"km_done":0.0,"km_planned":27.0,"long":{"category":"long","date":"2027-01-31","done_m":null,"id":"92b0c2fa-dc0b-4de8-8dee-5d8329058172","planned_m":13000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":9,"week_start":"2027-01-25"},{"km_done":0.0,"km_planned":30.0,"long":{"category":"long","date":"2027-02-07","done_m":null,"id":"b3cd789d-70ed-4b4f-a6b5-c78721e3e66b","planned_m":15000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":10,"week_start":"2027-02-01"},{"km_done":0.0,"km_planned":32.0,"long":{"category":"long","date":"2027-02-14","done_m":null,"id":"a2772bf0-7018-405d-b9de-6df688331a42","planned_m":17000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":11,"week_start":"2027-02-08"},{"km_done":0.0,"km_planned":24.6,"long":{"category":"long","date":"2027-02-21","done_m":null,"id":"e1147aae-a637-400f-b4dc-009a4550f682","planned_m":12000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":12,"week_start":"2027-02-15"},{"km_done":0.0,"km_planned":28.4,"long":{"category":"race","date":"2027-02-28","done_m":null,"id":"20296a9e-5936-463c-be92-bd2bd1e2180d","planned_m":21098,"status":"planned","title":"Half marathon"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":13,"week_start":"2027-02-22"}],"weeks_total":13},"error":null}
    """#
    static let overviewPrediction = #"""
    {"data":{"days_to_race":81,"days_to_start":0,"knee":[{"date":"2026-12-03","distance_m":4100,"knee_pain":1},{"date":"2026-12-06","distance_m":5000,"knee_pain":2},{"date":"2026-12-09","distance_m":5200,"knee_pain":5},{"date":"2026-12-27","distance_m":5000,"knee_pain":2}],"next_test":{"date":"2027-01-24","id":"5e61e05f-bb70-48d0-9579-8caa45199df4","title":"10 km test"},"plan":{"goal_pace_s":313,"goal_time_s":6600,"habits":{"gym":"2363d638-e51a-4cde-b0db-7d56ef619e50","physio":"3b737fc2-5bf2-4936-930f-85059c7eda79","run":"1f423550-984d-4926-82a1-07d061a936af"},"id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","name":"Project Locked In","notes":null,"race_date":"2027-02-28","race_distance_m":21098,"race_name":"Half marathon","rest_days":16,"start_date":"2026-11-30","weeks":13,"work_days":20},"prediction":{"easy_pace_s":[407,437],"from_run":{"avg_hr":null,"date":"2026-12-27","distance_m":5000,"duration_s":1590,"effort":9,"external_id":null,"id":"fbf51219-6ebe-4b8a-8804-8ed0a6089cf6","knee_pain":2,"note":null,"pace_s_per_km":318,"session_id":"8dce8fae-1c90-47e0-bee1-07017c75b3a8","session_title":"5 km test","source":"manual","started_at":null},"half_s":7314,"race_pace_s":347,"tempo_pace_s":339,"ten_k_pace_s":332,"ten_k_s":3315,"vs_goal_s":714},"runs":[{"avg_hr":null,"date":"2026-12-27","distance_m":5000,"duration_s":1590,"effort":9,"external_id":null,"id":"fbf51219-6ebe-4b8a-8804-8ed0a6089cf6","knee_pain":2,"note":null,"pace_s_per_km":318,"session_id":"8dce8fae-1c90-47e0-bee1-07017c75b3a8","session_title":"5 km test","source":"manual","started_at":null},{"avg_hr":null,"date":"2026-12-09","distance_m":5200,"duration_s":1845,"effort":6,"external_id":null,"id":"1bb4cca6-b0c7-472c-bfae-7ddea84fa6e9","knee_pain":5,"note":"Knee stiff after 4 km","pace_s_per_km":355,"session_id":"c899680a-bde8-4f36-a72c-59225cf69ce6","session_title":"Easy run + strides","source":"manual","started_at":null},{"avg_hr":null,"date":"2026-12-06","distance_m":5000,"duration_s":1850,"effort":5,"external_id":null,"id":"36433a71-5ecc-4dba-9a6f-89cf7757d557","knee_pain":2,"note":null,"pace_s_per_km":370,"session_id":"44296c40-e7f3-4411-8f52-c817bb223b34","session_title":"Long run","source":"manual","started_at":null},{"avg_hr":null,"date":"2026-12-03","distance_m":4100,"duration_s":1520,"effort":4,"external_id":null,"id":"89bcd25b-907d-4f42-8d83-69f2d54afa97","knee_pain":1,"note":null,"pace_s_per_km":371,"session_id":"e357bf72-e756-4172-88d2-924d80813618","session_title":"Easy run","source":"manual","started_at":null}],"today":"2026-12-09","today_sessions":[{"category":"easy","date":"2026-12-09","detail":"5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.","entry_note":null,"hints":[],"id":"c899680a-bde8-4f36-a72c-59225cf69ce6","kind":"run","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-09","position":0,"runs":[{"avg_hr":null,"date":"2026-12-09","distance_m":5200,"duration_s":1845,"effort":6,"external_id":null,"id":"1bb4cca6-b0c7-472c-bfae-7ddea84fa6e9","knee_pain":5,"note":"Knee stiff after 4 km","pace_s_per_km":355,"session_id":"c899680a-bde8-4f36-a72c-59225cf69ce6","session_title":"Easy run + strides","source":"manual","started_at":null}],"status":"done","target_distance_m":5000,"title":"Easy run + strides","tracker_id":"1f423550-984d-4926-82a1-07d061a936af","week":2}],"week":2,"weeks":[{"km_done":9.1,"km_planned":9.0,"long":{"category":"long","date":"2026-12-06","done_m":5000,"id":"44296c40-e7f3-4411-8f52-c817bb223b34","planned_m":5000,"status":"done","title":"Long run"},"sessions_done":6,"sessions_due":7,"sessions_total":7,"week":1,"week_start":"2026-11-30"},{"km_done":5.2,"km_planned":11.0,"long":{"category":"long","date":"2026-12-13","done_m":null,"id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","planned_m":6000,"status":"planned","title":"Long run"},"sessions_done":4,"sessions_due":4,"sessions_total":7,"week":2,"week_start":"2026-12-07"},{"km_done":0.0,"km_planned":12.0,"long":{"category":"long","date":"2026-12-20","done_m":null,"id":"d321d195-7cb3-4395-ae54-661002f9cb21","planned_m":7000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":7,"week":3,"week_start":"2026-12-14"},{"km_done":5.0,"km_planned":11.3,"long":{"category":"test","date":"2026-12-27","done_m":5000,"id":"8dce8fae-1c90-47e0-bee1-07017c75b3a8","planned_m":5000,"status":"done","title":"5 km test"},"sessions_done":1,"sessions_due":0,"sessions_total":8,"week":4,"week_start":"2026-12-21"},{"km_done":0.0,"km_planned":16.3,"long":{"category":"long","date":"2027-01-03","done_m":null,"id":"dcc419c1-80db-4b44-acd0-77d46149c660","planned_m":8000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":5,"week_start":"2026-12-28"},{"km_done":0.0,"km_planned":20.6,"long":{"category":"long","date":"2027-01-10","done_m":null,"id":"151a1cf8-2501-4e9f-9253-476c576c2db6","planned_m":9000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":6,"week_start":"2027-01-04"},{"km_done":0.0,"km_planned":22.6,"long":{"category":"long","date":"2027-01-17","done_m":null,"id":"f8ce40b3-fd8f-4c48-8f06-bcf402a74523","planned_m":11000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":7,"week_start":"2027-01-11"},{"km_done":0.0,"km_planned":17.3,"long":{"category":"test","date":"2027-01-24","done_m":null,"id":"5e61e05f-bb70-48d0-9579-8caa45199df4","planned_m":10000,"status":"planned","title":"10 km test"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":8,"week_start":"2027-01-18"},{"km_done":0.0,"km_planned":27.0,"long":{"category":"long","date":"2027-01-31","done_m":null,"id":"786368ac-41be-4746-893e-a14dc6d62f6d","planned_m":13000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":9,"week_start":"2027-01-25"},{"km_done":0.0,"km_planned":30.0,"long":{"category":"long","date":"2027-02-07","done_m":null,"id":"59ae53d1-c05a-42c8-8929-295afd8eb6dc","planned_m":15000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":10,"week_start":"2027-02-01"},{"km_done":0.0,"km_planned":32.0,"long":{"category":"long","date":"2027-02-14","done_m":null,"id":"60691e97-4c96-4729-89fb-889ebe12a70c","planned_m":17000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":11,"week_start":"2027-02-08"},{"km_done":0.0,"km_planned":24.6,"long":{"category":"long","date":"2027-02-21","done_m":null,"id":"ece81893-5a88-4070-923a-ff9210246716","planned_m":12000,"status":"planned","title":"Long run"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":12,"week_start":"2027-02-15"},{"km_done":0.0,"km_planned":28.4,"long":{"category":"race","date":"2027-02-28","done_m":null,"id":"9c35f44f-2ccd-4f59-bc90-afe1ee5ec815","planned_m":21098,"status":"planned","title":"Half marathon"},"sessions_done":0,"sessions_due":0,"sessions_total":8,"week":13,"week_start":"2027-02-22"}],"weeks_total":13},"error":null}
    """#
    static let overviewNoPlan = #"""
    {"data":{"plan":null,"today":"2026-12-09"},"error":null}
    """#
    static let weekNoPlan = #"""
    {"data":{"days":[{"date":"2026-12-07","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Mon","work_day":false},{"date":"2026-12-08","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Tue","work_day":false},{"date":"2026-12-09","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":true,"weekday":"Wed","work_day":false},{"date":"2026-12-10","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Thu","work_day":false},{"date":"2026-12-11","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Fri","work_day":false},{"date":"2026-12-12","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Sat","work_day":false},{"date":"2026-12-13","events":[],"extra_runs":[],"rest_day":false,"sessions":[],"today":false,"weekday":"Sun","work_day":false}],"km_done":0.0,"km_planned":0.0,"plan":null,"sessions_done":0,"sessions_total":0,"today":"2026-12-09","week":null,"week_end":"2026-12-13","week_start":"2026-12-07"},"error":null}
    """#
    static let week = #"""
    {"data":{"days":[{"date":"2026-12-07","events":[],"extra_runs":[],"rest_day":false,"sessions":[{"category":"push","date":"2026-12-07","detail":"Chest, shoulders, triceps.","entry_note":null,"hints":[],"id":"2263816e-156a-43de-a9f0-59e24e28cbc4","kind":"gym","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-07","position":0,"runs":[],"status":"done","target_distance_m":null,"title":"Push","tracker_id":"2363d638-e51a-4cde-b0db-7d56ef619e50","week":2},{"category":"physio","date":"2026-12-07","detail":"Knee exercises, after Push.","entry_note":null,"hints":[],"id":"948157bf-342f-45e5-980b-d135d585240e","kind":"physio","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-07","position":1,"runs":[],"status":"done","target_distance_m":null,"title":"Physio","tracker_id":"3b737fc2-5bf2-4936-930f-85059c7eda79","week":2}],"today":false,"weekday":"Mon","work_day":false},{"date":"2026-12-08","events":[{"all_day":false,"end":"2026-12-08T12:30:00+01:00","location":"Ruppert","start":"2026-12-08T10:45:00+01:00","title":"Statistics lecture"}],"extra_runs":[],"rest_day":false,"sessions":[{"category":"pull","date":"2026-12-08","detail":"Back, biceps.","entry_note":null,"hints":[],"id":"fd6fc7dc-50ae-4ba5-8b22-9660146ddab6","kind":"gym","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-08","position":0,"runs":[],"status":"done","target_distance_m":null,"title":"Pull","tracker_id":"2363d638-e51a-4cde-b0db-7d56ef619e50","week":2}],"today":false,"weekday":"Tue","work_day":false},{"date":"2026-12-09","events":[{"all_day":false,"end":"2026-12-09T17:00:00+01:00","location":"Office","start":"2026-12-09T08:30:00+01:00","title":"Work"}],"extra_runs":[],"rest_day":false,"sessions":[{"category":"easy","date":"2026-12-09","detail":"5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.","entry_note":null,"hints":[],"id":"c899680a-bde8-4f36-a72c-59225cf69ce6","kind":"run","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-09","position":0,"runs":[{"avg_hr":null,"date":"2026-12-09","distance_m":5200,"duration_s":1845,"effort":6,"external_id":null,"id":"1bb4cca6-b0c7-472c-bfae-7ddea84fa6e9","knee_pain":5,"note":"Knee stiff after 4 km","pace_s_per_km":355,"session_id":"c899680a-bde8-4f36-a72c-59225cf69ce6","session_title":"Easy run + strides","source":"manual","started_at":null}],"status":"done","target_distance_m":5000,"title":"Easy run + strides","tracker_id":"1f423550-984d-4926-82a1-07d061a936af","week":2}],"today":true,"weekday":"Wed","work_day":true},{"date":"2026-12-10","events":[{"all_day":false,"end":"2026-12-10T15:00:00+01:00","location":null,"start":"2026-12-10T13:15:00+01:00","title":"Tutorial group"}],"extra_runs":[],"rest_day":false,"sessions":[{"category":"full","date":"2026-12-10","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","entry_note":null,"hints":[],"id":"7562463f-c386-4710-9753-e511943165d9","kind":"gym","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-10","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Full body","tracker_id":"2363d638-e51a-4cde-b0db-7d56ef619e50","week":2}],"today":false,"weekday":"Thu","work_day":false},{"date":"2026-12-11","events":[{"all_day":false,"end":"2026-12-11T17:00:00+01:00","location":"Office","start":"2026-12-11T08:30:00+01:00","title":"Work"}],"extra_runs":[],"rest_day":true,"sessions":[],"today":false,"weekday":"Fri","work_day":true},{"date":"2026-12-12","events":[{"all_day":true,"end":"2026-12-13T00:00:00+01:00","location":null,"start":"2026-12-12T00:00:00+01:00","title":"Mila's birthday"}],"extra_runs":[],"rest_day":false,"sessions":[{"category":"physio","date":"2026-12-12","detail":"Knee exercises.","entry_note":null,"hints":[],"id":"4646b1ca-98dc-4d74-83c5-d0dc2ff8b5e8","kind":"physio","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-12","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Physio","tracker_id":"3b737fc2-5bf2-4936-930f-85059c7eda79","week":2}],"today":false,"weekday":"Sat","work_day":false},{"date":"2026-12-13","events":[{"all_day":false,"end":"2026-12-13T20:30:00+01:00","location":null,"start":"2026-12-13T18:00:00+01:00","title":"Dinner with family"}],"extra_runs":[],"rest_day":false,"sessions":[{"category":"long","date":"2026-12-13","detail":"6 km easy, conversational.","entry_note":null,"hints":[{"code":"knee_hold","distance_m":5000,"message":"Knee pain 5/10 on Wed 9 Dec. Repeat 5 km instead of 6 km?"}],"id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","kind":"run","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-13","position":0,"runs":[],"status":"planned","target_distance_m":6000,"title":"Long run","tracker_id":"1f423550-984d-4926-82a1-07d061a936af","week":2}],"today":false,"weekday":"Sun","work_day":false}],"km_done":5.2,"km_planned":11.0,"plan":{"goal_pace_s":313,"goal_time_s":6600,"habits":{"gym":"2363d638-e51a-4cde-b0db-7d56ef619e50","physio":"3b737fc2-5bf2-4936-930f-85059c7eda79","run":"1f423550-984d-4926-82a1-07d061a936af"},"id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","name":"Project Locked In","notes":null,"race_date":"2027-02-28","race_distance_m":21098,"race_name":"Half marathon","rest_days":16,"start_date":"2026-11-30","weeks":13,"work_days":20},"sessions_done":4,"sessions_total":7,"today":"2026-12-09","week":2,"week_end":"2026-12-13","week_start":"2026-12-07"},"error":null}
    """#
    static let sessionHint = #"""
    {"data":{"category":"long","date":"2026-12-13","detail":"6 km easy, conversational.","entry_note":null,"hints":[{"code":"knee_hold","distance_m":5000,"message":"Knee pain 5/10 on Wed 9 Dec. Repeat 5 km instead of 6 km?"}],"id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","kind":"run","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-13","position":0,"runs":[],"status":"planned","target_distance_m":6000,"title":"Long run","tracker_id":"1f423550-984d-4926-82a1-07d061a936af","week":2},"error":null}
    """#
    static let runCreated = #"""
    {"data":{"avg_hr":null,"date":"2026-12-09","distance_m":5200,"duration_s":1845,"effort":6,"external_id":null,"id":"6a40e61d-9236-491e-aec1-ce5102b2f69c","knee_pain":5,"note":"Knee stiff after 4 km","pace_s_per_km":355,"session_id":"246fd47c-7c8e-4258-86c3-30af9b3f56a5","session_title":"Easy run + strides","source":"manual","started_at":null},"error":null}
    """#
    static let options = #"""
    {"data":{"days":[{"current":false,"date":"2026-12-07","events":[],"fits":false,"in_plan":true,"past":true,"rest_day":false,"sessions":[{"category":"push","date":"2026-12-07","id":"2263816e-156a-43de-a9f0-59e24e28cbc4","kind":"gym","status":"done","title":"Push"},{"category":"physio","date":"2026-12-07","id":"948157bf-342f-45e5-980b-d135d585240e","kind":"physio","status":"done","title":"Physio"}],"swaps":[{"allowed":false,"session":{"category":"push","date":"2026-12-07","id":"2263816e-156a-43de-a9f0-59e24e28cbc4","kind":"gym","status":"done","title":"Push"},"warnings":[]},{"allowed":false,"session":{"category":"physio","date":"2026-12-07","id":"948157bf-342f-45e5-980b-d135d585240e","kind":"physio","status":"done","title":"Physio"},"warnings":[{"code":"two_lifts","message":"Push is on Mon too: two lifts on one day."}]}],"warnings":[{"code":"two_lifts","message":"Push is on Mon too: two lifts on one day."}],"weekday":"Mon","work_day":false},{"current":false,"date":"2026-12-08","events":[{"all_day":false,"end":"2026-12-08T12:30:00+01:00","location":"Ruppert","start":"2026-12-08T10:45:00+01:00","title":"Statistics lecture"}],"fits":false,"in_plan":true,"past":true,"rest_day":false,"sessions":[{"category":"pull","date":"2026-12-08","id":"fd6fc7dc-50ae-4ba5-8b22-9660146ddab6","kind":"gym","status":"done","title":"Pull"}],"swaps":[{"allowed":false,"session":{"category":"pull","date":"2026-12-08","id":"fd6fc7dc-50ae-4ba5-8b22-9660146ddab6","kind":"gym","status":"done","title":"Pull"},"warnings":[]}],"warnings":[{"code":"two_lifts","message":"Pull is on Tue too: two lifts on one day."}],"weekday":"Tue","work_day":false},{"current":false,"date":"2026-12-09","events":[{"all_day":false,"end":"2026-12-09T17:00:00+01:00","location":"Office","start":"2026-12-09T08:30:00+01:00","title":"Work"}],"fits":false,"in_plan":true,"past":false,"rest_day":false,"sessions":[{"category":"easy","date":"2026-12-09","id":"c899680a-bde8-4f36-a72c-59225cf69ce6","kind":"run","status":"done","title":"Easy run + strides"}],"swaps":[{"allowed":false,"session":{"category":"easy","date":"2026-12-09","id":"c899680a-bde8-4f36-a72c-59225cf69ce6","kind":"run","status":"done","title":"Easy run + strides"},"warnings":[{"code":"work_day","message":"Wed is a work day: the gym is packed after 17:00."}]}],"warnings":[{"code":"lift_same_day","message":"Easy run + strides is on Wed too: a run and a lift on one day."},{"code":"work_day","message":"Wed is a work day: the gym is packed after 17:00."}],"weekday":"Wed","work_day":true},{"current":true,"date":"2026-12-10","events":[{"all_day":false,"end":"2026-12-10T15:00:00+01:00","location":null,"start":"2026-12-10T13:15:00+01:00","title":"Tutorial group"}],"fits":true,"in_plan":true,"past":false,"rest_day":false,"sessions":[],"swaps":[],"warnings":[],"weekday":"Thu","work_day":false},{"current":false,"date":"2026-12-11","events":[{"all_day":false,"end":"2026-12-11T17:00:00+01:00","location":"Office","start":"2026-12-11T08:30:00+01:00","title":"Work"}],"fits":false,"in_plan":true,"past":false,"rest_day":true,"sessions":[],"swaps":[],"warnings":[{"code":"rest_day","message":"Fri is your rest day."},{"code":"work_day","message":"Fri is a work day: the gym is packed after 17:00."}],"weekday":"Fri","work_day":true},{"current":false,"date":"2026-12-12","events":[{"all_day":true,"end":"2026-12-13T00:00:00+01:00","location":null,"start":"2026-12-12T00:00:00+01:00","title":"Mila's birthday"}],"fits":false,"in_plan":true,"past":false,"rest_day":false,"sessions":[{"category":"physio","date":"2026-12-12","id":"4646b1ca-98dc-4d74-83c5-d0dc2ff8b5e8","kind":"physio","status":"planned","title":"Physio"}],"swaps":[{"allowed":true,"session":{"category":"physio","date":"2026-12-12","id":"4646b1ca-98dc-4d74-83c5-d0dc2ff8b5e8","kind":"physio","status":"planned","title":"Physio"},"warnings":[{"code":"legs_before","message":"Legs the day before the long run."}]}],"warnings":[{"code":"legs_before","message":"Legs the day before the long run."}],"weekday":"Sat","work_day":false},{"current":false,"date":"2026-12-13","events":[{"all_day":false,"end":"2026-12-13T20:30:00+01:00","location":null,"start":"2026-12-13T18:00:00+01:00","title":"Dinner with family"}],"fits":false,"in_plan":true,"past":false,"rest_day":false,"sessions":[{"category":"long","date":"2026-12-13","id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","kind":"run","status":"planned","title":"Long run"}],"swaps":[{"allowed":true,"session":{"category":"long","date":"2026-12-13","id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","kind":"run","status":"planned","title":"Long run"},"warnings":[{"code":"back_to_back","message":"Runs on back to back days (Easy run + strides on Wed)."}]}],"warnings":[{"code":"lift_same_day","message":"Long run is on Sun too: a run and a lift on one day."}],"weekday":"Sun","work_day":false}],"session":{"category":"full","date":"2026-12-10","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","entry_note":null,"hints":[],"id":"7562463f-c386-4710-9753-e511943165d9","kind":"gym","moved":false,"note":null,"plan_id":"b6d42df0-b2bc-42bb-be0d-999d0f4b5f5a","planned_date":"2026-12-10","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Full body","tracker_id":"2363d638-e51a-4cde-b0db-7d56ef619e50","week":2},"week_start":"2026-12-07"},"error":null}
    """#
    static let move = #"""
    {"data":{"session":{"category":"full","date":"2026-12-12","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","entry_note":null,"hints":[],"id":"9f893026-f623-4c48-853a-550110669baf","kind":"gym","moved":true,"note":null,"plan_id":"883a45ff-e01d-4633-976a-d05523712424","planned_date":"2026-12-10","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Full body","tracker_id":"91eaddeb-ea31-4167-b5bb-57e85089ade4","week":2},"warnings":[{"code":"legs_before","message":"Legs the day before the long run."}]},"error":null}
    """#
    static let swap = #"""
    {"data":{"sessions":[{"category":"full","date":"2026-12-13","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","entry_note":null,"hints":[],"id":"9f893026-f623-4c48-853a-550110669baf","kind":"gym","moved":true,"note":null,"plan_id":"883a45ff-e01d-4633-976a-d05523712424","planned_date":"2026-12-10","position":0,"runs":[],"status":"planned","target_distance_m":null,"title":"Full body","tracker_id":"91eaddeb-ea31-4167-b5bb-57e85089ade4","week":2},{"category":"long","date":"2026-12-12","detail":"5 km easy: held at the last long run's distance for the knee.","entry_note":null,"hints":[],"id":"8886e60e-0392-47e2-a9a1-00d7870d36cb","kind":"run","moved":true,"note":null,"plan_id":"883a45ff-e01d-4633-976a-d05523712424","planned_date":"2026-12-13","position":0,"runs":[],"status":"planned","target_distance_m":5000,"title":"Long run","tracker_id":"b4352a99-625c-454b-944e-a31297dd4c41","week":2}]},"error":null}
    """#
    static let skipped = #"""
    {"data":{"category":"physio","date":"2026-12-12","detail":"Knee exercises.","entry_note":"Hungover","hints":[],"id":"4c93cf48-8c17-42bf-8dee-59be87a67192","kind":"physio","moved":false,"note":null,"plan_id":"883a45ff-e01d-4633-976a-d05523712424","planned_date":"2026-12-12","position":0,"runs":[],"status":"skipped","target_distance_m":null,"title":"Physio","tracker_id":"092a24ff-c856-4a3e-91bd-da3323fc93c2","week":2},"error":null}
    """#
    static let runLogged409 = #"""
    {"data":null,"error":{"code":"run_logged","message":"A run is logged for this session; delete the run to reopen it."}}
    """#
    static let trackersWeek = #"""
    {"data":{"today":"2026-12-09","trackers":[{"active":true,"area_color":"#d97706","area_id":"f17e81b5-91c8-45cb-9070-d7c289d07253","area_name":"Health","ask_in_review":true,"best_streak":19,"completion":1.0,"created_at":"2026-12-09T17:33:33","days":[{"date":"2026-12-07","due":true,"met":true,"note":null,"sessions":[{"category":"push","detail":"Chest, shoulders, triceps.","id":"2263816e-156a-43de-a9f0-59e24e28cbc4","kind":"gym","title":"Push"}],"status":"done","value":1.0},{"date":"2026-12-08","due":true,"met":true,"note":null,"sessions":[{"category":"pull","detail":"Back, biceps.","id":"fd6fc7dc-50ae-4ba5-8b22-9660146ddab6","kind":"gym","title":"Pull"}],"status":"done","value":1.0},{"date":"2026-12-09","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-10","due":true,"met":false,"note":null,"sessions":[{"category":"full","detail":"Legs plus upper body. Legs here, so Sunday's run gets three days.","id":"7562463f-c386-4710-9753-e511943165d9","kind":"gym","title":"Full body"}],"status":null,"value":null},{"date":"2026-12-11","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-12","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-13","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null}],"icon":"barbell","id":"2363d638-e51a-4cde-b0db-7d56ef619e50","name":"Gym","next_due":"2026-12-10","reminder_time":null,"schedule":"weekdays","schedule_days":21,"schedule_n":null,"sort_order":0,"streak":19,"target_period":"day","target_value":1.0,"training_plan":{"name":"Project Locked In","race_date":"2027-02-28"},"type":"daily_bool","unit":null,"week_met":null,"week_total":2.0},{"active":true,"area_color":"#059669","area_id":"3a3035e0-629d-45c0-9266-6a4a931c81c8","area_name":"Personal","ask_in_review":true,"best_streak":15,"completion":0.667,"created_at":"2026-12-09T17:33:33","days":[{"date":"2026-12-07","due":true,"met":true,"note":null,"status":"done","value":1.0},{"date":"2026-12-08","due":true,"met":false,"note":null,"status":null,"value":null},{"date":"2026-12-09","due":true,"met":true,"note":"On the train","status":"done","value":1.0},{"date":"2026-12-10","due":true,"met":false,"note":null,"status":null,"value":null},{"date":"2026-12-11","due":true,"met":false,"note":null,"status":null,"value":null},{"date":"2026-12-12","due":true,"met":false,"note":null,"status":null,"value":null},{"date":"2026-12-13","due":true,"met":false,"note":null,"status":null,"value":null}],"icon":"book","id":"d6759d84-f611-4788-82f1-bfac19545ed2","name":"Read 20 pages","next_due":"2026-12-09","reminder_time":null,"schedule":"daily","schedule_days":null,"schedule_n":null,"sort_order":1,"streak":1,"target_period":"day","target_value":1.0,"training_plan":null,"type":"daily_bool","unit":null,"week_met":null,"week_total":2.0},{"active":true,"area_color":"#d97706","area_id":"f17e81b5-91c8-45cb-9070-d7c289d07253","area_name":"Health","ask_in_review":true,"best_streak":3,"completion":1.0,"created_at":"2026-12-09T17:33:33","days":[{"date":"2026-12-07","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-08","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-09","due":true,"met":true,"note":null,"sessions":[{"category":"easy","detail":"5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.","id":"c899680a-bde8-4f36-a72c-59225cf69ce6","kind":"run","title":"Easy run + strides"}],"status":"done","value":1.0},{"date":"2026-12-10","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-11","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-12","due":false,"met":false,"note":null,"sessions":[],"status":null,"value":null},{"date":"2026-12-13","due":true,"met":false,"note":null,"sessions":[{"category":"long","detail":"6 km easy, conversational.","id":"114c1bb2-6f90-4179-a6ea-806d9919ef3c","kind":"run","title":"Long run"}],"status":null,"value":null}],"icon":"run","id":"1f423550-984d-4926-82a1-07d061a936af","name":"Running","next_due":"2026-12-09","reminder_time":null,"schedule":"daily","schedule_days":null,"schedule_n":null,"sort_order":8,"streak":3,"target_period":"day","target_value":1.0,"training_plan":{"name":"Project Locked In","race_date":"2027-02-28"},"type":"daily_bool","unit":null,"week_met":null,"week_total":1.0}],"week_end":"2026-12-13","week_start":"2026-12-07"},"error":null}
    """#

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the overview before the first test`() throws {
        let overview: TrainingOverview = try decode(Self.overview)
        let plan = try #require(overview.plan)
        #expect(plan.name == "Project Locked In")
        #expect(plan.startDate == Day("2026-11-30"))
        #expect(plan.raceDate == Day("2027-02-28"))
        #expect(plan.goalTimeS == 6600 && plan.goalPaceS == 313)
        #expect(plan.raceDistanceM == 21098 && plan.weeks == 13)
        #expect(plan.workDays == 0b0010100 && plan.restDays == 0b0010000)
        #expect(overview.today == Day("2026-12-09"))
        #expect(overview.week == 2 && overview.weeksTotal == 13)
        #expect(overview.daysToRace == 81 && overview.daysToStart == 0)
        #expect(overview.prediction == nil)
        #expect(overview.nextTest?.title == "5 km test")
        #expect(overview.nextTest?.date == Day("2026-12-27"))
        #expect(overview.weeks.count == 13)
        #expect(overview.weeks[0].long?.doneM == 5000 && overview.weeks[0].long?.status == .done)
        #expect(overview.weeks[0].kmDone == 9.1 && overview.weeks[0].kmPlanned == 9)
        #expect(overview.weeks[1].long?.plannedM == 6000 && overview.weeks[1].long?.doneM == nil)
        #expect(overview.weeks[12].long?.category == "race")
        #expect(overview.todaySessions.map(\.title) == ["Easy run + strides"])
        #expect(overview.todaySessions.first?.status == .today)
        #expect(overview.runs.count == 2)
        #expect(overview.runs[0].paceSPerKm == 370 && overview.runs[0].sessionTitle == "Long run")
        #expect(overview.knee.map(\.kneePain) == [1, 2])
        #expect(TrainingFormat.countdown(overview) == "81 days to race day")
    }

    @Test func `decodes the prediction and its paces`() throws {
        let overview: TrainingOverview = try decode(Self.overviewPrediction)
        let prediction = try #require(overview.prediction)
        #expect(prediction.halfS == 7314 && prediction.tenKS == 3315)
        #expect(prediction.racePaceS == 347 && prediction.tenKPaceS == 332 && prediction.tempoPaceS == 339)
        #expect(prediction.easyPaceS == [407, 437])
        #expect(prediction.vsGoalS == 714)
        #expect(prediction.fromRun.sessionTitle == "5 km test" && prediction.fromRun.distanceM == 5000)
        #expect(overview.nextTest?.title == "10 km test")
        #expect(overview.weeks[3].long?.category == "test" && overview.weeks[3].long?.doneM == 5000)
        #expect(TrainingFormat.duration(prediction.halfS) == "2:01:54")
        #expect(TrainingFormat.versusGoal(714) == "11:54 slower than goal")
        #expect(TrainingFormat.paceRange(prediction.easyPaceS) == "6:47 to 7:17 /km")
    }

    @Test func `with no plan the overview and the week still decode`() throws {
        let overview: TrainingOverview = try decode(Self.overviewNoPlan)
        #expect(overview.plan == nil)
        #expect(overview.weeks.isEmpty && overview.runs.isEmpty && overview.todaySessions.isEmpty)
        #expect(TrainingFormat.countdown(overview) == "")
        let week: TrainingWeek = try decode(Self.weekNoPlan)
        #expect(week.plan == nil && week.week == nil)
        #expect(week.days.count == 7 && week.days.allSatisfy(\.sessions.isEmpty))
    }

    @Test func `decodes the week with events, runs and a knee hint`() throws {
        let week: TrainingWeek = try decode(Self.week)
        #expect(week.week == 2 && week.weekStart == Day("2026-12-07") && week.weekEnd == Day("2026-12-13"))
        #expect(week.kmPlanned == 11 && week.kmDone == 5.2)
        #expect(week.sessionsDone == 4 && week.sessionsTotal == 7)
        #expect(week.days.map(\.weekday) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        let wed = week.days[2]
        #expect(wed.today && wed.workDay && !wed.restDay)
        #expect(wed.events.first?.title == "Work" && wed.events.first?.allDay == false)
        let work = try #require(wed.events.first)
        #expect(APIDate.time(work.start) == "08:30")
        let run = try #require(wed.sessions.first)
        #expect(run.kind == .run && run.category == "easy" && run.status == .done)
        #expect(run.targetDistanceM == 5000 && !run.moved)
        #expect(run.runs.first?.kneePain == 5 && run.runs.first?.note == "Knee stiff after 4 km")
        let logged = try #require(run.runs.first)
        #expect(TrainingFormat.runLine(logged).hasSuffix("30:45 · 5:55 /km"))
        let fri = week.days[4]
        #expect(fri.restDay && fri.workDay && fri.sessions.isEmpty)
        #expect(week.days[5].events.first?.allDay == true)
        let birthday = try #require(week.days[5].events.first)
        #expect(TrainingFormat.event(birthday) == "All day · Mila's birthday")
        let long = try #require(week.days[6].sessions.first)
        #expect(long.status == .planned)
        #expect(long.hints.first?.isHold == true && long.hints.first?.distanceM == 5000)
        #expect(week.days[0].sessions.map(\.kind) == [.gym, .physio])
    }

    @Test func `decodes a session, a logged run and a skip`() throws {
        let session: TrainingSession = try decode(Self.sessionHint)
        #expect(session.title == "Long run" && session.week == 2)
        #expect(session.hints.first?.message == "Knee pain 5/10 on Wed 9 Dec. Repeat 5 km instead of 6 km?")
        let run: TrainingRun = try decode(Self.runCreated)
        #expect(run.distanceM == 5200 && run.durationS == 1845 && run.paceSPerKm == 355)
        #expect(run.effort == 6 && run.kneePain == 5 && run.source == "manual")
        #expect(run.sessionTitle == "Easy run + strides" && run.startedAt == nil)
        let skipped: TrainingSession = try decode(Self.skipped)
        #expect(skipped.status == .skipped && skipped.entryNote == "Hungover")
    }

    @Test func `decodes the move options with warnings and swaps`() throws {
        let options: TrainingOptions = try decode(Self.options)
        #expect(options.session.title == "Full body")
        #expect(options.weekStart == Day("2026-12-07"))
        let days = Dictionary(uniqueKeysWithValues: options.days.map { ($0.weekday, $0) })
        let thu = try #require(days["Thu"])
        #expect(thu.current && thu.fits && thu.warnings.isEmpty)
        #expect(days["Mon"]?.past == true)
        #expect(days["Fri"]?.warnings.map(\.code) == ["rest_day", "work_day"])
        #expect(days["Sat"]?.warnings.first?.message == "Legs the day before the long run.")
        let wedSwap = try #require(days["Wed"]?.swaps.first)
        #expect(wedSwap.session.title == "Easy run + strides" && wedSwap.session.status == .done && !wedSwap.allowed)
        #expect(days["Sun"]?.swaps.first?.allowed == true)
        #expect(days["Tue"]?.events.first?.title == "Statistics lecture")
    }

    @Test func `decodes a move and a swap`() throws {
        let moved: TrainingMoveResult = try decode(Self.move)
        #expect(moved.session.date == Day("2026-12-12") && moved.session.plannedDate == Day("2026-12-10"))
        #expect(moved.session.moved)
        #expect(TrainingFormat.movedFrom(moved.session) == "moved from Thu")
        #expect(moved.warnings.map(\.code) == ["legs_before"])
        #expect(TrainingFormat.moveMessage(moved.session.title, to: moved.session.date, warnings: moved.warnings)
                == "Full body moved to Sat 12 Dec. Legs the day before the long run.")
        let swapped: TrainingSwapResult = try decode(Self.swap)
        #expect(swapped.sessions.map(\.title) == ["Full body", "Long run"])
        #expect(swapped.sessions[0].date == Day("2026-12-13") && swapped.sessions[1].date == Day("2026-12-12"))
    }

    @Test func `a 409 carries the API's message`() {
        #expect(throws: APIError.server(code: "run_logged", message: "A run is logged for this session; delete the run to reopen it.", status: 409)) {
            let _: TrainingSession = try API.unwrap(Data(Self.runLogged409.utf8), status: 409, decoder: API.makeDecoder())
        }
    }

    @Test func `habit days carry the plan's sessions; older answers still decode`() throws {
        let grid: WeekGrid = try decode(Self.trackersWeek)
        let running = try #require(grid.trackers.first { $0.name == "Running" })
        #expect(running.trainingPlan?.name == "Project Locked In")
        #expect(running.trainingPlan?.raceDate == Day("2027-02-28"))
        let wedDay = try #require(Day("2026-12-09"))
        let thuDay = try #require(Day("2026-12-10"))
        let wed = try #require(running.cell(on: wedDay))
        #expect(wed.sessions?.first?.kind == .run)
        #expect(wed.runSession?.title == "Easy run + strides")
        #expect(TrainingFormat.habitLine(wed.sessions ?? []) == "Easy run + strides · 5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between")
        #expect(running.cell(on: thuDay)?.sessions == [])
        let gym = try #require(grid.trackers.first { $0.name == "Gym" })
        #expect(gym.days[0].sessions?.first?.title == "Push" && gym.days[0].runSession == nil)
        // A habit outside any plan has neither field, as every answer from before Locked In.
        let read = try #require(grid.trackers.first { $0.name == "Read 20 pages" })
        #expect(read.trainingPlan == nil && read.days.allSatisfy { $0.sessions == nil })
        let old: WeekGrid = try decode(HabitDecodingTests.week)
        #expect(old.trackers.allSatisfy { $0.trainingPlan == nil && $0.days.allSatisfy { $0.sessions == nil } })
    }
}

struct TrainingFormatTests {
    @Test func `times and paces`() {
        #expect(TrainingFormat.duration(6600) == "1:50:00")
        #expect(TrainingFormat.duration(1520) == "25:20")
        #expect(TrainingFormat.duration(65) == "1:05")
        #expect(TrainingFormat.pace(313) == "5:13 /km")
        #expect(TrainingFormat.pace(nil) == "-")
        #expect(TrainingFormat.versusGoal(-65) == "1:05 faster than goal")
        #expect(TrainingFormat.versusGoal(0) == "Right on goal")
    }

    @Test(arguments: [
        ("25", 1500), ("25:30", 1530), ("1:52:10", 6730), ("25.30", 1530), ("25,30", 1530), (" 36:30 ", 2190),
    ])
    func `reads a typed time`(text: String, seconds: Int) {
        #expect(TrainingFormat.seconds(fromDuration: text) == seconds)
    }

    @Test(arguments: ["", "abc", "25:75", "1:60:00", "0", "1:2:3:4", "25:", ":30"])
    func `refuses a time that is not one`(text: String) {
        #expect(TrainingFormat.seconds(fromDuration: text) == nil)
    }

    @Test func `reads a typed distance with a point or a comma`() {
        #expect(TrainingFormat.metres(fromKm: "5,2") == 5200)
        #expect(TrainingFormat.metres(fromKm: "5.2") == 5200)
        #expect(TrainingFormat.metres(fromKm: "21.0975") == 21098)
        #expect(TrainingFormat.metres(fromKm: "0") == nil)
        #expect(TrainingFormat.metres(fromKm: "") == nil)
        #expect(TrainingFormat.metres(fromKm: "x") == nil)
    }

    @Test func `distances follow the region`() {
        #expect(TrainingFormat.km(5200, locale: Locale(identifier: "en_GB")) == "5.2 km")
        #expect(TrainingFormat.km(5200, locale: Locale(identifier: "nl_NL")) == "5,2 km")
        #expect(TrainingFormat.km(5000, locale: Locale(identifier: "nl_NL")) == "5 km")
        #expect(TrainingFormat.km(nil) == "-")
    }

    @Test func `week ranges and the habit line`() throws {
        let december = try #require(Day("2026-12-07"))
        let newYear = try #require(Day("2026-12-28"))
        #expect(TrainingFormat.weekRange(december) == "7 to 13 Dec")
        #expect(TrainingFormat.weekRange(newYear) == "28 Dec to 3 Jan")
        let long = HabitDaySession(id: "a", kind: .run, category: "long", title: "Long run", detail: "6 km easy, conversational.")
        let gymRun = HabitDaySession(id: "b", kind: .run, category: "gym_run", title: "Run to the gym", detail: nil)
        #expect(TrainingFormat.habitLine([long]) == "Long run · 6 km easy, conversational")
        #expect(TrainingFormat.habitLine([gymRun]) == "Run to the gym")
        #expect(TrainingFormat.habitLine([long, gymRun]) == "Long run + Run to the gym")
        #expect(TrainingFormat.habitLine([]) == nil)
    }
}
