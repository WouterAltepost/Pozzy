import SwiftUI

/// One email: the message first (sender, subject, badges, summary, the stored text), then the
/// actions and the classification as grouped rows, the way a Mail message leads into a Settings
/// style form. Classification pickers apply as soon as they change.
struct MailDetailView: View {
    private enum Work: Equatable { case handled, task, reclassify, classification }

    let store: MailStore

    @State private var email: MailMessage
    @State private var loadError: String?
    @State private var work: Work?
    @State private var toast: ToastMessage?
    @State private var hasDue = false
    @State private var due = Date()
    @State private var commitTrigger = 0
    @Environment(AreasStore.self) private var areas

    init(store: MailStore, initial: MailMessage) {
        self.store = store
        _email = State(initialValue: initial)
    }

    var body: some View {
        List {
            Section { message }

            Section {
                if let link = email.gmailLink {
                    Link(destination: link) {
                        HStack {
                            Text("Open in Gmail")
                            Spacer()
                            Image(systemName: "arrow.up.forward.app")
                        }
                    }
                }
                Toggle("Handled", isOn: handledBinding)
                    .disabled(work != nil)
                Button { reclassify() } label: {
                    HStack {
                        Text(work == .reclassify ? "Reclassifying…" : "Reclassify")
                        Spacer()
                        if work == .reclassify { ProgressView() }
                    }
                }
                .disabled(work != nil)
            }

            Section("Task") {
                if email.taskId != nil {
                    NavigationLink {
                        TasksRootView()
                    } label: {
                        Label("A task exists for this email", systemImage: "checkmark.circle.fill")
                    }
                } else {
                    Toggle("Due date", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Due", selection: $due, displayedComponents: .date)
                    }
                    Button { createTask() } label: {
                        HStack {
                            Text(work == .task ? "Creating…" : "Create task from email")
                            Spacer()
                            if work == .task { ProgressView() }
                        }
                    }
                    .disabled(work != nil)
                }
            }

            Section {
                Picker("Priority", selection: priorityBinding) {
                    Text("Automatic (\(MailFormat.priorityTitle(email.raw.priority)))").tag(Int?.none)
                    ForEach(MailPriority.allCases) { priority in
                        Text(priority.title).tag(Int?.some(priority.rawValue))
                    }
                }
                Picker("Category", selection: categoryBinding) {
                    Text("Automatic (\(MailFormat.categoryTitle(email.raw.category)))").tag(String?.none)
                    ForEach(MailCategory.allCases) { category in
                        Text(category.title).tag(String?.some(category.rawValue))
                    }
                }
                Picker("Area", selection: areaBinding) {
                    Text("Automatic (\(areas.area(email.raw.areaId)?.name ?? "None"))").tag(String?.none)
                    ForEach(areas.areas) { area in
                        Text(area.name).tag(String?.some(area.id))
                    }
                }
                if email.hasOverride {
                    Button("Clear overrides", role: .destructive) { clearOverrides() }
                        .disabled(work != nil)
                }
            } header: {
                Text("Classification")
            } footer: {
                Text("Overrides are kept when the email is classified again.")
            }
            .disabled(work == .classification)
        }
        .listStyle(.insetGrouped)
        .navigationTitle(email.account?.label ?? "Mail")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { setHandled(!email.handled) } label: {
                    Image(systemName: email.handled ? "checkmark.circle.fill" : "checkmark.circle")
                }
                .disabled(work != nil)
                .accessibilityLabel(email.handled ? "Mark unhandled" : "Mark handled")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .toast($toast)
        .sensoryFeedback(.success, trigger: commitTrigger)
    }

    // MARK: - Message

    private var message: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Text(MailFormat.initials(name: email.fromName, email: email.fromEmail))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(LinearGradient(colors: [Color(white: 0.66), Color(white: 0.53)], startPoint: .top, endPoint: .bottom)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(email.sender)
                            .font(.headline)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(MailFormat.when(email.date))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    if !email.fromName.isEmpty {
                        Text(email.fromEmail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let account = email.account {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: account.color) ?? .secondary)
                                .frame(width: 8, height: 8)
                            Text("To \(account.label) · \(account.email)")
                                .lineLimit(1)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(email.subjectText)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(MailFormat.full(email.date))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            badges

            // The rules classifier copies the subject into the summary; only show a real summary.
            if let summary = email.summary, !summary.isEmpty, summary != email.subject {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.fill.tertiary, in: .rect(cornerRadius: 10))
            }

            Divider()

            snippet

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private var badges: some View {
        MailWrapLayout {
            MailBadge(text: "\(MailPriority(rawValue: email.priority)?.badge ?? "P3") \(MailFormat.priorityTitle(email.priority))", tint: MailFormat.priorityTint(email.priority))
            MailBadge(text: MailFormat.categoryTitle(email.category))
            if email.needsReply {
                MailBadge(text: "Needs reply", tint: .blue)
            }
            if email.hasAttachments {
                HStack(spacing: 2) {
                    Image(systemName: "paperclip")
                    Text("Attachment")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize()
            }
            if let area = areas.area(email.areaId) {
                AreaLabel(name: area.name, color: areas.color(area.id))
                    .fixedSize()
            }
            if email.handled {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark")
                    Text("Handled")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var snippet: some View {
        if let text = email.snippet {
            Text(text.isEmpty ? "(no text)" : text)
                .font(.body)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else if let loadError {
            VStack(alignment: .leading, spacing: 8) {
                Label(loadError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                Button("Try again") { Task { await load() } }
                    .buttonStyle(.borderless)
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    private var footnote: String {
        var text = "First 2 KB of the message. Attachments and full bodies are not stored."
        if let classifier = email.classifier { text += " Classified by \(classifier)." }
        return text
    }

    // MARK: - Bindings

    private var handledBinding: Binding<Bool> {
        Binding(get: { email.handled }, set: { setHandled($0) })
    }

    private var priorityBinding: Binding<Int?> {
        Binding(get: { email.overrides.priority }, set: { value in
            perform(.classification) { try await store.setPriority(email, value) }
        })
    }

    private var categoryBinding: Binding<String?> {
        Binding(get: { email.overrides.category }, set: { value in
            perform(.classification) { try await store.setCategory(email, value) }
        })
    }

    private var areaBinding: Binding<String?> {
        Binding(get: { email.overrides.areaId }, set: { value in
            perform(.classification) { try await store.setArea(email, value) }
        })
    }

    // MARK: - Actions

    private func load() async {
        do {
            email = try await store.detail(email.id)
            loadError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func setHandled(_ handled: Bool) {
        perform(.handled, message: { _ in handled ? "Marked handled" : "Marked unhandled" }) {
            try await store.setHandled(email, handled)
        }
    }

    private func reclassify() {
        perform(.reclassify, message: { updated in "Reclassified by \(updated.classifier ?? "rules")." }) {
            try await store.reclassify(email)
        }
    }

    private func clearOverrides() {
        perform(.classification, message: { _ in "Overrides cleared" }) {
            try await store.clearOverrides(email)
        }
    }

    private func createTask() {
        let dueDay = hasDue ? Day(due) : nil
        work = .task
        Task {
            defer { work = nil }
            do {
                let result = try await store.createTask(email, due: dueDay)
                email.taskId = result.task.id
                commitTrigger += 1
                toast = ToastMessage(text: result.created ? "Task “\(result.task.title)” created." : "A task already existed for this email.")
            } catch {
                show(error)
            }
        }
    }

    private func perform(_ kind: Work, message: ((MailMessage) -> String)? = nil, _ write: @escaping () async throws -> MailMessage) {
        work = kind
        Task {
            defer { work = nil }
            do {
                let updated = try await write()
                email = updated.merged(over: email)
                commitTrigger += 1
                if let message { toast = ToastMessage(text: message(updated)) }
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        if error is CancellationError || (error as? APIError) == .signedOut { return }
        toast = ToastMessage(text: error.localizedDescription, isError: true)
    }
}
