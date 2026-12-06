import SwiftUI

/// The background job log: the latest runs, newest first, with their result and message. Plan
/// section 7 wants failures visible here. Tap a row to read a long message in full.
struct SettingsJobsView: View {
    let store: SettingsStore
    @State private var showAll = false
    @State private var expanded: Set<String> = []

    var body: some View {
        content
            .navigationTitle("Background jobs")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await store.loadJobRuns() }
            .task {
                if store.jobRuns == nil { await store.loadJobRuns() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let runs = store.jobRuns {
            if runs.isEmpty {
                ContentUnavailableView("No job runs yet", systemImage: "gearshape.2", description: Text("Jobs log every run here once the scheduler has run them."))
            } else {
                List {
                    Section {
                        ForEach(showAll ? runs : Array(runs.prefix(8))) { run in
                            row(run)
                        }
                        if runs.count > 8 {
                            Button(showAll ? "Show fewer" : "Show all \(runs.count)") {
                                withAnimation { showAll.toggle() }
                            }
                        }
                    } footer: {
                        if let error = store.jobRunsError {
                            Text(error).foregroundStyle(.red)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        } else if let error = store.jobRunsError {
            LoadErrorView(title: "Could not load job runs", message: error, retry: store.loadJobRuns)
        } else {
            ProgressView()
        }
    }

    private func row(_ run: SettingsJobRun) -> some View {
        let open = expanded.contains(run.id)
        return Button {
            if open { expanded.remove(run.id) } else { expanded.insert(run.id) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsFormat.jobName(run.name))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let started = run.startedAt {
                        Text(SettingsFormat.when(started))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    if let message = run.message, !message.isEmpty {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(open ? nil : 2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                state(run)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func state(_ run: SettingsJobRun) -> some View {
        let (text, color): (String, Color) = switch run.ok {
        case nil: ("Running", .secondary)
        case true?: ("OK", .green)
        case false?: ("Failed", .red)
        }
        return Text(text)
            .font(.subheadline)
            .foregroundStyle(color)
    }
}
