import Foundation
import AppKit

/// Controls processes: kill, restart, and open in browser
///
/// Kill strategy:
/// 1. Send SIGTERM (graceful shutdown)
/// 2. Wait 2 seconds
/// 3. If still alive, send SIGKILL (force kill)
///
/// Restart strategy:
/// 1. Capture full command + working directory BEFORE kill
/// 2. After kill, user can request restart
/// 3. Re-launch via /bin/zsh -c "original command"
enum ProcessController {

    /// Captured command info for restart/display on stopped tab
    struct CapturedCommand {
        let command: String           // Full command line with args
        let workingDir: String?       // Working directory (if available)
        let processName: String       // For display purposes
        let port: Int                 // Which port it was on
        var containerName: String?    // Docker container name (nil for non-Docker)
        var isDocker: Bool { containerName != nil }
    }

    // MARK: - Command Capture

    /// Captures the full command line and working directory for a process
    /// Must be called BEFORE kill() — process must still be alive
    static func captureCommand(pid: Int32, processName: String = "", port: Int = 0) -> CapturedCommand? {
        guard let command = getFullCommandArgs(pid: pid) else { return nil }

        let workingDir = getWorkingDirectory(pid: pid)

        return CapturedCommand(
            command: command,
            workingDir: workingDir,
            processName: processName,
            port: port
        )
    }

    // MARK: - Kill

    /// Kill a process by PID
    /// Returns true if process was successfully terminated
    @discardableResult
    static func kill(pid: Int32) async -> Bool {
        // Step 1: SIGTERM (graceful)
        let termResult = Darwin.kill(pid, SIGTERM)

        if termResult != 0 {
            print("[ProcessController] SIGTERM failed for PID \(pid): \(errno)")
            return false
        }

        // Step 2: Wait for graceful shutdown
        try? await Task.sleep(for: .seconds(2))

        // Step 3: Check if still alive
        if Darwin.kill(pid, 0) == 0 {
            // Still alive → force kill
            print("[ProcessController] PID \(pid) still alive, sending SIGKILL")
            Darwin.kill(pid, SIGKILL)
            try? await Task.sleep(for: .milliseconds(500))
        }

        // Verify killed
        let isGone = Darwin.kill(pid, 0) != 0
        if isGone {
            print("[ProcessController] PID \(pid) terminated successfully")
        } else {
            print("[ProcessController] PID \(pid) could not be terminated")
        }

        return isGone
    }

    // MARK: - Docker Stop

    /// Stop a Docker container by port (CRITICAL: do NOT kill Docker daemon PID!)
    /// Returns (success, containerName) — containerName stored for restart
    static func stopDockerContainer(port: Int) async -> (success: Bool, containerName: String?) {
        guard let dockerCLI = resolveDockerCLI() else {
            print("[ProcessController] Docker CLI not found, cannot stop container on port \(port)")
            return (false, nil)
        }

        // Step 1: Find container name via docker ps --filter publish=PORT
        guard let containerName = getDockerContainerName(port: port, dockerCLI: dockerCLI) else {
            print("[ProcessController] No Docker container found for port \(port)")
            return (false, nil)
        }

        // Step 2: docker stop <container>
        let process = Process()
        let pipe = Pipe()
        process.executableURL = dockerCLI
        process.arguments = ["stop", containerName]
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()

            let success = process.terminationStatus == 0
            if success {
                print("[ProcessController] Docker container '\(containerName)' stopped (port \(port))")
            } else {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let err = String(data: data, encoding: .utf8) ?? "unknown error"
                print("[ProcessController] docker stop failed: \(err)")
            }
            return (success, containerName)
        } catch {
            print("[ProcessController] docker stop error: \(error)")
            return (false, containerName)
        }
    }

    /// Start a previously stopped Docker container
    @discardableResult
    static func startDockerContainer(name: String) async -> Bool {
        guard let dockerCLI = resolveDockerCLI() else { return false }

        let process = Process()
        process.executableURL = dockerCLI
        process.arguments = ["start", name]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let success = process.terminationStatus == 0
            print("[ProcessController] docker start \(name): \(success ? "OK" : "FAILED")")
            return success
        } catch {
            print("[ProcessController] docker start error: \(error)")
            return false
        }
    }

    /// Get Docker container name for a port
    private static func getDockerContainerName(port: Int, dockerCLI: URL) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = dockerCLI
        process.arguments = ["ps", "--filter", "publish=\(port)", "--format", "{{.Names}}"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let name = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (name?.isEmpty == true) ? nil : name
        } catch {
            return nil
        }
    }

    /// Dynamic Docker CLI resolution
    static func resolveDockerCLI() -> URL? {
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
        for path in [
            "/usr/local/bin/docker",
            "/opt/homebrew/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker"
        ] {
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }

    // MARK: - Restart

    /// Restarts a previously captured command
    /// Uses /bin/zsh -l -c to handle complex commands (npm, pipes, etc.)
    /// Login shell (-l) ensures PATH contains node/npm/python/etc.
    /// Fire-and-forget: does NOT wait for the command to exit
    @discardableResult
    static func restart(captured: CapturedCommand) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // -l = login shell (loads ~/.zshrc for PATH)
        // -c = execute command string
        process.arguments = ["-l", "-c", captured.command]

        // Set working directory if available
        if let dir = captured.workingDir {
            process.currentDirectoryURL = URL(fileURLWithPath: dir)
        }

        // Inherit environment variables (critical for dev tools)
        process.environment = ProcessInfo.processInfo.environment

        // Detach stdout/stderr so they don't block
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            print("[ProcessController] Restarted: \(captured.command) (PID: \(process.processIdentifier))")
            return true
        } catch {
            print("[ProcessController] Restart failed: \(error)")
            return false
        }
    }

    // MARK: - Browser

    /// Open a service's URL in the default browser
    static func openInBrowser(port: Int) {
        guard let url = URL(string: "http://localhost:\(port)") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Private Helpers

    /// Get full command line via `ps -p PID -o args=`
    private static func getFullCommandArgs(pid: Int32) -> String? {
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

    /// Get working directory via `lsof -p PID -d cwd -Fn`
    private static func getWorkingDirectory(pid: Int32) -> String? {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-p", "\(pid)", "-d", "cwd", "-Fn"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return nil }

            // Parse lsof -F output: lines starting with 'n' contain the path
            for line in output.components(separatedBy: "\n") {
                if line.hasPrefix("n") && !line.hasPrefix("n ") {
                    let path = String(line.dropFirst())
                    if !path.isEmpty && path != "/" {
                        return path
                    }
                }
            }
            return nil
        } catch {
            return nil
        }
    }
}
