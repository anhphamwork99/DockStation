import Foundation

/// Scans listening TCP ports via `lsof -iTCP -sTCP:LISTEN -P -n`
///
/// Architecture note:
/// - `-P` disables port name resolution (critical for performance)
/// - `-n` disables hostname resolution (critical for performance)
/// - Without these flags: 5-30s. With them: <200ms.
/// - Only shows current user's processes (no sudo required for personal dev tool)
actor PortScanner {

    /// Scan all listening TCP ports and return structured service info
    func scan() async -> [ServiceInfo] {
        guard let output = await runLsof() else { return [] }
        return parseLsofOutput(output)
    }

    /// Scan with port range filter
    func scan(portRange: ClosedRange<Int>?) async -> [ServiceInfo] {
        let all = await scan()
        guard let range = portRange else { return all }
        return all.filter { range.contains($0.port) }
    }

    // MARK: - Private

    private func runLsof() async -> String? {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-iTCP", "-sTCP:LISTEN", "-P", "-n", "-F", "pcnf"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            print("[PortScanner] lsof failed: \(error)")
            return nil
        }
    }

    /// Parse lsof -F output format
    ///
    /// -F flag outputs machine-readable format:
    /// p<PID>         — process ID
    /// c<command>     — command name
    /// f<fd>          — file descriptor
    /// n<name>        — network name (e.g., *:3000 or 127.0.0.1:3000)
    private func parseLsofOutput(_ output: String) -> [ServiceInfo] {
        var services: [ServiceInfo] = []
        var currentPID: Int32?
        var currentCommand: String?

        let lines = output.components(separatedBy: "\n")

        for line in lines {
            guard !line.isEmpty else { continue }

            let prefix = line.first!
            let value = String(line.dropFirst())

            switch prefix {
            case "p":
                currentPID = Int32(value)
                currentCommand = nil
            case "c":
                currentCommand = value
            case "n":
                // Parse network name: *:PORT or IP:PORT
                if let pid = currentPID,
                   let command = currentCommand,
                   let port = extractPort(from: value) {

                    // Get full command line via ps
                    let fullCommand = getFullCommand(pid: pid) ?? command

                    let service = ServiceInfo(
                        port: port,
                        pid: pid,
                        processName: command,
                        command: fullCommand,
                        user: NSUserName()
                    )

                    // Avoid duplicates (same port+pid)
                    if !services.contains(where: { $0.port == port && $0.pid == pid }) {
                        services.append(service)
                    }
                }
            default:
                break
            }
        }

        return services.sorted { $0.port < $1.port }
    }

    /// Extract port number from lsof network name
    /// Formats: "*:3000", "127.0.0.1:3000", "[::1]:3000"
    private func extractPort(from networkName: String) -> Int? {
        // Handle IPv6 [::]:port format
        if networkName.contains("]:") {
            let parts = networkName.components(separatedBy: "]:")
            if parts.count == 2 {
                return Int(parts[1])
            }
        }

        // Handle standard host:port format
        let parts = networkName.components(separatedBy: ":")
        if let lastPart = parts.last {
            return Int(lastPart)
        }

        return nil
    }

    /// Get full command line via `ps -p PID -o args=`
    /// Critical for restart functionality (Phase 4)
    private func getFullCommand(pid: Int32) -> String? {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "args="]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return output?.isEmpty == true ? nil : output
        } catch {
            return nil
        }
    }
}
