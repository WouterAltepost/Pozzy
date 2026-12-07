import SwiftUI

/// Create or edit a habit: name and icon, what kind of check-in it takes, when it is due, its
/// goal, area and an optional reminder time. Week habits (counts, or a goal per week) are judged
/// on the week total, so they have no day schedule.
struct HabitEditorSheet: View {
    /// The habit being edited, or nil for a new one.
    let habit: Habit?
    let onSave: (HabitBody) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AreasStore.self) private var areas

    @State private var name = ""
    @State private var icon = "check"
    @State private var type: HabitType = .dailyBool
    @State private var target: Double?
    @State private var period: TargetPeriod = .day
    @State private var unit = ""
    @State private var schedule: HabitSchedule = .daily
    @State private var days = 0b0011111
    @State private var everyN = 2
    @State private var areaID: String?
    @State private var hasReminder = false
    @State private var reminder = Calendar.current.date(from: DateComponents(hour: 8, minute: 0)) ?? .now
    @State private var active = true
    @State private var askInReview = false
    @State private var busy = false
    @State private var error: String?

    private var daySchedule: Bool {
        type == .dailyBool || ((type == .numeric || type == .duration) && period == .day)
    }

    private var canSave: Bool {
        !busy && !name.trimmingCharacters(in: .whitespaces).isEmpty && !(daySchedule && schedule == .weekdays && days == 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Creatine, gym, read 20 pages"))
                        .textInputAutocapitalization(.sentences)
                        .accessibilityLabel("Name")
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                        ForEach(HabitFormat.iconOrder, id: \.self) { key in
                            Button { icon = key } label: {
                                Image(systemName: HabitFormat.symbols[key] ?? "checkmark.circle")
                                    .font(.system(size: 17))
                                    .frame(width: 34, height: 34)
                                    .background(icon == key ? Color.accentColor.opacity(0.18) : Color.clear, in: .rect(cornerRadius: 8))
                                    .foregroundStyle(icon == key ? Color.accentColor : .primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(key)
                            .accessibilityAddTraits(icon == key ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Picker("Check-in", selection: $type) {
                        Text("Yes/no").tag(HabitType.dailyBool)
                        Text("Per week").tag(HabitType.weeklyCount)
                        Text("Number").tag(HabitType.numeric)
                        Text("Minutes").tag(HabitType.duration)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Check-in")
                }

                if type != .dailyBool {
                    Section("Goal") {
                        HStack {
                            Text(type == .weeklyCount ? "Times per week" : "Goal")
                            Spacer()
                            TextField(type == .weeklyCount ? "3" : "Optional", value: $target, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 120)
                        }
                        if type == .numeric {
                            HStack {
                                Text("Unit")
                                Spacer()
                                TextField("kg, pages, glasses", text: $unit)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 180)
                            }
                        }
                        if type != .weeklyCount {
                            Picker("Goal counts", selection: $period) {
                                Text("Per day").tag(TargetPeriod.day)
                                Text("Per week").tag(TargetPeriod.week)
                            }
                        }
                    }
                }

                if daySchedule {
                    Section {
                        Picker("Repeats", selection: $schedule) {
                            Text("Every day").tag(HabitSchedule.daily)
                            Text("Set days").tag(HabitSchedule.weekdays)
                            Text("Every N days").tag(HabitSchedule.everyNDays)
                        }
                        if schedule == .weekdays {
                            HStack(spacing: 6) {
                                ForEach(0..<7, id: \.self) { index in
                                    let on = (days >> index) & 1 == 1
                                    Button { days ^= 1 << index } label: {
                                        Text(HabitFormat.weekdayLetters[index])
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity, minHeight: 36)
                                            .background(on ? Color.accentColor : Color.secondary.opacity(0.12), in: .circle)
                                            .foregroundStyle(on ? Color.white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(HabitFormat.weekdays[index])
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                        }
                        if schedule == .everyNDays {
                            Stepper("Every \(everyN) days", value: $everyN, in: 2...60)
                        }
                    } header: {
                        Text("Due")
                    } footer: {
                        Text(schedule == .everyNDays
                             ? "Counted from the last time you did it. Days it is not due never break the streak."
                             : "Days it is not due never break the streak.")
                    }
                }

                Section {
                    Picker("Area", selection: $areaID) {
                        Text("None").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(Optional(area.id))
                        }
                    }
                    Toggle("Reminder", isOn: $hasReminder)
                    if hasReminder {
                        DatePicker("Time", selection: $reminder, displayedComponents: .hourAndMinute)
                    }
                    if habit != nil {
                        Toggle("Active", isOn: $active)
                    }
                } footer: {
                    if hasReminder {
                        Text("Reminders reach this iPhone in a later build; the web app's push reminders keep working.")
                    }
                }

                Section {
                    Toggle("Ask in weekly check-in", isOn: $askInReview)
                } footer: {
                    Text("Each Sunday the check-in asks what got in the way of this habit, or what helped.")
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(habit == nil ? "New habit" : "Edit habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm, action: save)
                        .disabled(!canSave)
                }
            }
            .onChange(of: type) { _, newType in
                if newType == .weeklyCount {
                    period = .week
                    if target == nil { target = 3 }
                }
                if newType == .dailyBool { period = .day }
            }
            .onAppear(perform: fill)
            .disabled(busy)
        }
    }

    private func fill() {
        guard let habit else { return }
        name = habit.name
        icon = habit.icon ?? "check"
        type = habit.type
        target = habit.targetValue
        period = habit.targetPeriod
        unit = habit.unit ?? ""
        schedule = habit.schedule
        days = habit.scheduleDays ?? 0b0011111
        everyN = habit.scheduleN ?? 2
        areaID = habit.areaId
        active = habit.active
        askInReview = habit.askInReview
        if let time = habit.reminderTime {
            let parts = time.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2, let date = Calendar.current.date(from: DateComponents(hour: parts[0], minute: parts[1])) {
                hasReminder = true
                reminder = date
            }
        }
    }

    /// The picker edits a wall-clock time in the phone's calendar; the API stores "HH:MM".
    private func wallClock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private func save() {
        var body = HabitBody(
            name: name.trimmingCharacters(in: .whitespaces),
            icon: icon,
            type: type,
            areaId: areaID,
            targetValue: type == .dailyBool ? nil : target,
            targetPeriod: type == .weeklyCount ? .week : (type == .dailyBool ? .day : period),
            unit: type == .numeric ? (unit.isEmpty ? nil : unit) : (type == .duration ? "min" : nil),
            reminderTime: hasReminder ? wallClock(reminder) : nil,
            schedule: daySchedule ? schedule : .daily,
            active: habit == nil ? nil : active,
            askInReview: askInReview
        )
        if body.schedule == .weekdays { body.scheduleDays = days }
        if body.schedule == .everyNDays { body.scheduleN = max(2, everyN) }
        busy = true
        error = nil
        Task {
            do {
                try await onSave(body)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
