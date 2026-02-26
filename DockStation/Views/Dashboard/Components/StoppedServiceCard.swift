import SwiftUI

/// v1.1 Stopped service card (Component Spec §5)
///
/// 2-line card with action buttons.
/// "Open in Terminal" opens Terminal.app at the working directory
/// so user can restart manually.
struct StoppedServiceCard: View {
    let captured: ProcessController.CapturedCommand
    @ObservedObject var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            // Gray dot (stopped)
            StatusDot(isRunning: false)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                // Line 1: Name ←→ port · actions
                HStack(spacing: 0) {
                    Text(friendlyName)
                        .font(.system(size: DS.Font.base))
                        .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                        .lineLimit(1)

                    Spacer(minLength: DS.Spacing.lg)

                    Text(":\(captured.port)")
                        .font(.system(size: DS.Font.sm).monospacedDigit())
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        .padding(.trailing, DS.Spacing.sm)

                    // Open in Terminal (replaces unreliable Restart)
                    if captured.workingDir != nil {
                        actionButton(
                            label: "Open in Terminal",
                            icon: "terminal",
                            color: DS.Brand.coral
                        ) {
                            openInTerminal()
                        }
                        .padding(.trailing, DS.Spacing.xs)
                    }

                    // Dismiss
                    actionButton(
                        label: "Dismiss",
                        icon: "xmark",
                        color: AdaptiveColor.textTertiary.resolve(for: colorScheme)
                    ) {
                        withAnimation(DS.Motion.smooth) {
                            viewModel.dismissKilled(port: captured.port)
                        }
                    }
                }

                // Line 2: Last command
                Text(captured.command)
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, DS.Spacing.md)
        .padding(.horizontal, DS.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(isHovering
                    ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                    : .clear)
        )
        .onHover { hovering in
            withAnimation(DS.Motion.easeOut) { isHovering = hovering }
        }
    }

    // MARK: - Action Button

    private func actionButton(label: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(label)
                    .font(.system(size: DS.Font.xs, weight: .medium))
            }
            .foregroundColor(color)
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xs)
            .background(
                RoundedRectangle(cornerRadius: DS.Rename.buttonRadius)
                    .fill(color.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .onHover { h in
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    // MARK: - Helpers

    private var friendlyName: String {
        let name = captured.processName
        if name.isEmpty { return "Process" }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Open Terminal.app at the service's working directory
    private func openInTerminal() {
        guard let dir = captured.workingDir else { return }

        // AppleScript: tell Terminal to open a new window at the directory
        let script = """
        tell application "Terminal"
            activate
            do script "cd \(dir.replacingOccurrences(of: "\"", with: "\\\""))"
        end tell
        """

        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
            if let error = error {
                print("[StoppedServiceCard] AppleScript error: \(error)")
            }
        }
    }
}
