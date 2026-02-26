import Foundation
import Darwin

/// Monitors CPU, RAM, and uptime for running processes via `proc_pidinfo`
///
/// Architecture:
/// - Uses `PROC_PIDTASKINFO` for CPU time + resident memory
/// - Uses `PROC_PIDTBSDINFO` for process start time (uptime)
/// - CPU % requires two samples: stores previous CPU time per PID
/// - Thread-safe via Swift actor isolation
actor ProcessMonitor {

    // MARK: - CPU Sampling State

    /// Previous CPU time samples for delta calculation
    private var previousSamples: [Int32: CPUSample] = [:]

    private struct CPUSample {
        let totalTime: UInt64      // user + system time in Mach ticks
        let wallTime: UInt64       // mach_absolute_time() at sample
    }

    // MARK: - Public API

    /// Enrich services with CPU%, RAM (MB), and uptime
    ///
    /// Call after each scan cycle. First call will return nil CPU
    /// (needs two samples for delta). RAM and uptime available immediately.
    func monitor(services: [ServiceInfo]) -> [ServiceInfo] {
        let processorCount = Double(ProcessInfo.processInfo.activeProcessorCount)
        var timebaseInfo = mach_timebase_info_data_t()
        mach_timebase_info(&timebaseInfo)
        let ticksToNanos = Double(timebaseInfo.numer) / Double(timebaseInfo.denom)

        var enriched: [ServiceInfo] = []

        for var service in services {
            // --- CPU + Memory via PROC_PIDTASKINFO ---
            var taskInfo = proc_taskinfo()
            let taskInfoSize = Int32(MemoryLayout<proc_taskinfo>.size)
            let taskResult = proc_pidinfo(
                service.pid,
                PROC_PIDTASKINFO,
                0,
                &taskInfo,
                taskInfoSize
            )

            if taskResult == taskInfoSize {
                // Memory: resident size → MB
                service.memoryMB = Double(taskInfo.pti_resident_size) / 1_048_576.0

                // CPU: calculate from time delta
                let currentTotalTime = taskInfo.pti_total_user + taskInfo.pti_total_system
                let currentWallTime = mach_absolute_time()

                if let previous = previousSamples[service.pid] {
                    let cpuDelta = Double(currentTotalTime - previous.totalTime)
                    let wallDelta = Double(currentWallTime - previous.wallTime) * ticksToNanos

                    if wallDelta > 0 {
                        // CPU time is in Mach absolute time units
                        let cpuPercent = (cpuDelta / wallDelta) * 100.0 / processorCount
                        service.cpuUsage = min(cpuPercent, 100.0) // Cap at 100%
                    }
                }
                // else: first sample, cpuUsage stays nil

                // Store sample for next delta
                previousSamples[service.pid] = CPUSample(
                    totalTime: currentTotalTime,
                    wallTime: currentWallTime
                )
            }

            // --- Uptime via PROC_PIDTBSDINFO ---
            var bsdInfo = proc_bsdinfo()
            let bsdInfoSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            let bsdResult = proc_pidinfo(
                service.pid,
                PROC_PIDTBSDINFO,
                0,
                &bsdInfo,
                bsdInfoSize
            )

            if bsdResult == bsdInfoSize {
                let startTimeSec = TimeInterval(bsdInfo.pbi_start_tvsec)
                if startTimeSec > 0 {
                    service.startTime = Date(timeIntervalSince1970: startTimeSec)
                }
            }

            enriched.append(service)
        }

        // Clean up stale PIDs (no longer in scan)
        let activePIDs = Set(services.map(\.pid))
        previousSamples = previousSamples.filter { activePIDs.contains($0.key) }

        return enriched
    }
}
