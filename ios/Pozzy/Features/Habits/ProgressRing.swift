import SwiftUI

struct ProgressRing: View {
    let done: Int
    let total: Int
    var size: CGFloat = 64
    var lineWidth: CGFloat = 7
    var showsLabel = true

    private var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
    private var complete: Bool { total > 0 && done >= total }

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(complete ? Color.green : Color.accentColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if showsLabel {
                if complete {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.3, weight: .bold))
                        .foregroundStyle(.green)
                } else {
                    Text("\(done)/\(total)")
                        .font(.system(size: size * 0.24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            }
        }
        .frame(width: size, height: size)
        .animation(.smooth, value: fraction)
        .accessibilityElement()
        .accessibilityLabel("\(done) of \(total) done")
    }
}
