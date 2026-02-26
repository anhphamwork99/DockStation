import Foundation

/// Service category for grouping in dashboard (SI-01)
enum ServiceCategory: String, Codable, CaseIterable, Sendable {
    case devServer = "Dev Servers"
    case docker = "Docker"
    case tools = "Tools"
    case unknown = "Other"

    /// Display order in dashboard (Dev Servers first, Docker last)
    var sortOrder: Int {
        switch self {
        case .devServer: return 0
        case .tools: return 1
        case .docker: return 2
        case .unknown: return 3
        }
    }
}
