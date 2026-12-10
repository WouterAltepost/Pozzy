import SwiftUI

/// A short message at the bottom of the screen, optionally with Undo. Replaces itself when a
/// new one arrives and leaves after four seconds. A longer one (a move with the rule warnings
/// it broke) may ask for more lines and more time.
struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var isError = false
    var undo: (() -> Void)?
    var lines = 2
    var seconds: Double = 4

    /// A message that may run long: up to five lines, and time to read them. `isError` also
    /// marks rule warnings, which get the same orange sign.
    static func long(_ text: String, isError: Bool = false) -> ToastMessage {
        let extra = max(0, Double(text.count - 80) / 40)
        return ToastMessage(text: text, isError: isError, lines: 5, seconds: min(9, 4 + extra))
    }

    static func == (lhs: ToastMessage, rhs: ToastMessage) -> Bool { lhs.id == rhs.id }
}

struct ToastOverlay: ViewModifier {
    @Binding var toast: ToastMessage?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let toast {
                HStack(spacing: 12) {
                    if toast.isError {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    Text(toast.text)
                        .font(.subheadline)
                        .lineLimit(toast.lines)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let undo = toast.undo {
                        Button("Undo") {
                            self.toast = nil
                            undo()
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(toast.id)
                .task(id: toast.id) {
                    // A cancelled sleep (the screen went away) must not count as the time running out.
                    guard (try? await Task.sleep(for: .seconds(toast.seconds))) != nil else { return }
                    if self.toast?.id == toast.id {
                        withAnimation(.smooth) { self.toast = nil }
                    }
                }
            }
        }
        .animation(.smooth, value: toast)
    }
}

extension View {
    func toast(_ toast: Binding<ToastMessage?>) -> some View {
        modifier(ToastOverlay(toast: toast))
    }
}
