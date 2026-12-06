import SwiftUI

/// Study: deadlines, courses and internship applications, as the web app's phone layout has
/// them. One + adds any of the three; the filter menu shows done deadlines and finished courses.
struct StudyRootView: View {
    var body: some View {
        StoreHost(StudyStore.init) { store in
            StudyScreen(store: store)
        }
    }
}

struct StudyScreen: View {
    let store: StudyStore

    @State private var sheet: StudySheet?
    @State private var deletion: StudyDeletion?
    @State private var toast: ToastMessage?
    @State private var appStatus: StudyApplicationStatus = .found
    @State private var tap = 0

    var body: some View {
        content
            .navigationTitle("Study")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbar }
            .navigationDestination(for: StudyRoute.self) { route in
                switch route {
                case .deadline(let id): StudyDeadlineDetailView(store: store, id: id, rootToast: $toast)
                case .course(let id): StudyCourseDetailView(store: store, id: id, rootToast: $toast)
                case .application(let id): StudyApplicationDetailView(store: store, id: id, rootToast: $toast)
                }
            }
            .sheet(item: $sheet) { sheet in
                sheet.form(store: store) { message in saved(message, sheet: sheet) }
            }
            .confirmationDialog(deletion?.title ?? "", isPresented: deletionShown, titleVisibility: .visible, presenting: deletion) { item in
                Button(item.buttonLabel, role: .destructive) {
                    tap += 1
                    StudyActions.delete(item, store: store, toast: $toast)
                }
            } message: { item in
                Text(item.message)
            }
            .toast($toast)
            .sensoryFeedback(.impact(weight: .light), trigger: tap)
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onChange(of: store.applications.count, initial: true) {
                // The status filter opens on the first status that has applications, as on the web.
                if store.applications(in: appStatus).isEmpty,
                   let first = StudyApplicationStatus.allCases.first(where: { !store.applications(in: $0).isEmpty }) {
                    appStatus = first
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            if store.isEmpty && !store.showFinishedCourses && !store.showDoneDeadlines {
                emptyState
            } else {
                list
            }
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load Study", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Nothing in Study yet", systemImage: "graduationcap")
        } description: {
            Text("Add a course, then its deadlines. Each deadline gets a task in Tasks. Internship applications have their own list.")
        } actions: {
            Button("New course") { sheet = .newCourse }
                .buttonStyle(.borderedProminent)
            Button("New application") { sheet = .newApplication }
        }
        .refreshable { await store.load() }
    }

    private var list: some View {
        List {
            // The web app's line under the large title. A navigation subtitle would pull the
            // title inline, so it is a plain row instead.
            Section {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            }
            .listSectionSpacing(.compact)
            deadlinesSection
            coursesSection
            applicationsSection
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
        .animation(.default, value: store.visibleDeadlines)
        .animation(.default, value: store.applications(in: appStatus))
    }

    // MARK: - Sections

    private var deadlinesSection: some View {
        Section {
            if store.visibleDeadlines.isEmpty {
                Text(store.showDoneDeadlines ? "No deadlines" : "No open deadlines")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.visibleDeadlines) { deadline in
                StudyDeadlineRow(deadline: deadline, today: store.today) { toggle(deadline) }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { toggle(deadline) } label: {
                            Label(deadline.done ? "Not done" : "Done", systemImage: deadline.done ? "arrow.uturn.backward" : "checkmark")
                        }
                        .tint(deadline.done ? .gray : .green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deletion = .deadline(deadline) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button { sheet = .editDeadline(deadline) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                    .contextMenu {
                        Button { toggle(deadline) } label: {
                            Label(deadline.done ? "Mark not done" : "Mark done", systemImage: deadline.done ? "circle" : "checkmark.circle")
                        }
                        Button { sheet = .editDeadline(deadline) } label: { Label("Edit", systemImage: "pencil") }
                        Button(role: .destructive) { deletion = .deadline(deadline) } label: { Label("Delete", systemImage: "trash") }
                    }
            }
        } header: {
            Text("Deadlines")
        } footer: {
            if store.courses.isEmpty {
                Text("Deadlines belong to a course: add a course first.")
            }
        }
    }

    private var coursesSection: some View {
        Section {
            if store.visibleCourses.isEmpty {
                Text(store.showFinishedCourses ? "No courses yet" : "No active courses")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.visibleCourses) { course in
                StudyCourseRow(course: course)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deletion = .course(course) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button { sheet = .editCourse(course) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                    .contextMenu {
                        Button { sheet = .newDeadline(courseID: course.id) } label: {
                            Label("Add deadline", systemImage: "calendar.badge.plus")
                        }
                        Button { sheet = .editCourse(course) } label: { Label("Edit", systemImage: "pencil") }
                        Menu {
                            ForEach(StudyCourseStatus.allCases.filter { $0 != course.status }) { status in
                                Button(status.label) {
                                    tap += 1
                                    StudyActions.setStatus(course, to: status, store: store, toast: $toast)
                                }
                            }
                        } label: {
                            Label("Status: \(course.status.label)", systemImage: "flag")
                        }
                        Button(role: .destructive) { deletion = .course(course) } label: { Label("Delete", systemImage: "trash") }
                    }
            }
        } header: {
            Text("Courses")
        } footer: {
            if store.courses.isEmpty {
                Text("Add a course with + to attach deadlines to it.")
            }
        }
    }

    private var applicationsSection: some View {
        Section {
            Picker("Status", selection: $appStatus) {
                ForEach(StudyApplicationStatus.allCases) { status in
                    Text(status.label).tag(status)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))

            let shown = store.applications(in: appStatus)
            if shown.isEmpty {
                Text(store.applications.isEmpty ? "No applications yet" : "Nothing in \(appStatus.rawValue)")
                    .foregroundStyle(.secondary)
            }
            ForEach(shown) { row in
                StudyApplicationRow(row: row, today: store.today)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        if let next = row.status.studyNext {
                            Button {
                                tap += 1
                                StudyActions.move(row, to: next, store: store, toast: $toast)
                            } label: {
                                Label(next.label, systemImage: "arrow.right")
                            }
                            .accessibilityLabel("Move to \(next.label)")
                            .tint(.blue)
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deletion = .application(row) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button { sheet = .editApplication(row) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                    .contextMenu {
                        Button { sheet = .editApplication(row) } label: { Label("Edit", systemImage: "pencil") }
                        Menu {
                            ForEach(StudyApplicationStatus.allCases.filter { $0 != row.status }) { status in
                                Button(status.label) {
                                    tap += 1
                                    StudyActions.move(row, to: status, store: store, toast: $toast)
                                }
                            }
                        } label: {
                            Label("Move to", systemImage: "arrow.right.circle")
                        }
                        if let link = row.link, let url = URL(string: link), url.scheme != nil {
                            Link(destination: url) { Label("Open link", systemImage: "safari") }
                        }
                        Button(role: .destructive) { deletion = .application(row) } label: { Label("Delete", systemImage: "trash") }
                    }
            }
        } header: {
            Text("Internship applications")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle("Show done deadlines", isOn: Binding(
                    get: { store.showDoneDeadlines },
                    set: { value in Task { await store.setShowDoneDeadlines(value) } }
                ))
                Toggle("Show finished courses", isOn: Binding(
                    get: { store.showFinishedCourses },
                    set: { value in Task { await store.setShowFinishedCourses(value) } }
                ))
            } label: {
                Label("Filter", systemImage: store.showDoneDeadlines || store.showFinishedCourses
                      ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { sheet = .newDeadline(courseID: nil) } label: {
                    Label {
                        Text("New deadline")
                        if store.courses.isEmpty { Text("Add a course first") }
                    } icon: {
                        Image(systemName: "calendar.badge.plus")
                    }
                }
                .disabled(store.courses.isEmpty)
                Button { sheet = .newCourse } label: { Label("New course", systemImage: "graduationcap") }
                Button { sheet = .newApplication } label: { Label("New application", systemImage: "briefcase") }
            } label: {
                Label("Add", systemImage: "plus")
            }
        }
    }

    // MARK: - Actions

    private var subtitle: String {
        guard store.hasLoaded else { return "" }
        let open = store.openDeadlineCount
        let apps = store.applications.count
        return "\(open) open deadline\(open == 1 ? "" : "s") · \(apps) application\(apps == 1 ? "" : "s")"
    }

    private var deletionShown: Binding<Bool> {
        Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })
    }

    private func toggle(_ deadline: StudyDeadline) {
        tap += 1
        StudyActions.toggleDone(deadline, store: store, toast: $toast)
    }

    private func saved(_ message: String, sheet: StudySheet) {
        toast = ToastMessage(text: message)
        // A new application shows up under its own status.
        if case .newApplication = sheet, let newest = store.applications.last {
            appStatus = newest.status
        }
    }
}
