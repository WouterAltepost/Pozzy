import SwiftUI

/// The timer as the Clock app's stopwatch: big thin digits that tick while it runs, Discard on
/// the left and Start or Stop on the right as round buttons.
struct HoursTimerCard: View {
    let startedAt: Date?
    let stopping: Bool
    let onStart: () -> Void
    let onStop: () -> Void
    let onDiscard: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var digitSize: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 76

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: startedAt ?? .now, by: 1)) { context in
                Text(startedAt.map { HoursFormat.elapsed(context.date.timeIntervalSince($0)) } ?? "00:00")
                    .font(.system(size: digitSize, weight: .thin))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(startedAt == nil ? .secondary : .primary)
                    .accessibilityLabel(startedAt.map { "Running for \(HoursFormat.minutes(Int(context.date.timeIntervalSince($0) / 60)))" } ?? "Timer stopped")
            }
            Text(startedAt.map { "Started \(APIDate.time($0))" } ?? "Timer")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack {
                round("Discard", color: .gray, enabled: startedAt != nil && !stopping, action: onDiscard)
                Spacer()
                if startedAt == nil {
                    round("Start", color: .green, enabled: true, action: onStart)
                } else {
                    round(stopping ? "Saving" : "Stop", color: .red, enabled: !stopping, action: onStop)
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func round(_ label: String, color: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(color == .gray ? Color.primary : color)
                .frame(width: buttonSize, height: buttonSize)
                .background(Circle().fill(color.opacity(color == .gray ? 0.22 : 0.2)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(label == "Stop" ? "Stop and log" : label)
    }
}
