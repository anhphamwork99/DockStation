import SwiftUI

/// v1.1 Running service card (Component Spec §3)
///
/// 3-zone layout with vertical alignment:
/// [●] Name              :port    [⋯]
///     ~/path/to/project  metrics
///
/// Port + metrics form a right-aligned VStack column
/// ⋯ menu is vertically centered on the card
/// Click card body → open in browser
/// Click name → rename
/// ⋯ → secondary actions
struct RunningServiceCard: View {
    let service: ServiceInfo
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false
    @State private var isEditing = false
    @State private var showStopAlert = false

    var body: some View {
        VStack(spacing: 0) {
            if isEditing {
                editingCard
            } else {
                normalCard
            }

            // v1.2 RESTART-06: Inline error banner
            if case .failed(let message) = restartState {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                        .font(.system(size: 11))
                    Text("Restart failed: \(message)")
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                        .lineLimit(2)
                    Spacer()
                    Button("Dismiss") {
                        viewModel.dismissRestartError(port: service.port)
                    }
                    .font(.system(size: DS.Font.xs))
                    .buttonStyle(.plain)
                    .foregroundColor(DS.Brand.coral)
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.xs)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// v1.2 RESTART-05: Current restart state for this service
    private var restartState: ServiceListViewModel.RestartState? {
        viewModel.restartingPorts[service.port]
    }

    /// Whether this service is currently being restarted
    private var isRestarting: Bool {
        if case .stopping = restartState { return true }
        if case .launching = restartState { return true }
        return false
    }

    // MARK: - Normal Card

    private var normalCard: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            // Status dot (MCP: running if pid > 0, pulsing if restarting)
            StatusDot(isRunning: !service.isMCPService || service.pid > 0)
                .opacity(isRestarting ? 0.5 : 1.0)
                .animation(isRestarting
                    ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                    : .default, value: isRestarting)

            // Left content: Name + Path
            VStack(alignment: .leading, spacing: 6) {
                // Name (click to rename — not for MCP)
                HStack(spacing: 4) {
                    // Bookmark indicator (non-interactive, v1.2)
                    if service.isBookmarked {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.yellow)
                    }

                    Text(service.friendlyName)
                        .font(.system(size: DS.Font.base, weight: .medium))
                        .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                        .lineLimit(1)
                        .onTapGesture {
                            if !service.isMCPService {
                                withAnimation(DS.Motion.easeOut) { isEditing = true }
                            }
                        }
                }

                Text(service.projectPath ?? service.command)
                    .font(.system(size: DS.Font.xs))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: DS.Spacing.lg)

            // Right column: Port + Metrics or MCP Status Badge
            if service.isMCPService {
                // v1.2 MCP card variant: status badge instead of port+metrics
                mcpStatusBadge
            } else {
                VStack(alignment: .trailing, spacing: 6) {
                    // Port badge (coral, prominent)
                    Text(service.portDisplay)
                        .font(.system(size: DS.Font.sm, weight: .medium).monospacedDigit())
                        .foregroundColor(DS.Brand.coral)

                    // Metrics cluster
                    HStack(spacing: 6) {
                        if let cpu = service.cpuUsage {
                            metricsText("CPU \(Int(cpu))%")
                        }
                        if let mem = service.memoryMB {
                            metricsText("\(Int(mem))MB")
                        }
                        if let uptime = service.uptimeDisplay {
                            metricsText(uptime)
                        }
                    }
                }
            }

            // ⋯ menu (vertically centered on card)
            moreMenu
                .opacity(isHovering ? 1 : 0.4)
                .animation(DS.Motion.easeOut, value: isHovering)
        }
        .padding(.vertical, DS.Spacing.md)
        .padding(.horizontal, DS.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(isHovering
                    ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                    : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            // MCP services: no browser to open (v1.2)
            if !service.isMCPService {
                viewModel.openInBrowser(service)
            }
        }
        .onHover { hovering in
            withAnimation(DS.Motion.easeOut) { isHovering = hovering }
            // No pointing hand for MCP (no click action)
            if !service.isMCPService {
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        // v1.2 MCP: dimmed opacity for disabled servers
        .opacity(service.isDisabledMCP ? 0.5 : 1.0)
        .alert("Stop \(service.friendlyName)?", isPresented: $showStopAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Stop", role: .destructive) {
                Task { await viewModel.confirmStop(service) }
            }
        } message: {
            Text("Port \(service.portDisplay) · PID \(service.pid)")
        }
    }

    // MARK: - Metrics Helper

    private func metricsText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: DS.Font.xs).monospacedDigit())
            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
    }

    // MARK: - MCP Status Badge (v1.2)

    @ViewBuilder
    private var mcpStatusBadge: some View {
        if service.isDisabledMCP {
            Text("disabled")
                .font(.system(size: DS.Font.xs, weight: .medium))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
        } else if service.pid > 0 {
            Text("running")
                .font(.system(size: DS.Font.xs, weight: .medium))
                .foregroundColor(DS.Status.running)
        } else {
            Text("stopped")
                .font(.system(size: DS.Font.xs, weight: .medium))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
        }
    }

    // MARK: - Bookmark Star (v1.2 BOOK-01)

    private var bookmarkStar: some View {
        Button(action: {
            viewModel.toggleBookmark(for: service)
        }) {
            Image(systemName: service.isBookmarked ? "star.fill" : "star")
                .font(.system(size: 11))
                .foregroundColor(service.isBookmarked
                    ? Color.yellow
                    : AdaptiveColor.textTertiary.resolve(for: colorScheme))
        }
        .buttonStyle(.plain)
        .onHover { h in
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help(service.isBookmarked ? "Remove bookmark" : "Bookmark")
    }

    // MARK: - Editing Card

    private var editingCard: some View {
        HStack(spacing: DS.Spacing.sm) {
            StatusDot(isRunning: true)
                .padding(.top, 2)

            InlineRenameField(
                currentName: service.friendlyName,
                onSave: { newName in
                    if newName.isEmpty {
                        viewModel.clearCustomName(port: service.port)
                    } else {
                        viewModel.renameService(port: service.port, name: newName)
                    }
                    withAnimation(DS.Motion.easeOut) { isEditing = false }
                },
                onCancel: {
                    withAnimation(DS.Motion.easeOut) { isEditing = false }
                }
            )

            Spacer()
        }
        .padding(.vertical, DS.Spacing.md)
        .padding(.horizontal, DS.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(AdaptiveColor.surface.resolve(for: colorScheme))
        )
    }

    // MARK: - More Menu (⋯)

    private var moreMenu: some View {
        Menu {
            if service.isMCPService {
                // v1.2 MCP-specific menu: bookmark + info only
                if !service.isDisabledMCP {
                    Button(action: {
                        viewModel.toggleBookmark(for: service)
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
                Text("Command: \(service.command)")
                if service.pid > 0 {
                    Text("PID: \(service.pid)")
                }
            } else {
                // Standard port-based service menu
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

                Divider()

                Button(action: {
                    withAnimation(DS.Motion.easeOut) { isEditing = true }
                }) {
                    Label("Rename", systemImage: "pencil")
                }

                Divider()

                Button(action: {
                    viewModel.toggleBookmark(for: service)
                }) {
                    Label(
                        service.isBookmarked ? "Remove Bookmark" : "Bookmark",
                        systemImage: service.isBookmarked ? "star.slash" : "star"
                    )
                }

                Divider()

                Text("PID: \(service.pid)")

                Divider()

                // v1.2 RESTART-01: Restart in Terminal (non-Docker only)
                Button(action: {
                    Task { await viewModel.restartServiceInTerminal(service) }
                }) {
                    Label("Restart in Terminal", systemImage: "arrow.counterclockwise")
                }
                .disabled(isRestarting)

                Button(role: .destructive, action: {
                    showStopAlert = true
                }) {
                    Label("Stop Process", systemImage: "stop.fill")
                }
                .disabled(isRestarting)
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
        .onHover { hovering in
            // Override card cursor for menu area
            if hovering { NSCursor.arrow.push() } else { NSCursor.pop() }
        }
    }
}
