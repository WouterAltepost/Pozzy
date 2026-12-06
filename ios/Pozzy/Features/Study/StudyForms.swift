import SwiftUI

/// Shared sheet chrome: Cancel and Save, a failure shown inside the form (a toast would sit
/// behind the sheet), and the sheet stays open until the save succeeds.
private struct StudyFormChrome: ViewModifier {
    let title: String
    let canSave: Bool
    @Binding var busy: Bool
    @Binding var error: String?
    let save: () async throws -> Void

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        NavigationStack {
            Form {
                content
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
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
                    Button("Save", role: .confirm) { run() }
                        .disabled(!canSave || busy)
                }
            }
            .disabled(busy)
        }
    }

    private func run() {
        busy = true
        error = nil
        Task {
            do {
                try await save()
                busy = false
                dismiss()
            } catch is CancellationError {
                busy = false
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }
}

private extension View {
    func studyForm(_ title: String, canSave: Bool, busy: Binding<Bool>, error: Binding<String?>, save: @escaping () async throws -> Void) -> some View {
        modifier(StudyFormChrome(title: title, canSave: canSave, busy: busy, error: error, save: save))
    }
}

/// A date-only or date and time picker that reads and writes Amsterdam time, whatever zone the
/// phone is in.
private struct StudyAmsterdamDatePicker: View {
    let title: String
    @Binding var date: Date
    var components: DatePickerComponents = .date

    var body: some View {
        DatePicker(title, selection: $date, displayedComponents: components)
            .environment(\.timeZone, Calendar.pozzy.timeZone)
    }
}

// MARK: - Deadline

struct StudyDeadlineForm: View {
    let store: StudyStore
    let initial: StudyDeadline?
    let presetCourseID: String?
    let onSaved: (String) -> Void

    @State private var title = ""
    @State private var courseID = ""
    @State private var type: StudyDeadlineType = .assignment
    @State private var due = Date()
    @State private var busy = false
    @State private var error: String?
    @State private var filled = false
    @FocusState private var titleFocused: Bool

    private struct Choice: Identifiable {
        let id: String
        let label: String
    }

    /// Open courses, plus the deadline's own course when it is finished and not in the list.
    private var choices: [Choice] {
        var list = store.courses
            .filter { $0.status.isOpen || $0.id == initial?.courseId || $0.id == presetCourseID }
            .map { Choice(id: $0.id, label: $0.name) }
        if let initial, !list.contains(where: { $0.id == initial.courseId }) {
            list.append(Choice(id: initial.courseId, label: initial.courseName ?? initial.courseLabel))
        }
        return list
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && !courseID.isEmpty
    }

    var body: some View {
        Group {
            Section {
                TextField("Title", text: $title)
                    .focused($titleFocused)
                    .submitLabel(.done)
            }
            Section {
                if choices.isEmpty {
                    Text("Add a course first.")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Course", selection: $courseID) {
                        if courseID.isEmpty {
                            Text("Choose").tag("")
                        }
                        ForEach(choices) { choice in
                            Text(choice.label).tag(choice.id)
                        }
                    }
                }
                Picker("Type", selection: $type) {
                    ForEach(StudyDeadlineType.allCases) { type in
                        Text(type.label).tag(type)
                    }
                }
            }
            Section {
                StudyAmsterdamDatePicker(title: "Due", date: $due, components: [.date, .hourAndMinute])
            } footer: {
                if initial == nil {
                    Text("Pozzy also adds a task for it in Tasks, due the same day.")
                }
            }
        }
        .studyForm(initial == nil ? "New deadline" : "Edit deadline", canSave: canSave, busy: $busy, error: $error) {
            let body = StudyDeadlineBody(courseId: courseID, title: title.trimmingCharacters(in: .whitespaces), dueAt: due, type: type)
            if let initial {
                try await store.updateDeadline(id: initial.id, body)
                onSaved("Saved \(body.title)")
            } else {
                try await store.createDeadline(body)
                onSaved("Added \(body.title)")
            }
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        if let initial {
            title = initial.title
            courseID = initial.courseId
            type = initial.type
            due = initial.dueAt
        } else {
            let open = store.courses.filter(\.status.isOpen)
            courseID = presetCourseID ?? (open.count == 1 ? open[0].id : "")
            // Tomorrow at 23:59, the web app's default time.
            let tomorrow = Day.today().adding(days: 1).date
            due = Calendar.pozzy.date(bySettingHour: 23, minute: 59, second: 0, of: tomorrow) ?? tomorrow
            titleFocused = true
        }
    }
}

// MARK: - Course

struct StudyCourseForm: View {
    let store: StudyStore
    let initial: StudyCourse?
    let onSaved: (String) -> Void

    @State private var name = ""
    @State private var code = ""
    @State private var period = ""
    @State private var ects: Double?
    @State private var status: StudyCourseStatus = .active
    @State private var busy = false
    @State private var error: String?
    @State private var filled = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        Group {
            Section {
                TextField("Course name", text: $name)
                    .focused($nameFocused)
                LabeledContent("Code") {
                    TextField("Optional", text: $code)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                LabeledContent("Period") {
                    TextField("Optional", text: $period)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("ECTS") {
                    TextField("Optional", value: $ects, format: .number)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.decimalPad)
                }
            }
            Section {
                Picker("Status", selection: $status) {
                    ForEach(StudyCourseStatus.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
            } footer: {
                Text("Passed, failed and dropped courses are hidden unless the filter shows finished courses.")
            }
        }
        .studyForm(initial == nil ? "New course" : "Edit course", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, busy: $busy, error: $error) {
            let body = StudyCourseBody(
                name: name.trimmingCharacters(in: .whitespaces),
                code: StudyFormat.clean(code),
                period: StudyFormat.clean(period),
                ects: ects,
                status: status
            )
            if let initial {
                try await store.updateCourse(id: initial.id, body)
                onSaved("Saved \(body.name)")
            } else {
                try await store.createCourse(body)
                onSaved("Added \(body.name)")
            }
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        if let initial {
            name = initial.name
            code = initial.code ?? ""
            period = initial.period ?? ""
            ects = initial.ects
            status = initial.status
        } else {
            nameFocused = true
        }
    }
}

// MARK: - Application

struct StudyApplicationForm: View {
    let store: StudyStore
    let initial: StudyApplication?
    let onSaved: (String) -> Void

    @State private var company = ""
    @State private var role = ""
    @State private var link = ""
    @State private var status: StudyApplicationStatus = .found
    @State private var hasAppliedAt = false
    @State private var appliedAt = Day.today().date
    @State private var nextStep = ""
    @State private var hasNextStepDate = false
    @State private var nextStepDate = Day.today().adding(days: 7).date
    @State private var notes = ""
    @State private var busy = false
    @State private var error: String?
    @State private var filled = false
    @FocusState private var companyFocused: Bool

    var body: some View {
        Group {
            Section {
                TextField("Company", text: $company)
                    .focused($companyFocused)
                TextField("Role", text: $role)
                TextField("Link", text: $link)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Section {
                Picker("Status", selection: $status) {
                    ForEach(StudyApplicationStatus.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
                Toggle("Applied on", isOn: $hasAppliedAt.animation())
                if hasAppliedAt {
                    StudyAmsterdamDatePicker(title: "Date", date: $appliedAt)
                }
            } footer: {
                Text("Moving to applied, interview or offer fills in today when no date is set.")
            }
            Section("Next step") {
                TextField("Phone screen, case interview", text: $nextStep)
                    .accessibilityLabel("Next step")
                Toggle("Date", isOn: $hasNextStepDate.animation())
                if hasNextStepDate {
                    StudyAmsterdamDatePicker(title: "On", date: $nextStepDate)
                }
            }
            Section("Notes") {
                TextField("Optional", text: $notes, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityLabel("Notes")
            }
        }
        .studyForm(initial == nil ? "New application" : "Edit application", canSave: !company.trimmingCharacters(in: .whitespaces).isEmpty, busy: $busy, error: $error) {
            let body = StudyApplicationBody(
                company: company.trimmingCharacters(in: .whitespaces),
                role: StudyFormat.clean(role),
                link: StudyFormat.clean(link),
                status: status,
                appliedAt: hasAppliedAt ? Day(appliedAt) : nil,
                nextStep: StudyFormat.clean(nextStep),
                nextStepDate: hasNextStepDate ? Day(nextStepDate) : nil,
                notes: StudyFormat.clean(notes)
            )
            if let initial {
                try await store.updateApplication(id: initial.id, body)
                onSaved("Saved \(body.company)")
            } else {
                try await store.createApplication(body)
                onSaved("Added \(body.company)")
            }
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let initial else {
            companyFocused = true
            return
        }
        company = initial.company
        role = initial.role ?? ""
        link = initial.link ?? ""
        status = initial.status
        if let day = initial.appliedAt {
            hasAppliedAt = true
            appliedAt = day.date
        }
        nextStep = initial.nextStep ?? ""
        if let day = initial.nextStepDate {
            hasNextStepDate = true
            nextStepDate = day.date
        }
        notes = initial.notes ?? ""
    }
}
