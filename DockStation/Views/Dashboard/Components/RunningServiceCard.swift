import SwiftUI

/// v1.1 Running service card (Component Spec §3)
///
/// 2-line card: friendly name + project path
/// Replaces v1.0 DashboardServiceCard
struct RunningServiceCard: View {
    let service: ServiceInfo
    @ObservedObject var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false
    @State private var isEditing = false

    var body: some View {
        if isEditing {
            editingCard
        } else {
            normalCard
        }
    }

    // MARK: - Normal Card

    private var normalCard: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            // Status dot
            StatusDot(isRunning: true)

            // Info columns
            VStack(alignment: .leading, spacing: DS.Card.gap) {
                // Line 1: Name + ✏️ + port + uptime
                HStack(spacing: DS.Spacing.sm) {
                    // Friendly name (clickable for rename)
                    Button(action: {
                        withAnimation(DS.Motion.easeOut) {
                            isEditing = true
                        }
                    }) {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(service.friendlyName)
                                .font(.system(size: DS.Font.base, weight: .medium))
                                .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                                .lineLimit(1)

                            // ✏️ custom name indicator
                            if service.isCustomName {
                                Text("✏️")
                                    .font(.system(size: 10))
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    // Port (coral, clickable)
                    Button(action: { viewModel.openInBrowser(service) }) {
                        Text(service.portDisplay)
                            .font(.system(size: DS.Font.sm).monospacedDigit())
                            .foregroundColor(DS.Brand.coral)
                    }
                    .buttonStyle(.plain)

                    // Uptime
                    if let uptime = service.uptimeDisplay {
                        Text(uptime)
                            .font(.system(size: DS.Font.xs).monospacedDigit())
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    }
                }

                // Line 2: Project path + ⋯ menu
                HStack {
                    Text(service.projectPath ?? service.command)
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    // ⋯ more menu (fade in on hover)
                    moreMenu
                        .opacity(isHovering ? 1 : 0)
                        .animation(DS.Motion.easeOut, value: isHovering)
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
            withAnimation(DS.Motion.easeOut) {
                isHovering = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }

    // MARK: - Editing Card (Inline Rename)

    private var editingCard: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            StatusDot(isRunning: true)

            InlineRenameField(
                currentName: service.friendlyName,
                onSave: { newName in
                    if newName.isEmpty {
                        viewModel.clearCustomName(port: service.port)
                    } else {
                        viewModel.renameService(port: service.port, name: newName)
                    }
                    withAnimation(DS.Motion.easeOut) {
                        isEditing = false
                    }
                },
                onCancel: {
                    withAnimation(DS.Motion.easeOut) {
                        isEditing = false
                    }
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
                withAnimation(DS.Motion.easeOut) {
                    isEditing = true
                }
            }) {
                Label("Rename", systemImage: "pencil")
            }

            Divider()

            // CPU/RAM/PID info (non-interactive)
            if let cpu = service.cpuUsage {
                Text("CPU: \(Int(cpu))%")
            }
            if let mem = service.memoryMB {
                Text("RAM: \(Int(mem))MB")
            }
            Text("PID: \(service.pid)")

            Divider()

            Button(role: .destructive, action: {
                viewModel.requestStop(service)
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
    }
}
