import SwiftUI

/// Five stars; tapping the chosen star again clears the rating.
struct ReviewStarPicker: View {
    @Binding var rating: Int?

    var body: some View {
        HStack(spacing: 10) {
            ForEach(1...5, id: \.self) { value in
                Button {
                    rating = rating == value ? nil : value
                } label: {
                    Image(systemName: value <= (rating ?? 0) ? "star.fill" : "star")
                        .font(.system(size: 34))
                        .foregroundStyle(value <= (rating ?? 0) ? Color.yellow : Color.secondary.opacity(0.45))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(value) star\(value == 1 ? "" : "s")")
                .accessibilityAddTraits(rating == value ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: rating)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review-stars")
    }
}

/// A 1 to 5 score with words at both ends ("Poor" to "Great"); tap the chosen one to clear.
struct ReviewScoreRow: View {
    let title: String
    @Binding var value: Int?

    var body: some View {
        let ends = ReviewFormat.scoreEnds(title)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.body.weight(.medium))
                Spacer()
                if let value { Text("\(value) of 5").font(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
            }
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { n in
                    Button {
                        value = value == n ? nil : n
                    } label: {
                        Text("\(n)")
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(value == n ? Color.accentColor : Color.secondary.opacity(0.12), in: .capsule)
                            .foregroundStyle(value == n ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(n)")
                    .accessibilityAddTraits(value == n ? .isSelected : [])
                }
            }
            HStack {
                Text(ends.low)
                Spacer()
                Text(ends.high)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// A tag or reason that toggles. Several sit in one list row, so each is its own plain button.
struct ReviewChip: View {
    let label: String
    let selected: Bool
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                Text(label)
            }
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? tint : Color.secondary.opacity(0.12), in: .capsule)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Monday to Sunday of one habit in the check-in, read the same way as the habit grid. Today
/// on a yes/no habit can be ticked right here ("Sunday still open").
struct ReviewDayGrid: View {
    let habit: ReviewCheckinHabit
    let tint: Color
    let today: Day
    let ticking: Day?
    let canTick: Bool
    let onTick: (Day) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(habit.days.enumerated()), id: \.element.id) { index, day in
                let tickable = canTick && habit.tracker.type == .dailyBool && day.date == today && (day.state == .open || day.state == .done)
                VStack(spacing: 5) {
                    Text(HabitFormat.weekdayLetters[index])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if tickable {
                        Button { onTick(day.date) } label: { cell(day, tickable: true) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(day.weekday), \(day.state.label)")
                            .accessibilityHint(day.state == .done ? "Marks it not done" : "Marks it done")
                    } else {
                        cell(day, tickable: false)
                            .accessibilityElement()
                            .accessibilityLabel("\(day.weekday), \(day.state.label)")
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 4)
    }

    private func cell(_ day: ReviewDay, tickable: Bool) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(day.state.fill(tint))
            .frame(height: 36)
            .overlay {
                if ticking == day.date {
                    ProgressView().controlSize(.small)
                } else {
                    symbol(day, tickable: tickable)
                }
            }
            .overlay {
                if day.state == .open {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
    }

    @ViewBuilder
    private func symbol(_ day: ReviewDay, tickable: Bool) -> some View {
        switch day.state {
        case .done: Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
        case .missed: Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        case .skipped: Image(systemName: "forward.end").font(.caption.weight(.bold)).foregroundStyle(.white)
        case .open: Image(systemName: tickable ? "plus" : "circle.dotted").font(.footnote.weight(.bold)).foregroundStyle(tint)
        default: EmptyView()
        }
    }
}

/// Shown at the top of every step once the week's report has gone out.
struct ReviewLockedNotice: View {
    var body: some View {
        Label("This week's report has been sent, so the check-in can no longer change.", systemImage: "lock")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

/// Which week a sheet is about.
nonisolated struct ReviewWeekTarget: Identifiable, Hashable, Sendable {
    let week: Day
    var id: String { week.iso }
}
