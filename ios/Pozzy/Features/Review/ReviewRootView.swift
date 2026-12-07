import QuickLook
import SwiftUI

/// Weekly review: the archive, one row per week, newest first. A week with a report opens its
/// PDF; a week whose check-in is still open opens the form; a week from the old review shows
/// its reflection.
struct ReviewRootView: View {
    var body: some View {
        StoreHost(ReviewStore.init) { store in
            ReviewArchiveScreen(store: store)
        }
    }
}

struct ReviewArchiveScreen: View {
    let store: ReviewStore

    @Environment(ReviewTodayStore.self) private var reviewToday
    @State private var checkinWeek: ReviewWeekTarget?
    @State private var legacyWeek: ReviewWeekTarget?
    @State private var previewURL: URL?
    @State private var resending: ReviewArchiveRow?
    @State private var toast: ToastMessage?

    var body: some View {
        content
            .navigationTitle("Weekly review")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                await store.load()
                await reviewToday.load()
            }
            .task {
                if !store.hasLoaded { await store.load() }
                await reviewToday.load()
            }
            .toast($toast)
            .quickLookPreview($previewURL)
            .sheet(item: $checkinWeek, onDismiss: refreshAfterCheckin) { target in
                ReviewCheckinSheet(week: target.week) { message in
                    toast = ToastMessage(text: message)
                }
            }
            .sheet(item: $legacyWeek) { target in
                ReviewLegacySheet(store: store, week: target.week)
            }
            .confirmationDialog(
                "Email the week \(resending?.weekNumber ?? 0) report again?",
                isPresented: Binding(get: { resending != nil }, set: { if !$0 { resending = nil } }),
                titleVisibility: .visible,
                presenting: resending
            ) { row in
                Button("Email again") { resend(row) }
            } message: { _ in
                Text("The same report goes to the same address. No new text is written.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            List {
                // The open check-in, when its week has no row yet (the Sunday job makes one).
                if let card = reviewToday.info?.checkin, !store.rows.contains(where: { $0.weekStart == card.weekStart }) {
                    Section {
                        ReviewTodayCard(summary: card) { checkinWeek = ReviewWeekTarget(week: card.weekStart) }
                    }
                }
                if store.rows.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No weeks yet",
                            systemImage: "list.clipboard",
                            description: Text("The check-in opens Sunday at 20:00. The report arrives by email on Monday morning and lands here.")
                        )
                    }
                } else {
                    Section {
                        ForEach(store.rows) { row in rowView(row) }
                    } footer: {
                        Text("The check-in opens Sunday at 20:00; the report is emailed Monday at 08:00. Tap a week to read its report.")
                    }
                }
            }
            .listStyle(.insetGrouped)
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load the weekly review", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private func rowView(_ row: ReviewArchiveRow) -> some View {
        Button { open(row) } label: {
            ReviewArchiveRowView(row: row, busy: store.busyWeek == row.weekStart)
        }
        .disabled(!canOpen(row))
        .accessibilityIdentifier("review-week-\(row.weekNumber)")
        .swipeActions(edge: .trailing) {
            if row.hasReport {
                Button { resending = row } label: { Label("Email again", systemImage: "envelope") }
                    .tint(.blue)
            }
        }
        .contextMenu {
            if row.hasReport {
                Button { open(row) } label: { Label("Open report", systemImage: "doc.richtext") }
                Button { resending = row } label: { Label("Email it again", systemImage: "envelope") }
            }
            if row.status.isEditable {
                Button { checkinWeek = ReviewWeekTarget(week: row.weekStart) } label: {
                    Label(row.submittedAt == nil ? "Fill in the check-in" : "Edit the check-in", systemImage: "square.and.pencil")
                }
            }
        }
    }

    private func canOpen(_ row: ReviewArchiveRow) -> Bool {
        row.hasReport || row.status.isEditable || row.hasReflection
    }

    // MARK: - Actions

    private func open(_ row: ReviewArchiveRow) {
        if row.hasReport {
            Task {
                do {
                    previewURL = try await store.reportFile(row.weekStart)
                } catch is CancellationError {
                } catch {
                    toast = ToastMessage(text: error.localizedDescription, isError: true)
                }
            }
        } else if row.status.isEditable {
            checkinWeek = ReviewWeekTarget(week: row.weekStart)
        } else if row.hasReflection {
            legacyWeek = ReviewWeekTarget(week: row.weekStart)
        }
    }

    private func resend(_ row: ReviewArchiveRow) {
        Task {
            do {
                try await store.emailAgain(row.weekStart)
                toast = ToastMessage(text: "Week \(row.weekNumber) report emailed again")
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func refreshAfterCheckin() {
        Task {
            await store.load()
            await reviewToday.load()
        }
    }
}

/// One week in the archive: number and dates, stars, completion and tags, then the report's
/// headline (or the week's own line), and where the week stands.
struct ReviewArchiveRowView: View {
    let row: ReviewArchiveRow
    let busy: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Week \(row.weekNumber)").font(.headline).foregroundStyle(.primary)
                    Text(row.rangeLabel).font(.subheadline).foregroundStyle(.secondary)
                }
                if let meta = meta {
                    Text(meta).font(.subheadline).foregroundStyle(.secondary)
                }
                if let line = row.reportHeadline ?? row.weekNote {
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }
                if let status = ReviewFormat.statusLabel(row) {
                    Text(status)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(statusColor.opacity(0.15), in: .capsule)
                        .foregroundStyle(statusColor)
                } else if row.hasReflection && !row.hasReport {
                    Text("Old review, reflection only").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if busy {
                ProgressView()
            } else if row.hasReport {
                Image(systemName: "doc.richtext").font(.title3).foregroundStyle(.secondary)
            } else if row.status.isEditable || row.hasReflection {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
        // Inside a list button, .primary and .secondary would follow the button's tint.
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .combine)
    }

    private var meta: String? {
        var parts: [String] = []
        if let stars = ReviewFormat.stars(row.rating) { parts.append(stars) }
        if let percent = ReviewFormat.percent(row.completion) { parts.append("\(percent) done") }
        if !row.tags.isEmpty { parts.append(row.tags.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var statusColor: Color {
        switch row.status {
        case .open, .upcoming: .accentColor
        case .submitted: .green
        default: .secondary
        }
    }
}

/// The card for an open check-in, on Today and at the top of the archive.
struct ReviewTodayCard: View {
    let summary: ReviewCheckinSummary
    let open: () -> Void

    private var submitted: Bool { summary.status == .submitted }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                SymbolTile(symbol: submitted ? "checkmark" : "list.clipboard", color: submitted ? .green : AppModule.review.color, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(submitted ? "Check-in done" : "Weekly check-in")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(action)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(submitted ? Color.secondary.opacity(0.15) : Color.accentColor, in: .capsule)
                    .foregroundStyle(submitted ? Color.primary : Color.white)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("review-today-card")
    }

    private var subtitle: String {
        if submitted {
            let promise = ReviewFormat.reportTime(for: summary.weekStart) > .now ? "report Monday 08:00" : "report on its way"
            return "Week \(summary.weekNumber) · \(promise)"
        }
        if summary.habitCount == 0 { return "Week \(summary.weekNumber) · about 2 minutes" }
        return "Week \(summary.weekNumber) · \(summary.habitCount) habit\(summary.habitCount == 1 ? "" : "s")"
    }

    private var action: String {
        if submitted { return "Edit" }
        return summary.started ? "Continue" : "Start"
    }
}

/// A week from the old review (before 6 Dec 2026): its reflection and notes, read only.
struct ReviewLegacySheet: View {
    let store: ReviewStore
    let week: Day

    @Environment(\.dismiss) private var dismiss
    @State private var record: ReviewLegacyRecord?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let record {
                    Section("Reflection") {
                        ForEach(record.paragraphs, id: \.self) { Text($0) }
                    }
                    if let notes = record.notes, !notes.isEmpty {
                        Section("Notes") { Text(notes) }
                    }
                } else if let error {
                    Text(error).foregroundStyle(.red)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Week \(week.isoWeek)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) { dismiss() }
                }
            }
            .task {
                do {
                    record = try await store.legacy(week)
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
    }
}
