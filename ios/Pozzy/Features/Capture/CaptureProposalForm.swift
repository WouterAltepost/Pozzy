import SwiftUI

/// The proposal as form sections, like a new event in Calendar: the type as a segmented
/// control, then the fields that type takes. Lives inside a `Form` owned by the sheet.
struct CaptureProposalForm: View {
    @Binding var draft: CaptureDraft
    let proposal: CaptureProposal?

    @Environment(AreasStore.self) private var areas
    @Environment(HabitsStore.self) private var habits: HabitsStore?

    var body: some View {
        Section {
            Picker("Type", selection: Binding(get: { draft.kind }, set: { draft.switchKind(to: $0) })) {
                ForEach(CaptureKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } footer: {
            if let proposal, let reason = proposal.reason, !reason.isEmpty {
                Label {
                    Text("\(proposal.byClaude ? "Claude" : "Rules"): \(reason)")
                } icon: {
                    Image(systemName: proposal.byClaude ? "sparkles" : "text.magnifyingglass")
                }
                .font(.footnote)
            }
        }

        if draft.kind == .tracker {
            trackerFields
        } else {
            Section {
                TextField("Title", text: $draft.title)
                    .font(.body.weight(.medium))
                areaPicker
            }
            switch draft.kind {
            case .task: taskFields
            case .event: eventFields
            case .goal: goalFields
            case .note: noteFields
            case .tracker: EmptyView()
            }
        }

        if let problem = draft.problem {
            Section {
                Label(problem, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// "work" from Claude selects "Work" in the picker.
    private func normalizeArea() {
        guard let area = draft.area,
              let match = areas.areas.first(where: { $0.name.caseInsensitiveCompare(area) == .orderedSame }),
              match.name != area else { return }
        draft.area = match.name
    }

    // MARK: - Types

    @ViewBuilder
    private var taskFields: some View {
        Section {
            Toggle(isOn: $draft.hasDue.animation()) {
                Label("Due date", systemImage: "calendar")
            }
            if draft.hasDue {
                DatePicker("Date", selection: $draft.dueDate, displayedComponents: .date)
            }
            LabeledContent {
                HStack(spacing: 4) {
                    TextField("None", text: $draft.minutesText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                    if !draft.minutesText.isEmpty { Text("min").foregroundStyle(.secondary) }
                }
            } label: {
                Label("Estimate", systemImage: "hourglass")
            }
            Toggle(isOn: $draft.urgent) {
                Label("Urgent", systemImage: "exclamationmark.circle")
            }
            Toggle(isOn: $draft.important) {
                Label("Important", systemImage: "star")
            }
        }
        tagsSection
        Section {
            TextField("Notes", text: $draft.notes, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    @ViewBuilder
    private var eventFields: some View {
        Section {
            DatePicker("Starts", selection: $draft.start, displayedComponents: [.date, .hourAndMinute])
            Toggle("End time", isOn: $draft.hasEnd.animation())
            if draft.hasEnd {
                DatePicker("Ends", selection: $draft.end, in: draft.start..., displayedComponents: [.date, .hourAndMinute])
            }
        } footer: {
            Text("An event becomes a scheduled task in your calendar. Without an end it lasts an hour.")
        }
        Section {
            TextField("Notes", text: $draft.notes, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    @ViewBuilder
    private var goalFields: some View {
        Section {
            LabeledContent {
                TextField("None", text: $draft.targetText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            } label: {
                Label("Target", systemImage: "number")
            }
            Picker(selection: $draft.nextWeek) {
                Text("This week").tag(false)
                Text("Next week").tag(true)
            } label: {
                Label("Week", systemImage: "calendar")
            }
        } footer: {
            Text("A target turns the goal into a counter you step up during the week.")
        }
    }

    @ViewBuilder
    private var noteFields: some View {
        tagsSection
        Section {
            TextField("Body (Markdown)", text: $draft.noteBody, axis: .vertical)
                .lineLimit(4...12)
        }
    }

    @ViewBuilder
    private var trackerFields: some View {
        Section {
            LabeledContent {
                HStack(spacing: 8) {
                    TextField("Name", text: $draft.tracker)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                    if !habitNames.isEmpty {
                        Menu {
                            ForEach(habitNames, id: \.self) { name in
                                Button(name) { draft.tracker = name }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.footnote.weight(.semibold))
                        }
                        .accessibilityLabel("Pick a habit")
                    }
                }
            } label: {
                Label("Habit", systemImage: "flame")
            }
            DatePicker(selection: $draft.trackerDate, in: ...Date.now, displayedComponents: .date) {
                Label("Day", systemImage: "calendar")
            }
            LabeledContent {
                TextField("1", text: $draft.valueText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            } label: {
                Label("Value", systemImage: "plusminus")
            }
        } footer: {
            Text("Logs the value on that day. A yes or no habit counts 1 as done.")
        }
        Section {
            TextField("Note", text: $draft.trackerNote, axis: .vertical)
                .lineLimit(1...4)
        }
    }

    private var tagsSection: some View {
        Section {
            LabeledContent {
                TextField("None", text: $draft.tagsText)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } label: {
                Label("Tags", systemImage: "number")
            }
        }
    }

    private var areaPicker: some View {
        Picker(selection: $draft.area) {
            Text("None").tag(String?.none)
            ForEach(areas.areas) { area in
                Text(area.name).tag(Optional(area.name))
            }
            // Claude may name an area that is not in the list; keep it selectable.
            if let area = draft.area, !areas.areas.contains(where: { $0.name.caseInsensitiveCompare(area) == .orderedSame }) {
                Text(area).tag(Optional(area))
            }
        } label: {
            Label("Area", systemImage: "square.grid.2x2")
        }
        .onAppear(perform: normalizeArea)
        .onChange(of: areas.areas) { normalizeArea() }
    }

    private var habitNames: [String] {
        habits?.active.map(\.name) ?? []
    }
}
