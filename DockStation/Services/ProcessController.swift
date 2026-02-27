import Foundation
import AppKit

/// Result of a Terminal.app restart attempt
enum RestartResult {
    case success
    case failed(RestartError)
}

/// Errors that can occur during restart
enum RestartError: LocalizedError {
    case portStillBound
    case terminalLaunchFailed(String)
    case processNotFound
    case workingDirMissing(String)

    var errorDescription: String? {
        switch self {
        case .portStillBound:
            return "Port is still in use after stopping"
        case .terminalLaunchFailed(let detail):
            return "Could not open Terminal: \(detail)"
        case .processNotFound:
            return "Process not found"
        case .workingDirMissing(let path):
            return "Directory not found: \(path)"
        }
    }
}

/// Controls processes: kill, restart, and open in browser
///
/// Kill strategy:
/// 1. Send SIGTERM (graceful shutdown)
/// 2. Wait 2 seconds
/// 3. If still alive, send SIGKILL (force kill)
///
/// Restart strategy (v1.2):
/// 1. Capture full command + working directory BEFORE kill
/// 2. Kill process gracefully (SIGTERM → SIGKILL)
/// 3. Wait for port release
/// 4. Open Terminal.app with original command via NSAppleScript
/// 5. Login shell (/bin/zsh -l -c) ensures shell env (nvm, rbenv, etc.)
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
        process.terminationHandler = { _ in } // Prevent zombie (P1)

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
        process.terminationHandler = { _ in } // Prevent zombie (P1)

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

    // MARK: - Restart via Terminal.app (v1.2 RESTART-02)

    /// Restarts a captured command by opening Terminal.app via AppleScript.
    /// Login shell (/bin/zsh -l -c) ensures nvm, rbenv, pyenv, Homebrew PATH loaded.
    /// User sees the process output in a real Terminal window.
    static func restartInTerminal(captured: CapturedCommand) async -> RestartResult {
        return await restartInTerminal(command: captured.command, workingDir: captured.workingDir)
    }

    /// Opens Terminal.app with the given command using a temp script file
    /// and /usr/bin/osascript (more reliable than NSAppleScript from background threads).
    static func restartInTerminal(command: String, workingDir: String?) async -> RestartResult {
        // Validate working directory if provided
        if let dir = workingDir {
            if !FileManager.default.fileExists(atPath: dir) {
                print("[ProcessController] Working directory missing: \(dir)")
                return .failed(.workingDirMissing(dir))
            }
        }

        // Write temp script with the exact command (avoids all escaping issues)
        let scriptFile = "/tmp/dockstation-restart-\(UUID().uuidString.prefix(8)).sh"

        var scriptContent = "#!/bin/zsh\n"
        scriptContent += "# DockStation restart script\n"
        if let dir = workingDir {
            scriptContent += "cd \"\(dir)\"\n"
        }
        scriptContent += "\(command)\n"

        do {
            try scriptContent.write(toFile: scriptFile, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: scriptFile
            )
        } catch {
            print("[ProcessController] Failed to write restart script: \(error)")
            return .failed(.terminalLaunchFailed("Could not create restart script"))
        }

        print("[ProcessController] Script written to: \(scriptFile)")
        print("[ProcessController] Script content:\n\(scriptContent)")

        // Use /usr/bin/osascript binary (reliable from any thread)
        let appleScript = """
        tell application "Terminal"
            activate
            do script "\(scriptFile)"
        end tell
        """

        let process = Process()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", appleScript]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()

            if process.terminationStatus != 0 {
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown error"
                print("[ProcessController] osascript error: \(errMsg)")
                return .failed(.terminalLaunchFailed(errMsg))
            }
        } catch {
            print("[ProcessController] Failed to launch osascript: \(error)")
            return .failed(.terminalLaunchFailed(error.localizedDescription))
        }

        // Clean up script after delay
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
            try? FileManager.default.removeItem(atPath: scriptFile)
        }

        print("[ProcessController] Launched in Terminal: \(command)")
        return .success
    }

    // MARK: - Port Release (RESTART-03)

    /// Wait for a port to be released after killing a process.
    /// Polls lsof every 500ms until port is free or timeout reached.
    /// Uses -P -n flags (CRITICAL — without these, lsof is 5-30s slow due to DNS lookup)
    static func waitForPortRelease(port: Int, timeout: TimeInterval = 5.0) async -> Bool {
        let start = Date()

        while Date().timeIntervalSince(start) < timeout {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            process.arguments = ["-i", ":\(port)", "-P", "-n", "-t"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { _ in }

            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                if output.isEmpty {
                    print("[ProcessController] Port \(port) released")
                    return true
                }
            } catch {
                // lsof failed — assume port is free
                return true
            }

            try? await Task.sleep(for: .milliseconds(500))
        }

        print("[ProcessController] Port \(port) still bound after \(timeout)s timeout")
        return false
    }

    // MARK: - AppleScript Helpers

    /// Escape string for embedding in AppleScript double-quoted string literal
    private static func escapeForAppleScript(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// Escape string for use inside single-quoted shell argument
    /// Single quotes in shell: close quote, add escaped quote, reopen: '...'\''..'  
    private static func escapeForSingleQuoteShell(_ string: String) -> String {
        string.replacingOccurrences(of: "'", with: "'\\''")
    }

    /// Escape path for shell (wrap in double quotes, escape special chars)
    private static func escapeForShell(_ path: String) -> String {
        let escaped = path
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "$", with: "\\$")
            .replacingOccurrences(of: "`", with: "\\`")
        return "\"\(escaped)\""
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
