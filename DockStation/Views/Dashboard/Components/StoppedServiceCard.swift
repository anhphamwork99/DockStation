import SwiftUI

/// v1.1 Stopped service card (Component Spec §5)
///
/// Docker:     [●] Name  :port  [▶ Start Container] [✕ Dismiss]
/// Non-Docker: [●] Name  :port  [⬛ Open in Terminal] [✕ Dismiss]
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

                    // Primary action: Docker vs non-Docker
                    if captured.isDocker {
                        // Docker: reliable start via `docker start`
                        actionButton(
                            label: "Start Container",
                            icon: "play.fill",
                            color: DS.Brand.coral
                        ) {
                            viewModel.startDockerContainer(port: captured.port)
                        }
                        .padding(.trailing, DS.Spacing.xs)
                    } else if captured.workingDir != nil {
                        // Non-Docker: open Terminal at working dir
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

                // Line 2: Command or container info
                Text(captured.isDocker
                    ? "Container: \(captured.containerName ?? "unknown")"
                    : captured.command)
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
