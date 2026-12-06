import SwiftUI

/// New or edit one single event, laid out as Calendar's editor: title and location, all-day,
/// starts and ends, the calendar, notes. Times are picked in Amsterdam time. An all-day event is
/// edited with its last day included and sent with the exclusive end the API expects. A failed
/// save keeps the sheet open with the reason on top.
struct AgendaEventForm: View {
    let event: AgendaEvent?
    let calendars: [AgendaCalendar]
    let calendarName: String?
    /// Why saving cannot work right now (no calendar connected), shown on top; Save is off.
    let blockedReason: String?
    /// Returns nil when saved, otherwise the message to show.
    let onSave: (AgendaEventBody) async -> String?
    let onDelete: (() async -> String?)?

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var location: String
    @State private var notes: String
    @State private var allDay: Bool
    @State private var start: Date
    /// Timed: the end moment. All-day: midnight of the last day, included.
    @State private var end: Date
    @State private var calendarUrl: String
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    private static let pickerLocale = Locale(identifier: "en_GB")

    init(
        event: AgendaEvent?,
        day: Day,
        today: Day,
        calendars: [AgendaCalendar],
        defaultCalendarUrl: String?,
        calendarName: String?,
        blockedReason: String?,
        onSave: @escaping (AgendaEventBody) async -> String?,
        onDelete: (() async -> String?)?
    ) {
        self.event = event
        self.calendars = calendars
        self.calendarName = calendarName
        self.blockedReason = blockedReason
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: event?.title ?? "")
        _location = State(initialValue: event?.location ?? "")
        _notes = State(initialValue: event?.description ?? "")
        _allDay = State(initialValue: event?.allDay ?? false)
        _calendarUrl = State(initialValue: defaultCalendarUrl ?? calendars.first?.url ?? "")
        if let event {
            _start = State(initialValue: event.start)
            if event.allDay {
                let last = max(Day(event.end.addingTimeInterval(-1)), Day(event.start))
                _end = State(initialValue: AgendaFormat.dayStart(last))
            } else {
                _end = State(initialValue: event.end)
            }
        } else {
            let first = AgendaEventForm.defaultStart(on: day, today: today)
            _start = State(initialValue: first)
            _end = State(initialValue: first.addingTimeInterval(3600))
        }
    }

    private var isEdit: Bool { event != nil }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var timesValid: Bool {
        allDay ? Day(end) >= Day(start) : end > start
    }

    private var canSave: Bool {
        !trimmedTitle.isEmpty && timesValid && blockedReason == nil && !busy
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = blockedReason ?? errorText {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(blockedReason == nil ? Color.red : Color.orange)
                    }
                }

                Section {
                    TextField("Title", text: $title)
                        .focused($titleFocused)
                        .submitLabel(.next)
                    TextField("Location", text: $location)
                }

                Section {
                    Toggle("All-day", isOn: allDayBinding)
                    DatePicker("Starts", selection: startBinding, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                    DatePicker("Ends", selection: $end, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                        .foregroundStyle(timesValid ? Color.primary : Color.red)
                } footer: {
                    if !timesValid {
                        Text("The end is before the start.").foregroundStyle(.red)
                    } else if let event, event.taskId != nil {
                        Text("Linked to a scheduled task. Moving the event moves the task too.")
                    }
                }
                .environment(\.timeZone, Calendar.pozzy.timeZone)
                .environment(\.calendar, Calendar.pozzy)
                .environment(\.locale, Self.pickerLocale)

                if isEdit, let calendarName {
                    Section {
                        LabeledContent("Calendar", value: calendarName)
                    }
                } else if !isEdit && calendars.count > 1 {
                    Section {
                        Picker("Calendar", selection: $calendarUrl) {
                            ForEach(calendars, id: \.url) { calendar in
                                Text(calendar.name).tag(calendar.url)
                            }
                        }
                    }
                }

                Section {
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                if onDelete != nil {
                    Section {
                        Button("Delete Event", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(isEdit ? "Edit Event" : "New Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEdit ? "Save" : "Add", role: .confirm) { save() }
                        .disabled(!canSave)
                }
            }
            .disabled(busy)
            .confirmationDialog("Delete this event?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Event", role: .destructive) { delete() }
            } message: {
                Text("It is removed from iCloud as well.")
            }
        }
        .onAppear { if !isEdit { titleFocused = true } }
        .interactiveDismissDisabled(busy)
    }

    // MARK: - Bindings

    /// Moving the start keeps the length, as Calendar does.
    private var startBinding: Binding<Date> {
        Binding(
            get: { start },
            set: { new in
                if allDay {
                    let days = Day(start).days(until: Day(new))
                    end = Calendar.pozzy.date(byAdding: .day, value: days, to: end) ?? end
                } else {
                    end = end.addingTimeInterval(new.timeIntervalSince(start))
                }
                start = new
            }
        )
    }

    private var allDayBinding: Binding<Bool> {
        Binding(
            get: { allDay },
            set: { on in
                guard on != allDay else { return }
                if on {
                    let first = Day(start)
                    let last = max(Day(end.addingTimeInterval(-1)), first)
                    start = AgendaFormat.dayStart(first)
                    end = AgendaFormat.dayStart(last)
                } else {
                    let first = Day(start)
                    start = Calendar.pozzy.date(bySettingHour: 9, minute: 0, second: 0, of: first.date) ?? start
                    end = start.addingTimeInterval(3600)
                }
                allDay = on
            }
        )
    }

    // MARK: - Actions

    private func makeBody() -> AgendaEventBody {
        let location = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        var body = AgendaEventBody(
            title: trimmedTitle,
            start: start,
            end: end,
            allDay: allDay,
            location: location.isEmpty ? nil : location,
            description: notes.isEmpty ? nil : notes,
            calendarUrl: isEdit || calendarUrl.isEmpty ? nil : calendarUrl
        )
        if allDay {
            let first = Day(start)
            let last = max(Day(end), first)
            body.start = AgendaFormat.dayStart(first)
            body.end = AgendaFormat.dayStart(last.adding(days: 1))
        }
        return body
    }

    private func save() {
        guard canSave else { return }
        let payload = makeBody()
        busy = true
        errorText = nil
        Task {
            let failure = await onSave(payload)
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

    /// The next full hour today, 09:00 on another day.
    static func defaultStart(on day: Day, today: Day, now: Date = .now) -> Date {
        let calendar = Calendar.pozzy
        if day == today {
            let hour = calendar.component(.hour, from: now)
            if hour < 23, let next = calendar.date(bySettingHour: hour + 1, minute: 0, second: 0, of: now) {
                return next
            }
        }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day.date) ?? day.date
    }
}
