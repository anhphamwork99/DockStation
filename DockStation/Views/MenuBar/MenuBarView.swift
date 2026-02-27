import SwiftUI

/// MenuBar popover content view — the primary surface (90% use case)
///
/// Layout:
/// ┌─────────────────────────────┐
/// │ Dock Station           ⚙    │ ← Header + Settings
/// │ 3 services running          │ ← Status
/// ├─────────────────────────────┤
/// │ ● Pinned App 1     :3000   │ ← Pinned services only
/// │ ● Pinned App 2     :8080   │
/// │ ● Pinned App 3     :5432   │
/// ├─────────────────────────────┤
/// │ ✕ Quit          Dashboard ↗ │ ← Footer
/// └─────────────────────────────┘
struct MenuBarView: View {
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.openWindow) var openWindow

    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // MARK: - Header
            header

            // MARK: - Service List (pinned services only)
            if pinnedServices.isEmpty {
                emptyState
            } else {
                serviceList
            }

            // MARK: - Footer
            footer
        }
        .frame(width: DS.Layout.popoverWidth)
        .background(AdaptiveColor.background.resolve(for: colorScheme))
    }

    // MARK: - Pinned Services

    private var pinnedServices: [ServiceInfo] {
        viewModel.services.filter { $0.isBookmarked }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Dock Station")
                    .font(.system(size: DS.Font.lg, weight: .semibold))
                    .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                    .tracking(-0.3)

                Text(viewModel.statusText)
                    .font(.system(size: DS.Font.sm))
                    .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
            }

            Spacer()

            // Settings (top-right)
            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() }
                else { NSCursor.pop() }
            }
            .help("Settings")
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.xl)
        .padding(.bottom, DS.Spacing.lg)
    }

    // MARK: - Service List

    private var serviceList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                // Pinned services only
                ForEach(pinnedServices) { service in
                    ServiceRowView(
                        service: service,
                        isConfirmingStop: viewModel.confirmingStop?.id == service.id,
                        viewModel: viewModel
                    )
                }
            }
            .padding(.horizontal, DS.Spacing.sm)
        }
        .frame(maxHeight: DS.Layout.popoverMaxHeight - 120) // Reserve space for header + footer
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "pin")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))

            Text("No pinned services")
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

            Text("Pin a service from Dashboard to see it here")
                .font(.system(size: DS.Font.xs))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.xl * 2)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            // Quit button (bottom-left, BG-03: essential for background-mode app)
            Button(action: {
                NSApplication.shared.terminate(nil)
            }) {
                Text("Quit")
                    .font(.system(size: DS.Font.sm))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() }
                else { NSCursor.pop() }
            }

            Spacer()

            // Dashboard link (bottom-right)
            Button(action: {
                dismiss()  // Close MenuBar popover
                openWindow(id: "dashboard")
                NSApp.activate(ignoringOtherApps: true)  // Bring dashboard to front
            }) {
                Text("Dashboard ↗")
                    .font(.system(size: DS.Font.sm))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.md)
                            .fill(AdaptiveColor.surface.resolve(for: colorScheme))
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() }
                else { NSCursor.pop() }
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.lg)
    }
}
