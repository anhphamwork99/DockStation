import SwiftUI

/// Service icon with status dot overlay (v1.2 ICON-03)
///
/// Resolution priority:
/// 1. Bundled icon (matched by ServiceIconResolver)
/// 2. Cached favicon (for port-based web services, fetched by FaviconFetcher)
/// 3. SF Symbol fallback (per category)
///
/// Usage:
///   ServiceIconView(service: service, size: DS.Icon.dashboardSize)  // Dashboard
///   ServiceIconView(service: service, size: DS.Icon.menuBarSize)    // MenuBar
struct ServiceIconView: View {
    let service: ServiceInfo
    var size: CGFloat = DS.Icon.dashboardSize
    var showStatusDot: Bool = true
    @Environment(\.colorScheme) var colorScheme

    @State private var faviconImage: NSImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Main icon
            iconContent
                .frame(width: size, height: size)

            // Status dot overlay (bottom-right corner)
            if showStatusDot {
                statusDotOverlay
            }
        }
        .frame(width: size + 4, height: size + 4) // Extra space for dot overflow
        .task(id: service.serviceKey) {
            await loadFavicon()
        }
    }

    // MARK: - Icon Resolution (3-tier)

    @ViewBuilder
    private var iconContent: some View {
        if let bundledName = ServiceIconResolver.iconName(for: service) {
            // Tier 1: Bundled icon from Asset Catalog
            Image(bundledName)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else if let favicon = faviconImage {
            // Tier 2: Cached favicon from localhost
            Image(nsImage: favicon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        } else {
            // Tier 3: SF Symbol fallback
            Image(systemName: ServiceIconResolver.fallbackSymbol(for: service.category))
                .font(.system(size: size * 0.7, weight: .medium))
                .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
        }
    }

    // MARK: - Status Dot Overlay

    private var statusDotOverlay: some View {
        let isRunning = !service.isMCPService || service.pid > 0
        return Circle()
            .fill(isRunning ? DS.Status.running : DS.Status.stopped)
            .frame(width: DS.Icon.statusDotSize, height: DS.Icon.statusDotSize)
            .overlay(
                Circle()
                    .stroke(
                        AdaptiveColor.background.resolve(for: colorScheme),
                        lineWidth: 1.5
                    )
            )
            .offset(x: 2, y: 2)
    }

    // MARK: - Favicon Loading

    private func loadFavicon() async {
        // Only fetch favicon for port-based services (not MCP, port > 0)
        // AND only when no bundled icon matched (avoid unnecessary network calls)
        guard !service.isMCPService,
              service.port > 0,
              ServiceIconResolver.iconName(for: service) == nil else {
            return
        }

        // Check FaviconFetcher (may return cached immediately)
        if let cached = await FaviconFetcher.shared.favicon(for: service.port) {
            await MainActor.run {
                faviconImage = cached
            }
        }
    }
}
