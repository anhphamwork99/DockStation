import Foundation

/// Persistent service name registry (SR-01, SR-03)
/// File: ~/.dockstation/registry.json
///
/// Format (SR-03, extended v1.2 BOOK-03):
/// {
///   "services": {
///     "3000": {
///       "name": "Ghost CMS",
///       "source": "user",        // "user" | "agent" | "system"
///       "updatedAt": "2026-02-26T...",
///       "isBookmarked": true      // Optional — backward compatible
///     }
///   }
/// }
actor ServiceRegistry {

    static let shared = ServiceRegistry()

    private let registryURL: URL
    private var cache: RegistryData?

    struct RegistryEntry: Codable, Sendable {
        var name: String
        var source: String  // "user", "agent", or "system"
        var updatedAt: Date
        var isBookmarked: Bool?  // v1.2 — Optional for backward compat (BOOK-03)
    }

    struct RegistryData: Codable, Sendable {
        var services: [String: RegistryEntry]  // Key = port string
    }

    private init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent(".dockstation")
        registryURL = dir.appendingPathComponent("registry.json")
    }

    /// Read registry, create if not exists
    func load() -> RegistryData {
        if let cached = cache { return cached }

        guard FileManager.default.fileExists(atPath: registryURL.path) else {
            let empty = RegistryData(services: [:])
            cache = empty
            return empty
        }

        do {
            let data = try Data(contentsOf: registryURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let registry = try decoder.decode(RegistryData.self, from: data)
            cache = registry
            return registry
        } catch {
            print("[ServiceRegistry] Failed to load: \(error)")
            let empty = RegistryData(services: [:])
            cache = empty
            return empty
        }
    }

    /// Save a name for a port
    func saveName(port: Int, name: String, source: String = "user") {
        var registry = load()
        registry.services[String(port)] = RegistryEntry(
            name: name,
            source: source,
            updatedAt: Date()
        )
        cache = registry
        persist(registry)
    }

    /// Remove a name entry (revert to auto-detected)
    func removeName(port: Int) {
        var registry = load()
        registry.services.removeValue(forKey: String(port))
        cache = registry
        persist(registry)
    }

    /// Get name for a port
    func getName(port: Int) -> RegistryEntry? {
        let registry = load()
        return registry.services[String(port)]
    }

    /// Invalidate cache so next load() reads from disk
    func invalidateCache() {
        cache = nil
    }

    /// Toggle bookmark state for a service by its unique key
    func toggleBookmark(key: String) {
        var registry = load()
        if var entry = registry.services[key] {
            entry.isBookmarked = !(entry.isBookmarked ?? false)
            entry.updatedAt = Date()
            registry.services[key] = entry
        } else {
            // Create bookmark-only entry with NO name (preserve auto-detection)
            registry.services[key] = RegistryEntry(
                name: "",
                source: "bookmark",  // Mark as bookmark-only, not user/agent name
                updatedAt: Date(),
                isBookmarked: true
            )
        }
        cache = registry
        persist(registry)
    }

    /// Check if a service is bookmarked by its unique key
    func isBookmarked(key: String) -> Bool {
        let registry = load()
        return registry.services[key]?.isBookmarked ?? false
    }

    /// Legacy port-based bookmark toggle (delegates to key-based)
    func toggleBookmark(port: Int) {
        toggleBookmark(key: String(port))
    }

    /// Legacy port-based bookmark check (delegates to key-based)
    func isBookmarked(port: Int) -> Bool {
        isBookmarked(key: String(port))
    }

    /// Write to disk
    private func persist(_ registry: RegistryData) {
        do {
            let dir = registryURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(registry)
            try data.write(to: registryURL, options: .atomic)
        } catch {
            print("[ServiceRegistry] Failed to save: \(error)")
        }
    }
}
