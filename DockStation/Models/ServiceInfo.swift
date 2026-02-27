import Foundation

/// Represents a single service listening on a TCP port (or an MCP server, v1.2)
struct ServiceInfo: Identifiable, Equatable {
    let id: UUID = UUID()
    let port: Int
    let pid: Int32
    let processName: String   // Raw process name from lsof (e.g., "node")
    let command: String       // Full command line from ps
    let user: String          // Process owner

    // MARK: - Monitoring data (populated by ProcessMonitor, Phase 4)
    var cpuUsage: Double?     // CPU % (0-100)
    var memoryMB: Double?     // RSS in MB
    var startTime: Date?      // Process start time

    // MARK: - v1.1 Intelligence (populated by ServiceIntelligence)
    var category: ServiceCategory = .unknown
    var displayName: String?        // Resolved friendly name (nil = use fallback)
    var isCustomName: Bool = false   // True if name from registry (user edited)
    var projectPath: String?         // Extracted from command path
    var isSystemProcess: Bool = false // True = should be filtered out

    // MARK: - v1.2 Bookmarks
    var isBookmarked: Bool = false    // Populated by ServiceIntelligence from registry

    // MARK: - v1.2 MCP Monitoring (MCP-01, MCP-04)
    var isMCPService: Bool = false       // True for MCP services (port=0, config-based)
    var mcpServerName: String?           // Config key (e.g., "docker-mcp-gateway")
    var isDisabledMCP: Bool = false      // True if disabled:true in MCP config

    // MARK: - Derived

    /// v1.1 friendly name with priority chain (SI-05)
    /// Priority: displayName (from registry/docker/path) → capitalized process name
    var friendlyName: String {
        if let custom = displayName { return custom }
        return processName.prefix(1).uppercased() + processName.dropFirst()
    }

    /// Browser-openable URL for this service
    var localURL: URL? {
        URL(string: "http://localhost:\(port)")
    }

    /// Display string for the port
    var portDisplay: String {
        ":\(port)"
    }

    /// Uptime display (if startTime available)
    var uptimeDisplay: String? {
        guard let start = startTime else { return nil }
        let interval = Date().timeIntervalSince(start)
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    static func == (lhs: ServiceInfo, rhs: ServiceInfo) -> Bool {
        // MCP services identified by server name (no port)
        if lhs.isMCPService && rhs.isMCPService {
            return lhs.mcpServerName == rhs.mcpServerName
        }
        return lhs.port == rhs.port && lhs.pid == rhs.pid
    }
}

/// Service status for diff detection
enum ServiceEvent {
    case newPort(ServiceInfo)       // Port appeared in new scan
    case serviceGone(ServiceInfo)   // Port disappeared (crash/stop)
    case portConflict(port: Int, oldPID: Int32, newPID: Int32) // Same port, different PID
}
