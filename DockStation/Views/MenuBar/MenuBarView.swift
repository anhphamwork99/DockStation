import SwiftUI

/// MenuBar popover content view — the primary surface (90% use case)
///
/// Layout:
/// ┌─────────────────────────────┐
/// │ Dock Station                │ ← Header
/// │ 3 services running          │ ← Status
/// ├─────────────────────────────┤
/// │ ● My Cool App      :3000   │ ← Service rows
/// │ ● API Server        :8080   │
/// │ ● Database          :5432   │
/// │ ○ Old App        [Restart]  │ ← Recently stopped
/// ├─────────────────────────────┤
/// │  ⚙ Settings    Dashboard ↗  │ ← Footer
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

            // MARK: - Service List
            if viewModel.services.isEmpty && viewModel.killedServices.isEmpty {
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

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Dock Station")
                .font(.system(size: DS.Font.lg, weight: .semibold))
                .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                .tracking(-0.3)

            Text(viewModel.statusText)
                .font(.system(size: DS.Font.sm))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.xl)
        .padding(.bottom, DS.Spacing.lg)
    }

    // MARK: - Service List

    private var serviceList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                // Running services
                ForEach(viewModel.services) { service in
                    ServiceRowView(
                        service: service,
                        isConfirmingStop: viewModel.confirmingStop?.id == service.id,
                        viewModel: viewModel
                    )
                }

                // Recently killed services (restart section)
                if !viewModel.killedServices.isEmpty {
                    Divider()
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.vertical, DS.Spacing.xs)

                    HStack {
                        Text("Recently Stopped")
                            .font(.system(size: DS.Font.xs, weight: .medium))
                            .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                            .textCase(.uppercase)
                            .tracking(0.5)
                        Spacer()
                    }
                    .padding(.horizontal, DS.Spacing.lg)

                    ForEach(Array(viewModel.killedServices.values), id: \.port) { captured in
                        KilledServiceRow(
                            captured: captured,
                            viewModel: viewModel
                        )
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.sm)
        }
        .frame(maxHeight: DS.Layout.popoverMaxHeight - 120) // Reserve space for header + footer
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))

            Text("No services detected")
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

            Text("Start a dev server to see it here")
                .font(.system(size: DS.Font.xs))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.xl * 2)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            // Settings link
            SettingsLink {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: "gear")
                        .font(.system(size: 11))
                    Text("Settings")
                        .font(.system(size: DS.Font.sm))
                }
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() }
                else { NSCursor.pop() }
            }

            Spacer()

            // Dashboard link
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

            // Quit button (BG-03: essential for background-mode app)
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
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.lg)
    }
}
