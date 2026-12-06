import SwiftUI

/// The week above the day list, as in Calendar: a letter and a number per day, today's number
/// in red, the chosen day in a filled circle, a dot under days with something on. The arrows or
/// a horizontal swipe move a week; the full date of the chosen day sits underneath.
struct AgendaWeekStrip: View {
    let selected: Day
    let today: Day
    let hasItems: (Day) -> Bool
    let onSelect: (Day) -> Void

    private var monday: Day { selected.monday }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Button { onSelect(selected.adding(days: -7)) } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 44)
                }
                .accessibilityLabel("Previous week")

                ForEach(0..<7, id: \.self) { offset in
                    dayButton(monday.adding(days: offset), letter: AgendaFormat.weekdayLetters[offset])
                        .frame(maxWidth: .infinity)
                }

                Button { onSelect(selected.adding(days: 7)) } label: {
                    Image(systemName: "chevron.right").frame(width: 28, height: 44)
                }
                .accessibilityLabel("Next week")
            }
            .buttonStyle(.borderless)
            .font(.footnote.weight(.semibold))

            Text(AgendaFormat.longDay(selected))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected == today ? Color.red : .primary)
                .frame(maxWidth: .infinity)
                .id(selected) // a new text instead of an animated change, so letters never clip
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height), abs(drag.translation.width) > 50 else { return }
                    onSelect(selected.adding(days: drag.translation.width < 0 ? 7 : -7))
                }
        )
    }

    private func dayButton(_ day: Day, letter: String) -> some View {
        let isSelected = day == selected
        let isToday = day == today
        let marked = hasItems(day)
        return Button { onSelect(day) } label: {
            VStack(spacing: 3) {
                Text(letter)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.secondary) // a plain colour: .secondary in a button takes the tint
                ZStack {
                    if isSelected {
                        Circle().fill(isToday ? Color.red : Color.primary)
                    }
                    Text("\(day.day)")
                        .font(.body.weight(isSelected || isToday ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(numberColor(isSelected: isSelected, isToday: isToday))
                }
                .frame(width: 34, height: 34)
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 5, height: 5)
                    .opacity(marked ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(AgendaFormat.shortDay(day))
        .accessibilityValue(marked ? "Has events" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func numberColor(isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return isToday ? .white : Color(.systemBackground) }
        return isToday ? .red : .primary
    }
}
