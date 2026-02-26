import SwiftUI

/// The coral status dot — brand signature element
///
/// Behaviors:
/// - Running: coral dot with ambient glow
/// - Stopped: gray dot, no glow
/// - Pulse: ripple animation on action feedback (start, restart, new port)
struct StatusDot: View {
    let isRunning: Bool
    @State private var isPulsing = false

    var body: some View {
        Circle()
            .fill(isRunning ? DS.Brand.coral : Color.gray.opacity(0.4))
            .frame(width: 8, height: 8)
            .shadow(
                color: isRunning
                    ? DS.Brand.coral.opacity(isPulsing ? 0.3 : 0.15)
                    : .clear,
                radius: isPulsing ? 8 : 3
            )
            .animation(
                isPulsing
                    ? .easeInOut(duration: 0.75).repeatCount(2, autoreverses: true)
                    : .default,
                value: isPulsing
            )
    }

}

/// Trigger a pulse animation on a StatusDot
struct StatusDotPulseModifier: ViewModifier {
    @Binding var trigger: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: trigger) {
                // Animation handled by shadow
            }
    }
}
