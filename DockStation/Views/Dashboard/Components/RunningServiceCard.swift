import SwiftUI

/// v1.1 Running service card (Component Spec §3)
///
/// Clean 2-line card with clear info/action separation:
/// Line 1:  [●] Name                    :port [⋯]
/// Line 2:      ~/path/to/project     CPU 5% · 120MB · 4h 26m
///
/// Click card body → open in browser
/// Click name → rename
/// ⋯ → secondary actions
struct RunningServiceCard: View {
    let service: ServiceInfo
    @ObservedObject var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false
    @State private var isEditing = false
    @State private var showStopAlert = false

    var body: some View {
        if isEditing {
            editingCard
        } else {
            normalCard
        }
    }

    // MARK: - Normal Card

    private var normalCard: some View {
        HStack(spacing: DS.Spacing.sm) {
            // Status dot
            StatusDot(isRunning: true)
                .padding(.top, 2)

            // Content area
            VStack(alignment: .leading, spacing: 6) {
                // LINE 1: Name ←→ :port [⋯]
                HStack(spacing: 0) {
                    // Name (click to rename)
                    Text(service.friendlyName)
                        .font(.system(size: DS.Font.base, weight: .medium))
                        .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                        .lineLimit(1)
                        .onTapGesture {
                            withAnimation(DS.Motion.easeOut) { isEditing = true }
                        }

                    if service.isCustomName {
                        Image(systemName: "pencil")
                            .font(.system(size: 8))
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                            .padding(.leading, 4)
                    }

                    Spacer(minLength: DS.Spacing.lg)

                    // Port badge (coral, prominent)
                    Text(service.portDisplay)
                        .font(.system(size: DS.Font.sm, weight: .medium).monospacedDigit())
                        .foregroundColor(DS.Brand.coral)
                        .padding(.trailing, DS.Spacing.sm)

                    // ⋯ menu
                    moreMenu
                        .opacity(isHovering ? 1 : 0.4)
                        .animation(DS.Motion.easeOut, value: isHovering)
                }

                // LINE 2: Path ←→ metrics
                HStack(spacing: DS.Spacing.sm) {
                    Text(service.projectPath ?? service.command)
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: DS.Spacing.sm)

                    // Metrics cluster (gray, separated by ·)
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
            viewModel.openInBrowser(service)
        }
        .onHover { hovering in
            withAnimation(DS.Motion.easeOut) { isHovering = hovering }
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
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
            Button(action: { viewModel.openInBrowser(service) }) {
                Label("Open in Browser", systemImage: "safari")
            }

            Button(action: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("localhost:\(service.port)", forType: .string)
            }) {
                Label("Copy Address", systemImage: "doc.on.doc")
            }

            Divider()

            Button(action: {
                withAnimation(DS.Motion.easeOut) { isEditing = true }
            }) {
                Label("Rename", systemImage: "pencil")
            }

            Divider()

            Text("PID: \(service.pid)")

            Divider()

            Button(role: .destructive, action: {
                showStopAlert = true
            }) {
                Label("Stop Process", systemImage: "stop.fill")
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
