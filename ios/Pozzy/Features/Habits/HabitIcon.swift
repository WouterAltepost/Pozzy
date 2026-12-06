import SwiftUI

/// The habit's symbol on a rounded tile tinted with its area colour; solid once done.
struct HabitIcon: View {
    let habit: Habit
    var size: CGFloat = 40
    var done = false

    private var tint: Color { Color(hex: habit.areaColor) ?? .secondary }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(done ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14)))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: habit.symbol)
                    .font(.system(size: size * 0.46, weight: .regular))
                    .foregroundStyle(done ? Color.white : tint)
            }
            .animation(.snappy, value: done)
            .accessibilityHidden(true)
    }
}
