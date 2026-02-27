import Foundation

/// MCP Server Monitor — reads Antigravity IDE config and checks process status (v1.2 MCP-01, MCP-02, MCP-05)
///
/// Pipeline: read config file → parse servers → check running processes → return [ServiceInfo]
/// Called by ServiceListViewModel alongside PortScanner in scan pipeline
///
/// Config file: ~/.gemini/antigravity/mcp_config.json
/// Polling: ViewModel calls scan() every ~30s (not every 3s port scan)
actor MCPMonitor {

    // MARK: - Config Models

    private struct MCPConfig: Codable {
        let mcpServers: [String: MCPServerEntry]?
    }

    private struct MCPServerEntry: Codable {
        let command: String
        let args: [String]?
        let env: [String: String]?
        let disabled: Bool?
        // disabledTools and other fields ignored via Codable defaults
    }

    // MARK: - Process Info

    private struct ProcessInfo {
        let pid: Int32
        let args: String  // Full command line from ps
    }

    // MARK: - Config Path

    private let configPath: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/antigravity/mcp_config.json")

    /// Last known modification date of config file (for change detection)
    private var lastConfigModDate: Date?

    // MARK: - Public API

    /// Scan MCP config and return ServiceInfo for each configured server
    func scan() async -> [ServiceInfo] {
        // 1. Read and parse config file
        guard let data = try? Data(contentsOf: configPath),
              let config = try? JSONDecoder().decode(MCPConfig.self, from: data),
              let servers = config.mcpServers else {
            return []
        }

        // Update last mod date
        if let attrs = try? FileManager.default.attributesOfItem(atPath: configPath.path),
           let modDate = attrs[.modificationDate] as? Date {
            lastConfigModDate = modDate
        }

        // 2. Get all running processes once (cache for all server checks)
        let runningProcesses = getRunningProcesses()

        // 3. Create ServiceInfo for each configured server
        var results: [ServiceInfo] = []
        for (name, entry) in servers {
            let fullCommand = buildCommandString(entry: entry)
            let matchedPID = findMatchingPID(entry: entry, processes: runningProcesses)
            let isDisabled = entry.disabled == true

            var service = ServiceInfo(
                port: 0,
                pid: matchedPID ?? 0,
                processName: entry.command,
                command: fullCommand,
                user: NSUserName()
            )
            service.category = .mcp
            service.isMCPService = true
            service.mcpServerName = name
            service.isDisabledMCP = isDisabled
            service.displayName = humanizeName(name)

            results.append(service)
        }

        return results.sorted { ($0.mcpServerName ?? "") < ($1.mcpServerName ?? "") }
    }

    /// Check if config file has changed since last read (MCP-05)
    func hasConfigChanged() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: configPath.path),
              let modDate = attrs[.modificationDate] as? Date else {
            return false
        }

        if let lastMod = lastConfigModDate, modDate <= lastMod {
            return false
        }

        return true
    }

    // MARK: - Private: Command String

    private func buildCommandString(entry: MCPServerEntry) -> String {
        ([entry.command] + (entry.args ?? [])).joined(separator: " ")
    }

    // MARK: - Private: Process Matching (MCP-02)

    /// Get all running processes via `ps -eo pid,args`
    private func getRunningProcesses() -> [ProcessInfo] {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-eo", "pid,args"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()

            // IMPORTANT: Read pipe BEFORE waitUntilExit() to avoid deadlock.
            // `ps -eo pid,args` can output >64KB (the pipe buffer size).
            // If we waitUntilExit() first, the child blocks writing to a full pipe → deadlock.
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            guard let output = String(data: data, encoding: .utf8) else { return [] }

            return parseProcessList(output)
        } catch {
            print("[MCPMonitor] ps failed: \(error)")
            return []
        }
    }

    /// Parse ps output into ProcessInfo array
    private func parseProcessList(_ output: String) -> [ProcessInfo] {
        output.components(separatedBy: "\n")
            .dropFirst() // Skip header line
            .compactMap { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return nil }

                // PID is the first whitespace-delimited token
                let parts = trimmed.split(separator: " ", maxSplits: 1)
                guard parts.count == 2,
                      let pid = Int32(parts[0]) else { return nil }

                let args = String(parts[1])
                return ProcessInfo(pid: pid, args: args)
            }
    }

    /// Find matching PID for an MCP server entry
    ///
    /// Process matching strategy:
    /// - "npx" commands: npx resolves to `node` at runtime → match by package name in args
    /// - "docker" commands: match by command + key args in process args
    /// - "node" commands: match by script path in args
    /// - Generic: check if command appears in process args
    private func findMatchingPID(entry: MCPServerEntry, processes: [ProcessInfo]) -> Int32? {
        let command = entry.command
        let args = entry.args ?? []

        for proc in processes {
            if matchesProcess(command: command, args: args, processArgs: proc.args) {
                return proc.pid
            }
        }
        return nil
    }

    /// Check if a running process matches the MCP server config
    private func matchesProcess(command: String, args: [String], processArgs: String) -> Bool {
        let procLower = processArgs.lowercased()

        switch command {
        case "npx":
            // npx resolves to node at runtime
            // Match by the package name (first non-flag arg)
            guard let rawPackage = args.first(where: { !$0.hasPrefix("-") }) else {
                return false
            }
            // Strip version tag: "@_davideast/stitch-mcp@latest" → "@_davideast/stitch-mcp"
            let packageWithoutVersion = rawPackage.replacingOccurrences(
                of: #"@[\w\.\-\*\^~>=<]+$"#,
                with: "",
                options: .regularExpression
            )
            // First try full package name (works for npm exec output)
            if procLower.contains(packageWithoutVersion.lowercased()) {
                return true
            }
            // Then try basename only: "@_davideast/stitch-mcp" → "stitch-mcp"
            // (works for resolved node binary paths)
            if let lastSlash = packageWithoutVersion.lastIndex(of: "/") {
                let basename = String(packageWithoutVersion[packageWithoutVersion.index(after: lastSlash)...])
                return procLower.contains(basename.lowercased())
            }
            return false

        case "docker":
            // Docker commands: match all relevant args
            // "docker mcp gateway run" → check "docker" in process AND all args present
            guard procLower.contains("docker") else { return false }
            return args.allSatisfy { arg in
                procLower.contains(arg.lowercased())
            }

        case "node":
            // Node scripts: match by script path
            guard let scriptPath = args.first else { return false }
            return procLower.contains(scriptPath.lowercased())

        default:
            // Generic: check if command name and first arg appear
            guard procLower.contains(command.lowercased()) else { return false }
            if let firstArg = args.first {
                return procLower.contains(firstArg.lowercased())
            }
            return true
        }
    }

    // MARK: - Private: Name Humanization

    /// Convert config key to human-readable name
    /// "docker-mcp-gateway" → "Docker MCP Gateway"
    /// "sequential-thinking" → "Sequential Thinking"
    /// "figma-console" → "Figma Console"
    private func humanizeName(_ configKey: String) -> String {
        let knownAcronyms: Set<String> = ["mcp", "ai", "api", "cli", "ui", "ux"]

        return configKey
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { word in
                let w = String(word).lowercased()
                if knownAcronyms.contains(w) {
                    return w.uppercased()
                }
                return w.prefix(1).uppercased() + w.dropFirst()
            }
            .joined(separator: " ")
    }
}
