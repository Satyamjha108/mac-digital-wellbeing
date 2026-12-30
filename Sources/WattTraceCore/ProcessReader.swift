import AppKit
import Darwin
import Foundation

/// Reads cumulative per-process resource usage via `proc_pid_rusage` (`RUSAGE_INFO_V4`)
/// and groups helper processes cleanly under their enclosing `.app` bundle (zero sudo).
public enum ProcessReader {
    private static let timebaseInfo: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    private static func machTicksToMicros(_ ticks: UInt64) -> UInt64 {
        guard timebaseInfo.denom > 0 else { return 0 }
        let nanos = (Double(ticks) * Double(timebaseInfo.numer)) / Double(timebaseInfo.denom)
        return UInt64(max(0, nanos / 1000.0))
    }

    /// Resolves a process executable path into a friendly parent app name + bundle ID.
    public static func groupIdentity(forPath path: String, fallbackName: String, runningApp: NSRunningApplication?) -> (app: String, bundleId: String) {
        if let runningApp, let name = runningApp.localizedName, !name.isEmpty {
            return (name, runningApp.bundleIdentifier ?? name)
        }
        if let range = path.range(of: ".app/") {
            let appBundlePath = String(path[..<range.upperBound].dropLast())
            let appURL = URL(fileURLWithPath: appBundlePath)
            let appName = appURL.deletingPathExtension().lastPathComponent
            // Walk up to the outermost `.app` if nested inside Helpers/Frameworks (e.g. Chrome Helper.app inside Google Chrome.app).
            var outer = appBundlePath
            var outerName = appName
            if let firstRange = path.range(of: ".app") {
                outer = String(path[..<firstRange.upperBound])
                outerName = URL(fileURLWithPath: outer).deletingPathExtension().lastPathComponent
            }
            let bundleId = Bundle(path: outer)?.bundleIdentifier ?? outerName
            return (outerName, bundleId)
        }
        return (fallbackName, fallbackName)
    }

    public static func readGroupedApps(frontmostPid: pid_t, limit: Int = 40) -> [AppCounterSample] {
        var runningByPid: [pid_t: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications {
            runningByPid[app.processIdentifier] = app
        }

        let estimatedCount = proc_listallpids(nil, 0)
        let capacity = max(512, Int(estimatedCount) * 2)
        var pids = [pid_t](repeating: 0, count: capacity)
        let byteCount = proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.stride))
        guard byteCount > 0 else { return [] }
        let count = Int(byteCount) / MemoryLayout<pid_t>.stride

        struct Acc {
            var bundleId: String
            var pids: Int = 0
            var cpuUs: UInt64 = 0
            var wakeups: UInt64 = 0
            var diskBytes: UInt64 = 0
            var energyNj: UInt64 = 0
            var isFrontmost: Bool = false
        }

        var grouped: [String: Acc] = [:]
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)

        for idx in 0..<count {
            let pid = pids[idx]
            if pid <= 0 { continue }

            var info = rusage_info_v6()
            let rc: Int32 = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rPtr in
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, rPtr)
                }
            }
            guard rc == 0 else { continue }

            let cpuUs = machTicksToMicros(info.ri_user_time &+ info.ri_system_time)
            let wakeups = info.ri_interrupt_wkups &+ info.ri_pkg_idle_wkups
            let diskBytes = info.ri_diskio_bytesread &+ info.ri_diskio_byteswritten
            let energyNj = info.ri_energy_nj &+ info.ri_penergy_nj

            // Skip completely dormant processes to keep snapshots compact.
            if cpuUs == 0 && wakeups == 0 && diskBytes == 0 && energyNj == 0 {
                continue
            }

            let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            let path: String
            if pathLen > 0 {
                let bytes = pathBuf.prefix(Int(pathLen)).map { UInt8(bitPattern: $0) }
                path = String(decoding: bytes, as: UTF8.self)
            } else {
                path = ""
            }
            let fallback = path.isEmpty
                ? "pid-\(pid)"
                : URL(fileURLWithPath: path).lastPathComponent

            let id = groupIdentity(forPath: path, fallbackName: fallback, runningApp: runningByPid[pid])
            var acc = grouped[id.app] ?? Acc(bundleId: id.bundleId)
            acc.pids += 1
            acc.cpuUs &+= cpuUs
            acc.wakeups &+= wakeups
            acc.diskBytes &+= diskBytes
            acc.energyNj &+= energyNj
            if pid == frontmostPid {
                acc.isFrontmost = true
            }
            grouped[id.app] = acc
        }

        return grouped
            .map { (app, acc) in
                AppCounterSample(
                    app: app,
                    bundle_id: acc.bundleId,
                    pids: acc.pids,
                    cpu_us: acc.cpuUs,
                    wakeups: acc.wakeups,
                    disk_bytes: acc.diskBytes,
                    energy_nj: acc.energyNj,
                    is_frontmost: acc.isFrontmost
                )
            }
            .sorted { lhs, rhs in
                if lhs.is_frontmost != rhs.is_frontmost { return lhs.is_frontmost }
                if lhs.cpu_us != rhs.cpu_us { return lhs.cpu_us > rhs.cpu_us }
                return lhs.wakeups > rhs.wakeups
            }
            .prefix(limit)
            .map { $0 }
    }
}
