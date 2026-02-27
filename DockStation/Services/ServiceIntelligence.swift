import Foundation

/// Service Intelligence Engine (SI-01→05, v1.2 bookmarks)
///
/// Pipeline: raw services → filter system → categorize → resolve names → load bookmarks
/// Called after PortScanner.scan() in ServiceListViewModel
actor ServiceIntelligence {

    private let registry = ServiceRegistry.shared

    // MARK: - Caches (performance optimization)

    /// Cached Docker CLI path (resolved once)
    private var cachedDockerCLI: URL?
    private var hasResolvedDockerCLI = false

    /// Cached Docker container data (refreshed every 30s)
    private var dockerNameCache: [Int: String] = [:]  // port → container name
    private var dockerImageCache: [Int: String] = [:]  // port → image
    private var dockerCacheTime: Date = .distantPast

    // MARK: - System Process Filter (SI-02)

    /// Process names that should be completely excluded
    private let systemProcessNames: Set<String> = [
        // IDE/Editor services
        "figma_agent", "Figma Helper", "FigmaAgent",
        "Code Helper", "code", "Electron",
        "Cursor Helper",
        // Language servers
        "gopls", "rust-analyzer", "typescript-language-server",
        "sourcekit-lsp", "clangd", "pylsp",
        // System services
        "rapportd", "ControlCenter", "sharingd",
        "WiFiAgent", "bluetoothd", "airportd",
    ]

    /// Commands that indicate system/internal processes
    private let systemCommandPatterns: [String] = [
        "/Applications/",
        "/System/",
        "com.apple.",
        ".vscode-server",
        "cursor-language-server",
        "Antigravity",
    ]

    // MARK: - Public Pipeline

    /// Main pipeline: filter → categorize → resolve names → load bookmarks
    func process(services: [ServiceInfo]) async -> [ServiceInfo] {
        var result = services

        // Step 1: Filter system processes (SI-02)
        result = filterSystemProcesses(result)

        // Step 2: Categorize (SI-01)
        result = categorize(result)

        // Step 2.5: Refresh Docker cache if stale (batch all Docker queries)
        await refreshDockerCacheIfNeeded(services: result)

        // Step 3: Resolve friendly names (SI-03, SI-04, SI-05)
        result = await resolveNames(result)

        // Step 4: Extract project paths
        result = extractProjectPaths(result)

        // Step 5: Load bookmark state (v1.2 BOOK-02)
        result = await loadBookmarkState(result)

        return result
    }

    /// Pre-fetch all Docker container names and images in 2 batch calls
    /// instead of 2 calls per Docker service per scan
    private func refreshDockerCacheIfNeeded(services: [ServiceInfo]) async {
        let dockerServices = services.filter { $0.category == .docker }
        guard !dockerServices.isEmpty else { return }

        // Refresh every 30s
        guard Date().timeIntervalSince(dockerCacheTime) > 30 else { return }

        guard let cli = getDockerCLI() else { return }

        // Batch: docker ps --format "{{.Ports}}\t{{.Names}}\t{{.Image}}"
        let process = Process()
        let pipe = Pipe()
        process.executableURL = cli
        process.arguments = ["ps", "--format", "{{.Ports}}\t{{.Names}}\t{{.Image}}"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return }

            var newNameCache: [Int: String] = [:]
            var newImageCache: [Int: String] = [:]

            for line in output.components(separatedBy: "\n") where !line.isEmpty {
                let parts = line.components(separatedBy: "\t")
                guard parts.count >= 3 else { continue }
                let portsStr = parts[0]
                let name = parts[1]
                let image = parts[2]

                // Parse port mappings: "0.0.0.0:3000->3000/tcp, ..." → extract host port
                for mapping in portsStr.components(separatedBy: ", ") {
                    if let arrowRange = mapping.range(of: "->"),
                       let colonRange = mapping.range(of: ":") {
                        let portStr = String(mapping[colonRange.upperBound..<arrowRange.lowerBound])
                        if let port = Int(portStr) {
                            newNameCache[port] = cleanDockerName(name)
                            newImageCache[port] = image
                        }
                    }
                }
            }

            dockerNameCache = newNameCache
            dockerImageCache = newImageCache
            dockerCacheTime = Date()
        } catch {}
    }

    /// Get Docker CLI (cached after first resolution)
    private func getDockerCLI() -> URL? {
        if hasResolvedDockerCLI { return cachedDockerCLI }
        cachedDockerCLI = resolveDockerCLI()
        hasResolvedDockerCLI = true
        return cachedDockerCLI
    }

    // MARK: - SI-02: System Process Filter

    private func filterSystemProcesses(_ services: [ServiceInfo]) -> [ServiceInfo] {
        services.filter { service in
            // NEVER filter MCP services — they're explicitly configured (v1.2 MCP)
            if service.isMCPService { return true }

            // NEVER filter Docker processes — they expose user container ports
            let isDocker = service.processName.lowercased().contains("docker") ||
                           service.command.lowercased().contains("docker") ||
                           service.processName.lowercased().contains("com.docker")
            if isDocker { return true }

            // Check process name blacklist
            if systemProcessNames.contains(service.processName) {
                return false
            }

            // Special handling for "node" — could be user dev server or IDE extension
            if service.processName == "node" {
                return !isSystemNodeProcess(service)
            }

            // Check command patterns
            for pattern in systemCommandPatterns {
                if service.command.contains(pattern) {
                    return false
                }
            }

            return true
        }
    }

    /// Node processes need special handling — some are user dev servers,
    /// some are IDE extensions
    private func isSystemNodeProcess(_ service: ServiceInfo) -> Bool {
        let systemNodePatterns = [
            ".vscode", "cursor", "/extensions/",
            "figma", "Antigravity", "copilot",
            "language-server", "lsp"
        ]
        return systemNodePatterns.contains { service.command.lowercased().contains($0.lowercased()) }
    }

    // MARK: - SI-01: Auto-Categorization

    private func categorize(_ services: [ServiceInfo]) -> [ServiceInfo] {
        services.map { var s = $0
            // MCP services already categorized by MCPMonitor (v1.2)
            if !s.isMCPService {
                s.category = detectCategory(s)
            }
            return s
        }
    }

    private func detectCategory(_ service: ServiceInfo) -> ServiceCategory {
        let cmd = service.command.lowercased()
        let name = service.processName.lowercased()

        // Docker detection
        if name.contains("docker") || name.contains("com.docker") ||
           cmd.contains("docker") || cmd.contains("containerd") {
            return .docker
        }

        // Dev server detection (common frameworks)
        let devServerPatterns = [
            "next", "nuxt", "vite", "webpack",
            "react-scripts", "vue-cli", "angular",
            "flask", "django", "uvicorn", "gunicorn",
            "rails", "puma", "thin",
            "express", "fastify", "nest",
            "hugo", "jekyll", "gatsby",
            "php -S", "artisan serve",
            "cargo run", "go run",
            "manage.py runserver",
            "server.js", "app.js", "index.js",
            "ghost"
        ]

        for pattern in devServerPatterns {
            if cmd.contains(pattern) { return .devServer }
        }

        // Tools detection (MCP servers, bridges, utilities)
        let toolPatterns = [
            "mcp", "bridge", "proxy",
            "ngrok", "localtunnel",
            "storybook", "chromatic",
            "redis", "postgres", "mysql", "mongo",
            "grafana", "prometheus"
        ]

        for pattern in toolPatterns {
            if cmd.contains(pattern) || name.contains(pattern) { return .tools }
        }

        // Default: dev server if it looks like a user process on a common port
        if service.port >= 3000 && service.port <= 9999 {
            return .devServer
        }

        return .unknown
    }

    // MARK: - SI-03, SI-04, SI-05: Name Resolution

    /// Priority chain (SI-05):
    /// 1. Registry (user edit) — source: "user"
    /// 2. Registry (agent) — source: "agent"
    /// 3. Docker container name (SI-04)
    /// 4. Path-based name (SI-03)
    /// 5. Process name fallback
    private func resolveNames(_ services: [ServiceInfo]) async -> [ServiceInfo] {
        var result: [ServiceInfo] = []
        for var service in services {
            // MCP services: name already set by MCPMonitor (v1.2)
            if service.isMCPService {
                result.append(service)
                continue
            }

            // Priority 1-2: Registry lookup (skip bookmark-only entries with empty name)
            if let entry = await registry.getName(port: service.port),
               !entry.name.isEmpty {
                service.displayName = entry.name
                service.isCustomName = (entry.source == "user")
                result.append(service)
                continue
            }

            // Priority 3: Docker container name
            if service.category == .docker {
                if let containerName = resolveDockerName(service) {
                    service.displayName = containerName
                    result.append(service)
                    continue
                }
            }

            // Priority 4: Path-based name
            if let pathName = resolvePathName(service) {
                service.displayName = pathName
                result.append(service)
                continue
            }

            // Priority 5: Process name fallback (handled by ServiceInfo.friendlyName)
            result.append(service)
        }
        return result
    }

    // MARK: - SI-04: Docker Container Name

    /// Resolve Docker container name for a port via cache (batch-loaded)
    private func resolveDockerName(_ service: ServiceInfo) -> String? {
        return dockerNameCache[service.port]
    }

    /// Clean Docker container names for display
    /// "ghost-dev" → "Ghost Dev"               (simple: keep full name)
    /// "ghost-ghost-1" → "Ghost"               (deduplicate: project=service)
    /// "myapp-web-1" → "Web"                   (compose: strip project prefix + replica)
    /// "redis" → "Redis"                       (single word: capitalize)
    /// "myapp_gateway_1" → "Gateway"           (underscore compose format)
    private func cleanDockerName(_ raw: String) -> String {
        // Normalize: replace underscores with hyphens
        let normalized = raw.replacingOccurrences(of: "_", with: "-")
        var parts = normalized.components(separatedBy: "-")

        // Remove trailing replica number (Docker Compose: -1, -2, etc.)
        if parts.count > 1, let last = parts.last, Int(last) != nil {
            parts.removeLast()
        }

        // Single word → just capitalize
        if parts.count == 1 {
            return humanize(parts[0])
        }

        // Deduplicate: "ghost-ghost" → "ghost"
        if parts.count == 2 && parts[0].lowercased() == parts[1].lowercased() {
            return humanize(parts[0])
        }

        // Compose pattern (≥2 parts): project-service → show "Service"
        // But if only 2 parts and they're different, show both: "Ghost Dev"
        if parts.count == 2 {
            return humanize(parts.joined(separator: " "))
        }

        // 3+ parts: strip first (project name), keep rest
        parts.removeFirst()
        return humanize(parts.joined(separator: " "))
    }

    /// Dynamic Docker CLI resolution (AGENTS.md lesson 3.1)
    private func resolveDockerCLI() -> URL? {
        // 1. Try `which docker`
        let which = Process()
        let pipe = Pipe()
        which.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        which.arguments = ["docker"]
        which.standardOutput = pipe
        which.standardError = FileHandle.nullDevice

        do {
            try which.run()
            which.waitUntilExit()
            if which.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let path = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !path.isEmpty {
                    return URL(fileURLWithPath: path)
                }
            }
        } catch {}

        // 2. Known paths fallback
        let knownPaths = [
            "/usr/local/bin/docker",
            "/opt/homebrew/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker"
        ]

        for path in knownPaths {
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }

        return nil
    }

    // MARK: - SI-03: Path-Based Name

    /// Extract friendly name from command path
    /// "/Users/anh/projects/ghost/node_modules/.bin/ghost" → "Ghost"
    /// "python /Users/anh/api-server/manage.py runserver" → "Api Server"
    private func resolvePathName(_ service: ServiceInfo) -> String? {
        let cmd = service.command

        // Strategy 1: Extract directory name from working path
        // Common patterns: /projects/NAME/..., /Development/NAME/..., ~/NAME/...
        let pathPatterns = [
            #"/projects/([^/]+)"#,
            #"/Development/([^/]+)"#,
            #"/Sites/([^/]+)"#,
            #"/workspace/([^/]+)"#,
            #"/home/[^/]+/([^/]+)"#
        ]

        for pattern in pathPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)),
               match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: cmd) {
                return humanize(String(cmd[range]))
            }
        }

        // Strategy 2: Use parent directory of the script
        // "node /path/to/my-app/server.js" → "My App"
        let scriptPattern = #"([\w.-]+)/(server|app|index|main)\.(js|ts|py|rb)"#
        if let regex = try? NSRegularExpression(pattern: scriptPattern),
           let match = regex.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: cmd) {
            return humanize(String(cmd[range]))
        }

        return nil
    }

    /// Extract project path for display
    private func extractProjectPaths(_ services: [ServiceInfo]) -> [ServiceInfo] {
        services.map { var s = $0
            // MCP services: no project path needed — command shown as subtitle (v1.2)
            if s.isMCPService {
                return s
            }
            if s.category == .docker {
                // Docker: show container image instead of Docker.app path
                s.projectPath = resolveDockerImage(s) ?? "Docker container"
            } else {
                s.projectPath = extractPath(from: s.command)
            }
            return s
        }
    }

    /// Resolve Docker container image for display (from cache)
    private func resolveDockerImage(_ service: ServiceInfo) -> String? {
        return dockerImageCache[service.port]
    }

    /// Extract meaningful path from command
    /// "node /Users/anh/projects/ghost/index.js" → "~/projects/ghost"
    private func extractPath(from command: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        // Find any path-like component in the command
        let parts = command.components(separatedBy: " ")
        for part in parts {
            if part.hasPrefix("/") || part.hasPrefix("~") {
                var path = part
                // Get directory (not the file)
                if path.contains(".") && !path.hasSuffix("/") {
                    path = (path as NSString).deletingLastPathComponent
                }
                // Replace home with ~
                if path.hasPrefix(home) {
                    path = "~" + path.dropFirst(home.count)
                }
                return path
            }
        }
        return nil
    }

    /// Convert kebab-case/snake_case to Title Case
    /// "my-app" → "My App", "ghost_cms" → "Ghost Cms"
    private func humanize(_ name: String) -> String {
        name.replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    // MARK: - v1.2 Bookmark Loading

    /// Load bookmark state from registry for each service
    private func loadBookmarkState(_ services: [ServiceInfo]) async -> [ServiceInfo] {
        var result: [ServiceInfo] = []
        for var service in services {
            service.isBookmarked = await registry.isBookmarked(key: service.serviceKey)
            result.append(service)
        }
        return result
    }
}
