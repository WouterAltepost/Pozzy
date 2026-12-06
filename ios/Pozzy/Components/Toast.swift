import SwiftUI

/// A short message at the bottom of the screen, optionally with Undo. Replaces itself when a
/// new one arrives and leaves after four seconds.
struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var isError = false
    var undo: (() -> Void)?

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
                        .lineLimit(2)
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
                    guard (try? await Task.sleep(for: .seconds(4))) != nil else { return }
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
