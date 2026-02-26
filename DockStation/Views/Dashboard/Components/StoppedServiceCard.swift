import SwiftUI

/// v1.1 Stopped service card (Component Spec §5)
///
/// 3-line card with de-emphasized styling and restart/dismiss actions.
/// Replaces v1.0 DashboardKilledCard.
struct StoppedServiceCard: View {
    let captured: ProcessController.CapturedCommand
    @ObservedObject var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false
    @State private var restartHovering = false
    @State private var dismissHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Card.gap) {
            // Line 1: Name + port
            HStack(spacing: DS.Spacing.sm) {
                // Gray dot (stopped)
                StatusDot(isRunning: false)

                // Friendly name (de-emphasized)
                Text(friendlyName)
                    .font(.system(size: DS.Font.base))
                    .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    .lineLimit(1)

                Spacer()

                // Port (gray, not coral — not clickable)
                Text(":\(captured.port)")
                    .font(.system(size: DS.Font.sm).monospacedDigit())
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
            }

            // Line 2: Last command
            HStack {
                Text("Last: \(captured.command)")
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, 16) // Align with name (past dot)
            }

            // Line 3: Actions
            HStack {
                Spacer()

                // Dismiss
                Button(action: {
                    withAnimation(DS.Motion.smooth) {
                        viewModel.dismissKilled(port: captured.port)
                    }
                }) {
                    Text("Dismiss")
                        .font(.system(size: DS.Font.sm))
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.vertical, DS.Spacing.xs)
                        .background(
                            RoundedRectangle(cornerRadius: DS.Rename.buttonRadius)
                                .fill(dismissHovering
                                    ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                                    : .clear)
                        )
                }
                .buttonStyle(.plain)
                .onHover { dismissHovering = $0 }

                // Restart
                Button(action: {
                    withAnimation(DS.Motion.smooth) {
                        viewModel.restartService(port: captured.port)
                    }
                }) {
                    Text("Restart")
                        .font(.system(size: DS.Font.sm, weight: .medium))
                        .foregroundColor(DS.Brand.coral)
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.vertical, DS.Spacing.xs)
                        .background(
                            RoundedRectangle(cornerRadius: DS.Rename.buttonRadius)
                                .fill(restartHovering
                                    ? DS.Brand.coral.opacity(0.1)
                                    : .clear)
                        )
                }
                .buttonStyle(.plain)
                .onHover { restartHovering = $0 }
            }
        }
        .padding(.vertical, DS.Spacing.md)
        .padding(.horizontal, DS.Spacing.lg)
        .opacity(DS.Card.stoppedOpacity)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(isHovering
                    ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                    : .clear)
        )
        .onHover { hovering in
            withAnimation(DS.Motion.easeOut) {
                isHovering = hovering
            }
        }
    }

    // MARK: - Helpers

    /// Capitalize process name for display
    private var friendlyName: String {
        let name = captured.processName
        if name.isEmpty { return "Process" }
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
