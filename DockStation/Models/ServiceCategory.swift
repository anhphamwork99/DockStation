import Foundation

/// Service category for grouping in dashboard (SI-01, v1.2 MCP-03)
enum ServiceCategory: String, Codable, CaseIterable, Sendable {
    case devServer = "Dev Servers"
    case mcp = "MCP Servers"
    case docker = "Docker"
    case tools = "Tools"
    case unknown = "Other"

    /// Display order in dashboard (Dev Servers first, Other last)
    var sortOrder: Int {
        switch self {
        case .devServer: return 0
        case .mcp: return 1
        case .tools: return 2
        case .docker: return 3
        case .unknown: return 4
        }
    }
}
