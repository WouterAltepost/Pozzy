import SwiftUI

/// One habit on the Today list. The body opens the check-in sheet; the control on the right is
/// the one-tap action: a circle for yes/no habits, +1 for counts, Log for values.
struct HabitRow: View {
    let habit: Habit
    let day: Day
    let today: Day
    let onAct: () -> Void
    let onOpen: () -> Void

    private var cell: HabitDay? { habit.cell(on: day) }
    private var state: HabitDayState { habit.state(on: day, today: today) }
    private var done: Bool { habit.isWeekly ? habit.weekMet == true : state == .done }
    private var tint: Color { Color(hex: habit.areaColor) ?? .accentColor }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    HabitIcon(habit: habit, done: done)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name)
                            .font(.body)
                            .foregroundStyle(state == .off ? .secondary : .primary)
                            .lineLimit(1)
                        metaLine
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the check-in")

            action
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var metaLine: some View {
        let meta = habit.meta(on: day, today: today)
        HStack(spacing: 6) {
            if state == .skipped {
                HStack(spacing: 2) {
                    Image(systemName: "forward.fill").imageScale(.small)
                    Text("Skipped")
                }
                .foregroundStyle(.orange)
                .fixedSize()
            }
            if habit.streak > 1 {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                    Text("\(habit.streak)").monospacedDigit()
                }
                .foregroundStyle(.orange)
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(habit.streak) \(habit.isWeekly ? "week" : "day") streak")
            }
            // A day of a training plan says what it holds ("Long run · 6 km easy") instead of
            // the schedule, which the plan has taken over.
            if let session = TrainingFormat.habitLine(cell?.sessions ?? []) {
                Text(session).lineLimit(1).truncationMode(.tail)
            } else if !meta.isEmpty {
                Text(meta).lineLimit(1).truncationMode(.tail)
            }
            if let note = cell?.note, !note.isEmpty {
                Image(systemName: "note.text").accessibilityLabel("Note: \(note)")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var action: some View {
        if habit.isBool {
            Button(action: onAct) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(done ? tint : Color.secondary.opacity(0.6))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark \(habit.name) not done" : "Mark \(habit.name) done")
        } else {
            Button(action: habit.isCount ? onAct : onOpen) {
                Text(habit.isCount ? "+1" : "Log")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .frame(minWidth: 36)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(tint)
            .accessibilityLabel(habit.isCount ? "Add one to \(habit.name)" : "Log \(habit.name)")
        }
    }
}
