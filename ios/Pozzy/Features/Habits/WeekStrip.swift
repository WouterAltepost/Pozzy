import SwiftUI

/// The week above the Today list: seven days with a small ring of how much of that day's due
/// habits got done. Tap a day to check in for it; the arrows move a week. Future days are shown
/// but cannot be picked.
struct WeekStrip: View {
    let weekStart: Day
    let habits: [Habit]
    let selected: Day
    let today: Day
    let onSelect: (Day) -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button { onSelect(selected.adding(days: -7)) } label: {
                Image(systemName: "chevron.left").frame(width: 28, height: 44)
            }
            .accessibilityLabel("Previous week")

            ForEach(0..<7, id: \.self) { offset in
                let day = weekStart.adding(days: offset)
                dayButton(day, letter: HabitFormat.weekdayLetters[offset])
                    .frame(maxWidth: .infinity)
            }

            Button { onSelect(min(selected.adding(days: 7), today)) } label: {
                Image(systemName: "chevron.right").frame(width: 28, height: 44)
            }
            .disabled(weekStart.adding(days: 7) > today)
            .accessibilityLabel("Next week")
        }
        .buttonStyle(.borderless)
        .font(.footnote.weight(.semibold))
    }

    private func dayButton(_ day: Day, letter: String) -> some View {
        let tally = tally(day)
        let isSelected = day == selected
        let isFuture = day > today
        return Button { onSelect(day) } label: {
            VStack(spacing: 4) {
                Text(letter)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(day == today ? Color.accentColor : .secondary)
                ZStack {
                    if isSelected {
                        Circle().fill(Color.accentColor)
                    } else if tally.due > 0 {
                        ProgressRing(done: tally.done, total: tally.due, size: 34, lineWidth: 3, showsLabel: false)
                    }
                    Text("\(day.day)")
                        .font(.subheadline.weight(isSelected || day == today ? .bold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Color.white : (day == today ? Color.accentColor : .primary))
                }
                .frame(width: 34, height: 34)
            }
            .opacity(isFuture ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .disabled(isFuture)
        .accessibilityLabel(HabitFormat.shortDay(day))
        .accessibilityValue(tally.due > 0 ? "\(tally.done) of \(tally.due) done" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func tally(_ day: Day) -> (done: Int, due: Int) {
        var done = 0
        var due = 0
        for habit in habits where !habit.isWeekly {
            guard let cell = habit.cell(on: day), cell.status != .skipped else { continue }
            if cell.met {
                done += 1
                due += 1
            } else if cell.due {
                due += 1
            }
        }
        return (done, due)
    }
}
