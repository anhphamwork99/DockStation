import SwiftUI

/// Individual service row in the MenuBar popover
///
/// UX Pattern:
/// - Click ENTIRE card → open port in browser (primary action)
/// - ⋯ button → context menu with Stop, Copy Port, Restart (secondary actions)
/// - Stop → inline confirmation replaces the row
struct ServiceRowView: View {
    let service: ServiceInfo
    let isConfirmingStop: Bool
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            if isConfirmingStop {
                stopConfirmation
            } else {
                serviceRow
            }
        }
    }

    // MARK: - Main Row

    private var serviceRow: some View {
        HStack(alignment: .center, spacing: DS.Spacing.md) {
            // Status dot (MCP: running if pid > 0)
            StatusDot(isRunning: !service.isMCPService || service.pid > 0)

            // Bookmark indicator (v1.2 BOOK-01)
            if service.isBookmarked {
                Image(systemName: "star.fill")
                    .font(.system(size: 8))
                    .foregroundColor(.yellow)
            }

            // Service info
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: DS.Spacing.xs) {
                    // Friendly name
                    Text(service.friendlyName)
                        .font(.system(size: DS.Font.base, weight: .medium))
                        .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                        .lineLimit(1)

                    // Port badge (hide for MCP — no port)
                    if !service.isMCPService {
                        Text(service.portDisplay)
                            .font(.system(size: DS.Font.xs).monospacedDigit())
                            .foregroundColor(DS.Brand.coral)
                    } else if service.isDisabledMCP {
                        Text("disabled")
                            .font(.system(size: DS.Font.xs, weight: .medium))
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                            .opacity(0.5)
                    }
                }

                // Meta info: MCP shows command, port-based shows path + metrics
                HStack(spacing: DS.Spacing.xs) {
                    if service.isMCPService {
                        // MCP: show full command as subtitle
                        Text(service.command)
                            .font(.system(size: DS.Font.xs))
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        // Port-based: project path + CPU/RAM/uptime
                        Text(service.projectPath ?? service.processName)
                            .font(.system(size: DS.Font.xs))
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if let cpu = service.cpuUsage {
                            metricDot
                            Text("\(Int(cpu))%")
                                .font(.system(size: DS.Font.xs).monospacedDigit())
                                .foregroundColor(cpuColor(cpu))
                        }

                        if let mem = service.memoryMB {
                            metricDot
                            Text("\(Int(mem))MB")
                                .font(.system(size: DS.Font.xs).monospacedDigit())
                                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        }

                        if let uptime = service.uptimeDisplay {
                            metricDot
                            Text(uptime)
                                .font(.system(size: DS.Font.xs).monospacedDigit())
                                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        }
                    }
                }
                .lineLimit(1)
            }

            Spacer()

            // ⋯ more menu (always visible on hover)
            if isHovering {
                moreMenu
                    .transition(.opacity)
            }
        }
        .padding(.vertical, DS.Spacing.sm + 2)
        .padding(.horizontal, DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .fill(isHovering
                    ? AdaptiveColor.surface.resolve(for: colorScheme)
                    : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            // Primary action: open in browser (not for MCP)
            if !service.isMCPService {
                viewModel.openInBrowser(service)
            }
        }
        .onHover { hovering in
            withAnimation(DS.Motion.easeOut) {
                isHovering = hovering
            }
            // No pointing hand for MCP (no click action)
            if !service.isMCPService {
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
        }
        // v1.2 MCP: dimmed for disabled
        .opacity(service.isDisabledMCP ? 0.5 : 1.0)
    }

    // MARK: - More Menu (⋯)

    private var moreMenu: some View {
        Menu {
            if service.isMCPService {
                // v1.2 MCP menu: bookmark + info only
                if !service.isDisabledMCP {
                    Button(action: {
                        viewModel.toggleBookmark(port: service.port)
                    }) {
                        Label(
                            service.isBookmarked ? "Remove Bookmark" : "Bookmark",
                            systemImage: service.isBookmarked ? "star.slash" : "star"
                        )
                    }
                }

                // v1.2 EXPORT-02
                Button(action: {
                    if let json = service.toJSON() {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(json, forType: .string)
                    }
                }) {
                    Label("Copy as JSON", systemImage: "curlybraces")
                }

                Divider()
                Text("Server: \(service.mcpServerName ?? "Unknown")")
            } else {
                // Standard port-based menu
                Button(action: { viewModel.openInBrowser(service) }) {
                    Label("Open in Browser", systemImage: "safari")
                }

                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("localhost:\(service.port)", forType: .string)
                }) {
                    Label("Copy Address", systemImage: "doc.on.doc")
                }

                // v1.2 EXPORT-02
                Button(action: {
                    if let json = service.toJSON() {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(json, forType: .string)
                    }
                }) {
                    Label("Copy as JSON", systemImage: "curlybraces")
                }

                Button(action: {
                    viewModel.toggleBookmark(port: service.port)
                }) {
                    Label(
                        service.isBookmarked ? "Remove Bookmark" : "Bookmark",
                        systemImage: service.isBookmarked ? "star.slash" : "star"
                    )
                }

                Divider()

                Button(role: .destructive, action: {
                    viewModel.requestStop(service)
                }) {
                    Label("Stop Process", systemImage: "stop.fill")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Stop Confirmation (inline, not modal)

    private var stopConfirmation: some View {
        HStack(spacing: DS.Spacing.md) {
            StatusDot(isRunning: true)

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Stop \(service.friendlyName)?")
                    .font(.system(size: DS.Font.base, weight: .medium))
                    .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))

                Text("Port \(service.portDisplay) will be released")
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
            }

            Spacer()

            HStack(spacing: DS.Spacing.sm) {
                Button("Cancel") {
                    viewModel.cancelStop()
                }
                .buttonStyle(.plain)
                .font(.system(size: DS.Font.sm))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

                Button("Stop") {
                    Task { await viewModel.confirmStop(service) }
                }
                .buttonStyle(.plain)
                .font(.system(size: DS.Font.sm, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, DS.Spacing.md)
                .padding(.vertical, DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Brand.coral)
                )
            }
        }
        .padding(.vertical, DS.Spacing.md)
        .padding(.horizontal, DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .fill(AdaptiveColor.surface.resolve(for: colorScheme))
        )
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    // MARK: - Helpers

    /// Dot separator between metrics
    private var metricDot: some View {
        Text("·")
            .font(.system(size: DS.Font.xs))
            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
    }

    /// CPU color: green (normal), yellow (>50%), red (>80%)
    private func cpuColor(_ value: Double) -> Color {
        if value > 80 { return Color.red }
        if value > 50 { return Color.orange }
        return AdaptiveColor.textTertiary.resolve(for: colorScheme)
    }
}

// MARK: - Killed Service Row (for restart)

/// Shows a recently killed service with Restart option
struct KilledServiceRow: View {
    let captured: ProcessController.CapturedCommand
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            // Stopped indicator
            Circle()
                .fill(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: DS.Spacing.xs) {
                    Text(captured.processName.isEmpty ? "Process" : captured.processName.prefix(1).uppercased() + captured.processName.dropFirst())
                        .font(.system(size: DS.Font.base, weight: .medium))
                        .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

                    Text(":\(captured.port)")
                        .font(.system(size: DS.Font.xs).monospacedDigit())
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                }

                Text("Stopped")
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
            }

            Spacer()

            HStack(spacing: DS.Spacing.sm) {
                Button(action: {
                    viewModel.dismissKilled(port: captured.port)
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                }
                .buttonStyle(.plain)
                .help("Dismiss")

                Button(action: {
                    viewModel.restartService(port: captured.port)
                }) {
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                        Text("Restart")
                            .font(.system(size: DS.Font.xs, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.sm)
                            .fill(DS.Brand.coral)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, DS.Spacing.sm + 2)
        .padding(.horizontal, DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .fill(AdaptiveColor.surface.resolve(for: colorScheme).opacity(0.5))
        )
    }
}
