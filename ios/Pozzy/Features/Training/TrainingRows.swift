import SwiftUI

extension TrainingStatus {
    var trainingColor: Color {
        switch self {
        case .done: .green
        case .skipped: .orange
        case .missed: .red
        case .today: .accentColor
        case .planned, .unknown: .secondary
        }
    }
}

/// A session's symbol on a rounded tile in the module colour, solid once done (as HabitIcon).
struct TrainingKindTile: View {
    let kind: TrainingKind
    var done = false
    var size: CGFloat = 40

    private var tint: Color { AppModule.training.color }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(done ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14)))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: TrainingFormat.symbol(kind))
                    .font(.system(size: size * 0.46, weight: .regular))
                    .foregroundStyle(done ? Color.white : tint)
            }
            .animation(.snappy, value: done)
            .accessibilityHidden(true)
    }
}

/// A small capsule: a status, Today, Work or Rest.
struct TrainingChip: View {
    let text: String
    var color: Color = .secondary
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(color.opacity(0.15), in: .capsule)
        .foregroundStyle(color)
        .fixedSize()
    }
}

/// One session on the week: the kind, title and detail, then its status, where it came from,
/// the run logged and a knee mark when there is a hint. The whole row opens the session sheet.
struct TrainingSessionRow: View {
    let session: TrainingSession

    private var done: Bool { session.status == .done }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TrainingKindTile(kind: session.kind, done: done)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.title)
                    .font(.body)
                    .foregroundStyle(session.status == .skipped ? .secondary : .primary)
                if let detail = session.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                statusLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: TrainingFormat.statusSymbol(session.status))
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(session.status == .planned ? Color.secondary.opacity(0.5) : session.status.trainingColor)
                .frame(width: 28, height: 40)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var statusLine: some View {
        WrapLayout(spacing: 6, lineSpacing: 4) {
            Text(TrainingFormat.statusLabel(session.status))
                .font(.caption.weight(.semibold))
                .foregroundStyle(session.status.trainingColor)
            if let moved = TrainingFormat.movedFrom(session) {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.uturn.right").imageScale(.small)
                    Text(moved)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if let run = session.runs.last {
                Text(TrainingFormat.runLine(run))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if session.status == .skipped, let note = session.entryNote, !note.isEmpty {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !session.hints.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "exclamationmark.triangle.fill").imageScale(.small)
                    Text("Knee")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
            }
        }
    }

    private var accessibilityText: String {
        var parts = [session.title, TrainingFormat.statusLabel(session.status)]
        if let moved = TrainingFormat.movedFrom(session) { parts.append(moved) }
        if let detail = session.detail { parts.append(detail) }
        if !session.hints.isEmpty { parts.append("knee hint") }
        return parts.joined(separator: ", ")
    }
}

/// A logged run: the day and what it was for, the distance, then time, pace, effort and knee.
/// A small pink heart marks a run imported from Apple Health.
struct TrainingRunRow: View {
    let run: TrainingRun
    var showsSession = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(TrainingFormat.day(run.date))
                    .font(.subheadline.weight(.semibold))
                if run.isFromHealth {
                    Image(systemName: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.pink)
                        .accessibilityLabel("From Apple Health")
                }
                if showsSession {
                    Text(run.sessionTitle ?? "Extra run")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(TrainingFormat.km(run.distanceM))
                    .font(.headline)
                    .monospacedDigit()
            }
            HStack(spacing: 0) {
                Text("\(TrainingFormat.duration(run.durationS)) · \(TrainingFormat.pace(run.paceSPerKm))")
                    .monospacedDigit()
                if let effort = run.effort {
                    Text(" · Effort \(effort)")
                }
                if let knee = run.kneePain {
                    Text(" · ")
                    Text("Knee \(knee)/10")
                        .foregroundStyle(knee >= 4 ? Color.orange : Color.secondary)
                        .fontWeight(knee >= 4 ? .semibold : .regular)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            if let note = run.note, !note.isEmpty {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// A calendar event, small, under a day.
struct TrainingEventLine: View {
    let event: TrainingEvent

    var body: some View {
        Label {
            Text(TrainingFormat.event(event))
                .lineLimit(1)
        } icon: {
            Image(systemName: "calendar")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
