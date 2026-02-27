import SwiftUI

/// Dashboard window — v1.1 Smart Service Manager
///
/// 2-tab layout (Running/Stopped) with category-grouped services.
/// Uses ServiceIntelligence data for categorization and friendly names.
struct DashboardView: View {
    var viewModel: ServiceListViewModel
    @Environment(\.colorScheme) var colorScheme

    @State private var activeTab: DashboardTab = .running
    @State private var expandedCategories: Set<ServiceCategory> = [.devServer, .mcp, .tools, .unknown]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // MARK: - Title Bar Area
            dashboardHeader

            // MARK: - Tab Bar (v1.1 UI-01)
            DashboardTabBar(
                activeTab: $activeTab,
                runningCount: viewModel.services.count,
                bookmarkCount: bookmarkedServices.count,
                stoppedCount: viewModel.killedServices.count
            )

            // MARK: - Tab Content
            switch activeTab {
            case .running:
                runningTab
            case .bookmarks:
                bookmarksTab
            case .stopped:
                stoppedTab
            }
        }
        .frame(
            minWidth: DS.Layout.dashboardMinWidth,
            minHeight: DS.Layout.dashboardMinHeight
        )
        .background(AdaptiveColor.background.resolve(for: colorScheme))
    }

    // MARK: - Header

    private var dashboardHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Dashboard")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                    .tracking(-0.3)

                Text(viewModel.statusText)
                    .font(.system(size: DS.Font.sm))
                    .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
            }

            Spacer()

            HStack(spacing: DS.Spacing.xs) {
                // Copy All as JSON (v1.2 EXPORT-01)
                CopyJSONButton {
                    if let json = ServiceInfo.toJSON(services: viewModel.services) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(json, forType: .string)
                    }
                }

                // Refresh button with scanning feedback
                RefreshButton(isScanning: viewModel.isScanning) {
                    viewModel.refreshNow()
                }

                // Settings button
                SettingsLink {
                    IconButtonLabel(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                .onHover { h in
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .help("Settings")
            }
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.vertical, DS.Spacing.lg)
    }

    // MARK: - Running Tab (UI-01, UI-02)

    private var runningTab: some View {
        Group {
            if viewModel.services.isEmpty {
                emptyRunningState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedCategories, id: \.self) { category in
                            let services = viewModel.groupedServices[category] ?? []
                            if !services.isEmpty {
                                categorySection(category: category, services: services)
                            }
                        }
                    }
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.bottom, DS.Spacing.xl)
                }
            }
        }
    }

    // MARK: - Bookmarks Tab (v1.2)

    /// All bookmarked services across categories
    private var bookmarkedServices: [ServiceInfo] {
        viewModel.services.filter { $0.isBookmarked }
    }

    private var bookmarksTab: some View {
        Group {
            if bookmarkedServices.isEmpty {
                emptyBookmarksState
            } else {
                ScrollView {
                    LazyVStack(spacing: DS.Card.gap) {
                        ForEach(bookmarkedServices) { service in
                            RunningServiceCard(service: service, viewModel: viewModel)
                        }
                    }
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.bottom, DS.Spacing.xl)
                }
            }
        }
    }
    // MARK: - Category Section (UI-02)

    private func categorySection(category: ServiceCategory, services: [ServiceInfo]) -> some View {
        VStack(spacing: DS.Category.bottomMargin) {
            CategoryHeader(
                title: category.rawValue,
                count: services.count,
                isExpanded: expandedBinding(for: category)
            )

            if expandedCategories.contains(category) {
                LazyVStack(spacing: DS.Card.gap) {
                    ForEach(services) { service in
                        RunningServiceCard(service: service, viewModel: viewModel)
                    }
                }
            }
        }
    }

    /// Binding helper for category expand/collapse state
    private func expandedBinding(for category: ServiceCategory) -> Binding<Bool> {
        Binding(
            get: { expandedCategories.contains(category) },
            set: { newValue in
                if newValue {
                    expandedCategories.insert(category)
                } else {
                    expandedCategories.remove(category)
                }
            }
        )
    }

    /// Categories sorted by display order, filtering out empty ones
    private var sortedCategories: [ServiceCategory] {
        ServiceCategory.allCases.sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: - Stopped Tab

    private var stoppedTab: some View {
        Group {
            if viewModel.killedServices.isEmpty {
                emptyStoppedState
            } else {
                ScrollView {
                    LazyVStack(spacing: DS.Spacing.sm) {
                        ForEach(Array(viewModel.killedServices.values), id: \.port) { captured in
                            StoppedServiceCard(captured: captured, viewModel: viewModel)
                        }
                    }
                    .padding(DS.Spacing.xl)
                }
            }
        }
    }

    // MARK: - Empty States

    private var emptyRunningState: some View {
        VStack(spacing: DS.Spacing.lg) {
            // Coral dot with subtle pulse
            StatusDot(isRunning: true)
                .scaleEffect(1.5)

            Text("No services detected")
                .font(.system(size: DS.Font.lg, weight: .medium))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

            Text("Services on ports 3000–9999 appear automatically.\nTry: npm start, python -m http.server, docker compose up")
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DS.Spacing.xl)
    }

    private var emptyStoppedState: some View {
        VStack(spacing: DS.Spacing.lg) {
            StatusDot(isRunning: false)
                .scaleEffect(1.5)

            Text("No recently stopped services")
                .font(.system(size: DS.Font.lg, weight: .medium))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

            Text("Stopped services appear here for quick restart")
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DS.Spacing.xl)
    }

    private var emptyBookmarksState: some View {
        VStack(spacing: DS.Spacing.lg) {
            Image(systemName: "star")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))

            Text("No bookmarked services")
                .font(.system(size: DS.Font.lg, weight: .medium))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

            Text("Star a service from the ⋯ menu to pin it here")
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DS.Spacing.xl)
    }
}
