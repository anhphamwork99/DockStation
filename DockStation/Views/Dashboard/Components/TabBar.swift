import SwiftUI

/// Dashboard tab options (v1.1 UI-01, v1.2 bookmarks tab)
enum DashboardTab: String, CaseIterable {
    case running = "Running"
    case bookmarks = "Bookmarks"
    case stopped = "Stopped"
}

/// Tab bar with animated coral underline (v1.1 Component Spec §1)
///
/// Two text tabs with badge counts. Active tab has coral underline
/// that slides horizontally on switch.
struct DashboardTabBar: View {
    @Binding var activeTab: DashboardTab
    let runningCount: Int
    let bookmarkCount: Int
    let stoppedCount: Int
    @Environment(\.colorScheme) var colorScheme

    @Namespace private var underlineAnimation

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Tab.gap) {
                tabButton(.running, count: runningCount)
                tabButton(.bookmarks, count: bookmarkCount, icon: "star.fill")
                tabButton(.stopped, count: stoppedCount)
                Spacer()
            }
            .padding(.horizontal, DS.Spacing.lg)
            .frame(height: DS.Tab.height)

            // Bottom border
            Rectangle()
                .fill(AdaptiveColor.border.resolve(for: colorScheme))
                .frame(height: 1)
        }
    }

    // MARK: - Tab Button

    private func tabButton(_ tab: DashboardTab, count: Int, icon: String? = nil) -> some View {
        let isActive = activeTab == tab

        return Button(action: {
            withAnimation(DS.Motion.smooth) {
                activeTab = tab
            }
        }) {
            VStack(spacing: 0) {
                Spacer()

                // Label with badge
                HStack(spacing: DS.Spacing.xs) {
                    if let icon = icon {
                        Image(systemName: icon)
                            .font(.system(size: 10))
                            .foregroundColor(isActive ? DS.Brand.coral : AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    }
                    Text(tab.rawValue)
                        .font(.system(size: DS.Font.base, weight: isActive ? .medium : .regular))
                        .foregroundColor(isActive
                            ? AdaptiveColor.textPrimary.resolve(for: colorScheme)
                            : AdaptiveColor.textSecondary.resolve(for: colorScheme))

                    // Badge count
                    if tab == .stopped && count == 0 {
                        // Hide badge for stopped when 0
                    } else if tab == .bookmarks && count == 0 {
                        // Hide badge for bookmarks when 0
                    } else {
                        Text("(\(count))")
                            .font(.system(size: DS.Font.base))
                            .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    }
                }

                Spacer()

                // Coral underline (animated)
                if isActive {
                    Rectangle()
                        .fill(DS.Brand.coral)
                        .frame(height: DS.Tab.activeUnderlineHeight)
                        .matchedGeometryEffect(id: "tabUnderline", in: underlineAnimation)
                } else {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: DS.Tab.activeUnderlineHeight)
                }
            }
            .contentShape(Rectangle()) // ← Makes entire tab area clickable
            .padding(.horizontal, DS.Spacing.sm)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}
