import AppKit

/// Service Icon Resolver (v1.2 ICON-01)
///
/// Maps a ServiceInfo to the best available bundled icon.
/// Priority: bundled asset → (favicon handled by FaviconFetcher) → SF Symbol fallback
///
/// Used by ServiceIconView to determine which icon to display.
struct ServiceIconResolver {

    // MARK: - Known Service → Bundled Icon Mapping

    /// Keys are matched against: mcpServerName, processName, command (lowercase)
    /// Values are Asset Catalog image names in ServiceIcons group
    private static let knownIcons: [String: String] = [
        // Frameworks / Dev Servers
        "next": "icon-nextjs",
        "nuxt": "icon-nuxt",
        "vite": "icon-vite",
        "react": "icon-react",
        "vue": "icon-vue",
        "angular": "icon-angular",
        "svelte": "icon-svelte",
        // Backend
        "django": "icon-django",
        "flask": "icon-flask",
        "rails": "icon-rails",
        "express": "icon-express",
        "fastify": "icon-fastify",
        "nest": "icon-nestjs",
        // Databases & Infrastructure
        "docker": "icon-docker",
        "redis": "icon-redis",
        "postgres": "icon-postgresql",
        "mongo": "icon-mongodb",
        "mysql": "icon-mysql",
        "nginx": "icon-nginx",
        "grafana": "icon-grafana",
        // MCP / Tools
        "figma": "icon-figma",
        "figjam": "icon-figma",
        "github": "icon-github",
    ]

    // MARK: - Resolution

    /// Resolve bundled icon name for a service.
    /// Returns nil if no bundled icon matches — caller should try favicon or fallback.
    static func iconName(for service: ServiceInfo) -> String? {
        // Priority 1: Match by MCP server name (most specific for MCP services)
        if let mcpName = service.mcpServerName?.lowercased() {
            if let match = findMatch(in: mcpName) {
                return match
            }
        }

        // Priority 2: Match by process name
        let procName = service.processName.lowercased()
        if let match = findMatch(in: procName) {
            return match
        }

        // Priority 3: Match by full command
        let cmd = service.command.lowercased()
        if let match = findMatch(in: cmd) {
            return match
        }

        return nil
    }

    /// SF Symbol fallback based on service category
    static func fallbackSymbol(for category: ServiceCategory) -> String {
        switch category {
        case .devServer: return "globe"
        case .mcp:       return "puzzlepiece.extension.fill"
        case .docker:    return "shippingbox.fill"
        case .tools:     return "wrench.and.screwdriver.fill"
        case .unknown:   return "server.rack"
        }
    }

    // MARK: - Private

    /// Find first matching keyword in the given text
    private static func findMatch(in text: String) -> String? {
        for (keyword, iconName) in knownIcons {
            if text.contains(keyword) {
                // Validate that asset actually exists (handles missing icon files gracefully)
                if NSImage(named: iconName) != nil {
                    return iconName
                }
            }
        }
        return nil
    }
}
