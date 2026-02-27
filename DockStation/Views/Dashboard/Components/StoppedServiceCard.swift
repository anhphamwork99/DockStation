import SwiftUI

/// v1.1 Stopped service card (Component Spec §5)
///
/// 3-zone layout with vertical centering:
/// [○] Name                        :port  [▶ Start Container] [✕ Dismiss]
///     command/container info
///
/// Port + actions are vertically centered on the card
/// Mirrors RunningServiceCard's alignment approach
struct StoppedServiceCard: View {
    let captured: ProcessController.CapturedCommand
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            // Gray dot (stopped)
            StatusDot(isRunning: false)

            // Left content: Name + Command/Container info
            VStack(alignment: .leading, spacing: 6) {
                Text(friendlyName)
                    .font(.system(size: DS.Font.base))
                    .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    .lineLimit(1)

                Text(captured.isDocker
                    ? "Container: \(captured.containerName ?? "unknown")"
                    : captured.command)
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: DS.Spacing.lg)

            // Port (right-aligned)
            Text(":\(captured.port)")
                .font(.system(size: DS.Font.sm).monospacedDigit())
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))

            // Actions (vertically centered on card)
            HStack(spacing: DS.Spacing.xs) {
                if captured.isDocker {
                    actionButton(
                        label: "Start Container",
                        icon: "play.fill",
                        color: DS.Brand.coral
                    ) {
                        viewModel.startDockerContainer(port: captured.port)
                    }
                } else if captured.workingDir != nil {
                    actionButton(
                        label: "Open in Terminal",
                        icon: "terminal",
                        color: DS.Brand.coral
                    ) {
                        openInTerminal()
                    }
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

    private func openInTerminal() {
        guard let dir = captured.workingDir,
              !dir.hasPrefix("/Applications/") else { return } // Skip useless paths

        let escaped = dir.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "cd \\"\(escaped)\\""
        end tell
        """

        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }
}
