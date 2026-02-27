import AppKit

/// Favicon Fetcher (v1.2 ICON-02)
///
/// Asynchronously fetches favicons from running localhost web services.
/// Caches to memory + disk at ~/Library/Caches/DockStation/favicons/{port}.png
///
/// Used by ServiceIconView when no bundled icon is found for port-based services.
actor FaviconFetcher {

    static let shared = FaviconFetcher()

    /// In-memory cache: port → NSImage
    private var memoryCache: [Int: NSImage] = [:]

    /// Ports currently being fetched (prevent duplicate requests)
    private var pendingFetches: Set<Int> = []

    /// Cache directory
    private let cacheDir: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockStation/favicons")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Cache TTL: 24 hours
    private let cacheTTL: TimeInterval = 86400

    /// Request timeout
    private let requestTimeout: TimeInterval = 3

    // MARK: - Public API

    /// Get favicon for a port.
    /// Returns cached image immediately, or nil (and triggers async background fetch).
    func favicon(for port: Int) -> NSImage? {
        // 1. Check memory cache
        if let cached = memoryCache[port] {
            return cached
        }

        // 2. Check disk cache
        if let diskImage = loadFromDisk(port: port) {
            memoryCache[port] = diskImage
            return diskImage
        }

        // 3. Trigger async fetch (if not already pending)
        if !pendingFetches.contains(port) {
            pendingFetches.insert(port)
            Task { await fetchAndCache(port: port) }
        }

        return nil
    }

    /// Force re-fetch favicon for a port (ignores cache)
    func refresh(port: Int) async {
        memoryCache.removeValue(forKey: port)
        let file = cacheFile(for: port)
        try? FileManager.default.removeItem(at: file)
        await fetchAndCache(port: port)
    }

    /// Clear all cached favicons
    func clearCache() {
        memoryCache.removeAll()
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    // MARK: - Fetch Logic

    /// Fetch favicon from localhost:{port} and cache if successful
    private func fetchAndCache(port: Int) async {
        defer { pendingFetches.remove(port) }

        // Try common favicon paths in order
        let paths = ["/favicon.ico", "/favicon.png", "/favicon.svg"]

        for path in paths {
            guard let url = URL(string: "http://localhost:\(port)\(path)") else { continue }

            var request = URLRequest(url: url)
            request.timeoutInterval = requestTimeout

            do {
                let (data, response) = try await URLSession.shared.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse,
                      httpResponse.statusCode == 200,
                      data.count > 100,       // Minimum valid icon size
                      data.count < 500_000,   // Max 500KB sanity check
                      let image = NSImage(data: data),
                      image.isValid else {
                    continue
                }

                // Resize to 32x32 for consistent display
                let resized = resizeImage(image, to: NSSize(width: 32, height: 32))

                // Cache to memory + disk
                memoryCache[port] = resized
                saveToDisk(image: resized, port: port)
                return
            } catch {
                continue // Try next path
            }
        }

        // All paths failed — no favicon available for this port
    }

    // MARK: - Disk Cache

    private func cacheFile(for port: Int) -> URL {
        cacheDir.appendingPathComponent("\(port).png")
    }

    private func loadFromDisk(port: Int) -> NSImage? {
        let file = cacheFile(for: port)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }

        // Check TTL
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modDate = attrs[.modificationDate] as? Date,
              Date().timeIntervalSince(modDate) < cacheTTL else {
            // Expired — remove stale cache
            try? FileManager.default.removeItem(at: file)
            return nil
        }

        return NSImage(contentsOf: file)
    }

    private func saveToDisk(image: NSImage, port: Int) {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return
        }
        try? pngData.write(to: cacheFile(for: port))
    }

    // MARK: - Image Utilities

    private func resizeImage(_ image: NSImage, to size: NSSize) -> NSImage {
        let newImage = NSImage(size: size)
        newImage.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: size),
                   from: NSRect(origin: .zero, size: image.size),
                   operation: .sourceOver,
                   fraction: 1.0)
        newImage.unlockFocus()
        return newImage
    }
}
