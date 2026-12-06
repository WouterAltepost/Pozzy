import SwiftUI

/// What the log sheet hands back on Save.
struct HoursDraft: Equatable {
    var date: Day
    var minutes: Int
    var areaId: String?
    var note: String
    var tags: String

    var logBody: HoursLogBody {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return HoursLogBody(date: date, minutes: minutes, areaId: areaId, tags: HoursFormat.tags(tags), note: note.isEmpty ? nil : note)
    }
}

/// Log time, edit a log, confirm a suggestion or a long timer: date, duration on two wheels as
/// in the Clock timer, area, note and tags. A failed save keeps the sheet open with the reason.
struct HoursLogSheet: View {
    let title: String
    let saveLabel: String
    /// A line on top saying where the entry comes from (a suggestion, the timer).
    let info: String?
    let onSave: (HoursDraft) async -> String?
    let onDelete: (() async -> String?)?

    @Environment(AreasStore.self) private var areas
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var hours: Int
    @State private var mins: Int
    @State private var areaId: String?
    @State private var note: String
    @State private var tags: String
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirmDelete = false

    init(
        title: String,
        saveLabel: String,
        draft: HoursDraft,
        info: String? = nil,
        onSave: @escaping (HoursDraft) async -> String?,
        onDelete: (() async -> String?)? = nil
    ) {
        self.title = title
        self.saveLabel = saveLabel
        self.info = info
        self.onSave = onSave
        self.onDelete = onDelete
        let minutes = min(24 * 60, max(0, draft.minutes))
        _date = State(initialValue: draft.date.date)
        _hours = State(initialValue: minutes / 60)
        _mins = State(initialValue: minutes % 60)
        _areaId = State(initialValue: draft.areaId)
        _note = State(initialValue: draft.note)
        _tags = State(initialValue: draft.tags)
    }

    private var totalMinutes: Int { hours * 60 + mins }
    private var durationValid: Bool { (1...(24 * 60)).contains(totalMinutes) }

    var body: some View {
        NavigationStack {
            Form {
                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                } else if let info {
                    Section {
                        Text(info)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                        .environment(\.timeZone, Calendar.pozzy.timeZone)
                        .environment(\.calendar, Calendar.pozzy)
                        .environment(\.locale, Locale(identifier: "en_GB"))
                    Picker("Area", selection: $areaId) {
                        Text("None").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(Optional(area.id))
                        }
                    }
                }

                Section {
                    HStack(spacing: 0) {
                        Picker("Hours", selection: $hours) {
                            ForEach(0...24, id: \.self) { value in
                                Text("\(value) h").tag(value)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                        Picker("Minutes", selection: $mins) {
                            ForEach(0..<60, id: \.self) { value in
                                Text("\(value) min").tag(value)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 140)
                } header: {
                    Text("Duration")
                } footer: {
                    if durationValid {
                        Text(HoursFormat.minutes(totalMinutes))
                    } else {
                        Text(totalMinutes == 0 ? "Pick at least one minute." : "At most 24 hours in one entry.")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    TextField("Note", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                    TextField("Tags, comma separated", text: $tags)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                if onDelete != nil {
                    Section {
                        Button("Delete Entry", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveLabel, role: .confirm) { save() }
                        .disabled(!durationValid || busy)
                }
            }
            .disabled(busy)
            .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Entry", role: .destructive) { delete() }
            } message: {
                Text(HoursFormat.minutes(totalMinutes) + (note.isEmpty ? "" : ", " + note))
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func save() {
        guard durationValid else { return }
        let draft = HoursDraft(date: Day(date), minutes: totalMinutes, areaId: areaId, note: note, tags: tags)
        busy = true
        errorText = nil
        Task {
            let failure = await onSave(draft)
            busy = false
            if let failure { errorText = failure } else { dismiss() }
        }
    }

    private func delete() {
        guard let onDelete else { return }
        busy = true
        errorText = nil
        Task {
            let failure = await onDelete()
            busy = false
            if let failure { errorText = failure } else { dismiss() }
        }
    }
}
