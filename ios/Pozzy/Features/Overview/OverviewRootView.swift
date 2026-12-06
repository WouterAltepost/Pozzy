import SwiftUI

/// The Overview tab: the web app's widget dashboard as one scrolling list of summary sections,
/// in the phone order (do's, today, briefing, due, habits, hours, mail, goals, deadlines, AI
/// spend). Each section's title row pushes its module. `MainTabView` owns the navigation stack.
struct OverviewRootView: View {
    var body: some View {
        StoreHost(OverviewStore.init) { store in
            OverviewScreen(store: store)
        }
        .navigationTitle("Overview")
    }
}

/// Runs a write started from a widget: a light haptic, then the toast the write answers, or
/// its error. Sections get one so they stay free of toast and haptic state.
struct OverviewRunner {
    let perform: (@escaping () async throws -> ToastMessage?) -> Void

    func callAsFunction(_ work: @escaping () async throws -> ToastMessage?) {
        perform(work)
    }
}

private struct OverviewScreen: View {
    @Bindable var store: OverviewStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0
    @State private var replyOpen = false

    var body: some View {
        content
            .toast($toast)
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.refreshOnForeground() } }
            }
            .sheet(isPresented: $replyOpen) {
                OverviewBriefingReplySheet(store: store)
            }
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasLoaded {
            ProgressView("Loading your day")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.allFailed {
            LoadErrorView(title: "Could not load the overview", message: store.firstError ?? "", retry: store.load)
        } else {
            list
        }
    }

    private var list: some View {
        let run = OverviewRunner { work in
            tapTrigger += 1
            Task {
                do {
                    if let message = try await work() { toast = message }
                } catch is CancellationError {
                } catch APIError.signedOut {
                } catch {
                    toast = ToastMessage(text: error.localizedDescription, isError: true)
                }
            }
        }
        return List {
            OverviewDosSection(store: store, run: run)
            OverviewAgendaSection(store: store)
            OverviewBriefingSection(store: store, run: run, openReply: { replyOpen = true })
            OverviewTasksSection(store: store, run: run)
            OverviewHabitsSection(store: store, run: run)
            OverviewHoursSection(store: store)
            OverviewMailSection(store: store, run: run)
            OverviewGoalsSection(store: store, run: run)
            OverviewDeadlinesSection(store: store)
            OverviewSpendSection(store: store)
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }
}

// MARK: - Shared rows

/// The first row of a widget: its name in headline weight and a short summary on the right.
/// It pushes the module, so the list shows its chevron.
struct OverviewTitleRow<Destination: View>: View {
    let title: String
    var detail: String = ""
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            OverviewTitleLabel(title: title, detail: detail)
        }
    }
}

struct OverviewTitleLabel: View {
    let title: String
    var detail: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
            Spacer(minLength: 8)
            if !detail.isEmpty {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }
}

/// A widget whose endpoint failed: the message and a retry, inside its own section.
struct OverviewErrorRow: View {
    let message: String
    let retry: () async -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
            Spacer(minLength: 0)
            Button("Retry") { Task { await retry() } }
                .buttonStyle(.borderless)
        }
    }
}

/// A quiet line for an empty widget, as Reminders shows an empty list.
struct OverviewEmptyRow: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
    }
}

/// The round check of Reminders: a circle that fills in the tint when done.
struct OverviewCheck: View {
    let done: Bool
    var tint: Color = .accentColor
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(done ? tint : Color.secondary.opacity(0.6))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// A small dot in an area or account colour.
struct OverviewDot: View {
    let color: Color
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
