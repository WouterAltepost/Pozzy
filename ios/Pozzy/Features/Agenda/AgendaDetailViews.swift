import SwiftUI

/// One event, as Calendar's event page: title, location, when, then calendar and notes. A single
/// event has Edit and Delete; an occurrence of a recurring event says why it is read-only.
struct AgendaEventDetailView: View {
    let store: AgendaStore
    let initial: AgendaEvent
    let onChanged: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var errorText: String?
    @State private var deletedInSheet = false

    /// The current copy from the store, so an edit shows at once; the first copy after a delete.
    private var event: AgendaEvent { store.event(id: initial.id) ?? initial }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let location = event.location, !location.isEmpty {
                        Text(location)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(AgendaFormat.whenLines(start: event.start, end: event.end, allDay: event.allDay), id: \.self) { line in
                            Text(line)
                        }
                    }
                    .font(.subheadline)
                    .padding(.top, 6)
                }
                .padding(.vertical, 4)
            }

            if let errorText {
                Section {
                    Label(errorText, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }

            if event.isRecurring {
                Section {
                    Label("Repeating event", systemImage: "repeat")
                } footer: {
                    Text("This is one occurrence of a repeating event. Pozzy cannot change or delete it; do that in Calendar on your iPhone and it syncs back here.")
                }
            } else if event.taskId != nil {
                Section {
                    Label("Linked to a scheduled task", systemImage: "checklist")
                } footer: {
                    Text("Moving this event moves the task too.")
                }
            }

            Section {
                LabeledContent("Calendar", value: store.account?.calendarName(event.calendarUrl) ?? "iCloud")
                if !event.allDay {
                    LabeledContent("Duration", value: AgendaFormat.duration(event.end.timeIntervalSince(event.start)))
                }
            }

            if let notes = event.description, !notes.isEmpty {
                Section("Notes") {
                    Text(notes)
                        .textSelection(.enabled)
                }
            }

            if !event.isRecurring {
                Section {
                    Button("Delete Event", role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity)
                        .disabled(busy)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Event")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !event.isRecurring {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { editing = true }
                }
            }
        }
        .confirmationDialog("Delete this event?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Event", role: .destructive) { delete() }
        } message: {
            Text("It is removed from iCloud as well.")
        }
        .sheet(isPresented: $editing, onDismiss: { if deletedInSheet { dismiss() } }) {
            AgendaEventForm(
                event: event,
                day: Day(event.start),
                today: store.today,
                calendars: store.account?.selectedCalendars ?? [],
                defaultCalendarUrl: nil,
                calendarName: store.account?.calendarName(event.calendarUrl),
                blockedReason: AgendaRootView.blockedReason(store),
                onSave: { body in
                    do {
                        let saved = try await store.update(event, with: body)
                        onChanged("Saved \u{201C}\(saved.title)\u{201D}")
                        return nil
                    } catch {
                        return AgendaFormat.message(for: error)
                    }
                },
                onDelete: {
                    do {
                        try await store.delete(event)
                        onChanged("Deleted \u{201C}\(event.title)\u{201D}")
                        deletedInSheet = true
                        return nil
                    } catch {
                        return AgendaFormat.message(for: error)
                    }
                }
            )
        }
    }

    private func delete() {
        busy = true
        errorText = nil
        let target = event
        Task {
            do {
                try await store.delete(target)
                onChanged("Deleted \u{201C}\(target.title)\u{201D}")
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = AgendaFormat.message(for: error)
            }
            busy = false
        }
    }
}

/// A scheduled task on the agenda: read-only here, its slot is changed in Tasks.
struct AgendaTaskDetailView: View {
    let task: AgendaScheduledTask
    @Environment(AreasStore.self) private var areas

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let area = areas.area(task.areaId) {
                        AreaLabel(name: area.name, color: areas.color(area.id))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(AgendaFormat.whenLines(start: task.scheduledStart, end: task.scheduledEnd, allDay: false), id: \.self) { line in
                            Text(line)
                        }
                    }
                    .font(.subheadline)
                    .padding(.top, 6)
                }
                .padding(.vertical, 4)
            }

            Section {
                Label("Scheduled task", systemImage: "checklist")
                if let minutes = task.estimatedMinutes {
                    LabeledContent("Estimate", value: AgendaFormat.duration(TimeInterval(minutes * 60)))
                }
                if let due = task.dueDate {
                    LabeledContent("Due", value: AgendaFormat.shortDay(due))
                }
            } footer: {
                Text("Planned in Pozzy and not on iCloud yet. Change or complete it in Tasks.")
            }

            if let notes = task.description, !notes.isEmpty {
                Section("Notes") {
                    Text(notes).textSelection(.enabled)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Task")
        .navigationBarTitleDisplayMode(.inline)
    }
}
