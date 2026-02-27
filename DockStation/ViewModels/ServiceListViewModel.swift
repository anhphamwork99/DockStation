import Foundation
import SwiftUI
import Observation

/// Main ViewModel — drives both MenuBar popover and Dashboard views
///
/// Responsibilities:
/// - Periodic port scanning via PortScanner
/// - CPU/RAM/uptime monitoring via ProcessMonitor
/// - Diff detection (new ports, disappeared services)
/// - Process control delegation (kill, restart)
/// - Port range filtering (Settings-driven)
@MainActor
@Observable class ServiceListViewModel {
    // MARK: - Published State

    var services: [ServiceInfo] = []
    var isScanning = false
    var lastScanTime: Date?

    /// Service pending stop confirmation
    var confirmingStop: ServiceInfo? = nil

    /// Recently killed services available for restart
    var killedServices: [Int: ProcessController.CapturedCommand] = [:]
    // Key = port number (PID changes after restart)

    /// v1.2 RESTART-05: Active restart operations tracked by port
    var restartingPorts: [Int: RestartState] = [:]

    /// v1.2 RESTART-05: State machine for restart operations
    enum RestartState {
        case stopping       // SIGTERM sent, waiting for port release
        case launching      // Opening Terminal.app
        case completed      // Done — will be cleared after 3s
        case failed(String) // Error message
    }

    // MARK: - Settings (persisted via @AppStorage)

    @ObservationIgnored @AppStorage("portFilterEnabled") var portFilterEnabled = false
    @ObservationIgnored @AppStorage("portMin") var portMin = 3000
    @ObservationIgnored @AppStorage("portMax") var portMax = 9999
    @ObservationIgnored @AppStorage("scanInterval") var scanInterval: Double = 3.0
    @ObservationIgnored @AppStorage("notificationsEnabled") var notificationsEnabled = true

    // MARK: - Private

    private let scanner = PortScanner()
    private let monitor = ProcessMonitor()
    private let intelligence = ServiceIntelligence()
    private let mcpMonitor = MCPMonitor()
    nonisolated(unsafe) private var scanTask: Task<Void, Never>?
    private var previousServices: [ServiceInfo] = []
    private var hasCompletedInitialScan = false

    // v1.2 MCP: Poll MCP config every ~30s (not every 3s scan cycle)
    private var mcpScanCounter: Int = 0
    private var cachedMCPServices: [ServiceInfo] = []

    // MARK: - Computed

    var runningCount: Int {
        services.count
    }

    var statusText: String {
        switch runningCount {
        case 0: return "No services running"
        case 1: return "1 service running"
        default: return "\(runningCount) services running"
        }
    }

    /// v1.2: Services grouped by category, bookmarked first within each (BOOK-02)
    var groupedServices: [ServiceCategory: [ServiceInfo]] {
        let grouped = Dictionary(grouping: services, by: \.category)
        return grouped.mapValues { services in
            services.sorted { a, b in
                if a.isBookmarked != b.isBookmarked {
                    return a.isBookmarked  // bookmarked first
                }
                return false  // preserve scan order
            }
        }
    }

    /// Computed port range from Settings values
    private var activePortRange: ClosedRange<Int>? {
        guard portFilterEnabled else { return nil }
        let low = max(1, min(portMin, portMax))
        let high = min(65535, max(portMin, portMax))
        return low...high
    }

    // MARK: - Lifecycle

    init() {
        startScanning()
    }

    deinit {
        scanTask?.cancel()
    }

    // MARK: - Scanning

    func startScanning() {
        scanTask?.cancel()
        scanTask = Task {
            while !Task.isCancelled {
                await performScan()
                try? await Task.sleep(for: .seconds(scanInterval))
            }
        }
    }

    /// Restart scanning with current interval (call after settings change)
    func restartScanning() {
        startScanning()
    }

    func stopScanning() {
        scanTask?.cancel()
        scanTask = nil
    }

    /// Force an immediate scan
    func refreshNow() {
        Task {
            await performScan()
        }
    }

    private func performScan() async {
        isScanning = true

        // Step 1: Scan ports
        let scannedServices = await scanner.scan(portRange: activePortRange)

        // Step 1.5: MCP Server scan — every ~30s or on first scan (v1.2 MCP-01, MCP-05)
        mcpScanCounter += 1
        let mcpScanInterval = max(1, Int(30.0 / scanInterval))  // ~30s based on scan interval
        let mcpConfigChanged = await mcpMonitor.hasConfigChanged()
        let shouldScanMCP = mcpScanCounter >= mcpScanInterval || !hasCompletedInitialScan || mcpConfigChanged
        if shouldScanMCP {
            mcpScanCounter = 0
            cachedMCPServices = await mcpMonitor.scan()
        }

        // Step 2: Merge MCP + port services, then enrich with CPU/RAM/uptime
        let allServices = scannedServices + cachedMCPServices
        let enrichedServices = await monitor.monitor(services: allServices)

        // Step 3: Service Intelligence pipeline (v1.1)
        // Filter system processes → categorize → resolve friendly names
        let processedServices = await intelligence.process(services: enrichedServices)

        // Step 4: Diff detection (on processed services)
        let events = detectChanges(from: previousServices, to: processedServices)

        // Step 5: Route events to notifications (if enabled + not initial scan)
        if hasCompletedInitialScan && notificationsEnabled {
            for event in events {
                switch event {
                case .newPort(let service):
                    NotificationService.shared.notifyNewPort(service: service)
                case .serviceGone(let service):
                    NotificationService.shared.notifyServiceGone(service: service)
                case .portConflict(let port, let oldPID, let newPID):
                    NotificationService.shared.notifyPortConflict(port: port, oldPID: oldPID, newPID: newPID)
                }
            }
        }

        // Step 6: Update state
        previousServices = services
        services = processedServices
        lastScanTime = Date()
        isScanning = false
        hasCompletedInitialScan = true
    }

    // MARK: - Diff Detection

    private func detectChanges(from old: [ServiceInfo], to new: [ServiceInfo]) -> [ServiceEvent] {
        var events: [ServiceEvent] = []

        // New ports
        for service in new {
            if !old.contains(where: { $0.port == service.port }) {
                events.append(.newPort(service))
            }
        }

        // Disappeared services
        for service in old {
            if !new.contains(where: { $0.port == service.port }) {
                events.append(.serviceGone(service))
            }
        }

        // Port conflicts (same port, different PID)
        for newService in new {
            if let oldService = old.first(where: { $0.port == newService.port }),
               oldService.pid != newService.pid {
                events.append(.portConflict(
                    port: newService.port,
                    oldPID: oldService.pid,
                    newPID: newService.pid
                ))
            }
        }

        return events
    }

    // MARK: - Bookmarks (v1.2 BOOK-01)

    /// Toggle bookmark state for a service (uses serviceKey for MCP support)
    func toggleBookmark(for service: ServiceInfo) {
        Task {
            await ServiceRegistry.shared.toggleBookmark(key: service.serviceKey)
            // Update local state immediately for responsive UI
            if let idx = services.firstIndex(where: { $0.serviceKey == service.serviceKey }) {
                services[idx].isBookmarked.toggle()
            }
        }
    }

    /// Legacy port-based toggle (for non-MCP callers)
    func toggleBookmark(port: Int) {
        if let service = services.first(where: { $0.port == port && !$0.isMCPService }) {
            toggleBookmark(for: service)
        }
    }

    // MARK: - Actions

    /// Request stop confirmation for a service
    func requestStop(_ service: ServiceInfo) {
        confirmingStop = service
    }

    /// Cancel stop confirmation
    func cancelStop() {
        withAnimation(DS.Motion.easeOut) {
            confirmingStop = nil
        }
    }

    /// Confirm and execute stop — Docker-aware routing
    func confirmStop(_ service: ServiceInfo) async {
        confirmingStop = nil

        // Capture command BEFORE stopping (for stopped card display)
        var captured = ProcessController.captureCommand(
            pid: service.pid,
            processName: service.processName,
            port: service.port
        )

        var success = false

        if service.category == .docker {
            // Docker: use `docker stop <container>` (NEVER kill Docker daemon PID!)
            let result = await ProcessController.stopDockerContainer(port: service.port)
            success = result.success
            // Store container name for "Start Container" button
            captured?.containerName = result.containerName
        } else {
            // Non-Docker: kill PID
            success = await ProcessController.kill(pid: service.pid)
        }

        if success {
            // Store captured command for Stopped tab
            if let captured = captured {
                withAnimation(DS.Motion.easeOut) {
                    killedServices[service.port] = captured
                }
            }

            // Remove from list immediately (next scan will confirm)
            withAnimation(DS.Motion.easeOut) {
                services.removeAll { $0.port == service.port }
            }
        }

        // Force refresh after action
        await performScan()
    }

    /// v1.2 RESTART-01: Restart a running non-Docker service via Terminal.app
    /// Full flow: capture → kill → wait port → Terminal.app launch → verify scan → RUNNING
    /// Overall timeout: 15s (RESTART-05)
    func restartServiceInTerminal(_ service: ServiceInfo) async {
        let port = service.port

        // Guard: not Docker, not MCP, not already restarting
        guard service.category != .docker,
              !service.isMCPService,
              restartingPorts[port] == nil else { return }

        // Step 1: Capture command BEFORE kill
        guard let captured = ProcessController.captureCommand(
            pid: service.pid,
            processName: service.processName,
            port: service.port
        ) else {
            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .failed("Could not capture command")
            }
            return
        }

        // Wrap entire flow in 15s timeout (RESTART-05)
        let didComplete = await withTaskGroup(of: Bool.self) { group in
            // Main work
            group.addTask { @MainActor in
                await self.executeRestart(port: port, service: service, captured: captured)
                return true
            }
            // Timeout guard
            group.addTask {
                try? await Task.sleep(for: .seconds(15))
                return false
            }
            // First to finish wins
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }

        if !didComplete {
            // Timeout fired before restart completed
            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .failed("Restart timed out (15s)")
            }
        }
    }

    /// Internal: execute the restart sequence (called within timeout wrapper)
    @MainActor
    private func executeRestart(
        port: Int,
        service: ServiceInfo,
        captured: ProcessController.CapturedCommand
    ) async {
        // Step 2: Kill (SIGTERM → SIGKILL) — RESTART-03
        withAnimation(DS.Motion.easeOut) {
            restartingPorts[port] = .stopping
        }
        let killed = await ProcessController.kill(pid: service.pid)
        guard killed else {
            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .failed("Could not stop process")
            }
            return
        }

        // Step 3: Wait for port release (5s timeout)
        let released = await ProcessController.waitForPortRelease(port: port)
        if !released {
            print("[ViewModel] Port \(port) still bound, attempting restart anyway")
        }

        // Remove from running list (next scan confirms)
        withAnimation(DS.Motion.easeOut) {
            services.removeAll { $0.port == port }
        }

        // Step 4: Launch in Terminal (RESTART-02, RESTART-04)
        withAnimation(DS.Motion.easeOut) {
            restartingPorts[port] = .launching
        }
        let result = await ProcessController.restartInTerminal(captured: captured)

        switch result {
        case .success:
            // Step 5: Verify scan — wait for process to appear on port (RESTART-05)
            // Poll up to 5s for service to come back
            var verified = false
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(500))
                await performScan()
                if services.contains(where: { $0.port == port }) {
                    verified = true
                    break
                }
            }

            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .completed
                killedServices[port] = nil
            }

            if !verified {
                print("[ViewModel] Port \(port) not yet detected after restart — Terminal.app may still be starting")
            }

            // Auto-clear completed state after 3s
            Task {
                try? await Task.sleep(for: .seconds(3))
                await MainActor.run {
                    if case .completed = restartingPorts[port] {
                        withAnimation(DS.Motion.easeOut) {
                            restartingPorts[port] = nil
                        }
                    }
                }
            }
        case .failed(let error):
            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .failed(error.localizedDescription)
            }
        }
    }

    /// Restart a previously killed service via Terminal.app (Stopped tab)
    func restartService(port: Int) {
        guard let captured = killedServices[port] else { return }

        Task {
            withAnimation(DS.Motion.easeOut) {
                restartingPorts[port] = .launching
            }

            let result = await ProcessController.restartInTerminal(captured: captured)

            switch result {
            case .success:
                withAnimation(DS.Motion.easeOut) {
                    killedServices[port] = nil
                    restartingPorts[port] = .completed
                }
                // Auto-clear after 3s
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    await MainActor.run {
                        if case .completed = restartingPorts[port] {
                            withAnimation(DS.Motion.easeOut) {
                                restartingPorts[port] = nil
                            }
                        }
                    }
                }
            case .failed(let error):
                withAnimation(DS.Motion.easeOut) {
                    restartingPorts[port] = .failed(error.localizedDescription)
                }
            }

            try? await Task.sleep(for: .seconds(1))
            await performScan()
        }
    }

    /// Dismiss restart error state for a port (RESTART-06)
    func dismissRestartError(port: Int) {
        withAnimation(DS.Motion.easeOut) {
            restartingPorts[port] = nil
        }
    }

    /// Start a previously stopped Docker container
    func startDockerContainer(port: Int) {
        guard let captured = killedServices[port],
              let containerName = captured.containerName else { return }

        Task {
            let success = await ProcessController.startDockerContainer(name: containerName)
            if success {
                await MainActor.run {
                    withAnimation(DS.Motion.easeOut) {
                        killedServices[port] = nil
                    }
                }
                try? await Task.sleep(for: .seconds(2))
                await performScan()
            }
        }
    }

    /// Clear a killed service entry (dismiss without restarting)
    func dismissKilled(port: Int) {
        withAnimation(DS.Motion.easeOut) {
            killedServices[port] = nil
        }
    }

    /// Open service in browser
    func openInBrowser(_ service: ServiceInfo) {
        ProcessController.openInBrowser(port: service.port)
    }

    // MARK: - v1.1 Service Registry Actions

    /// Rename a service (saves to registry) (SR-02)
    func renameService(port: Int, name: String) {
        Task {
            await ServiceRegistry.shared.saveName(port: port, name: name, source: "user")
            await performScan()  // Refresh to pick up new name
        }
    }

    /// Clear custom name (revert to auto-detected) (SR-02)
    func clearCustomName(port: Int) {
        Task {
            await ServiceRegistry.shared.removeName(port: port)
            await performScan()  // Refresh to pick up auto name
        }
    }
}

