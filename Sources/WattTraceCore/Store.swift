import Darwin
import Foundation

/// Collects live samples, manages `samples.jsonl` (`0600`), and runs the Blood `wellbeing-engine`.
public enum WattTraceStore {
    public static var defaultDataDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/mac-digital-wellbeing", isDirectory: true)
    }

    public static var defaultLogURL: URL {
        defaultDataDir.appendingPathComponent("samples.jsonl")
    }

    public static func collectSample(ioReport: IOReportReader? = nil, warmupMs: UInt32 = 0) -> TelemetrySample? {
        guard let batt = BatteryReader.read() else { return nil }
        let rails = ioReport?.sample(warmupMs: warmupMs) ?? .unavailable
        let screen = ScreenTimeReader.currentScreenState()
        let apps = ProcessReader.readGroupedApps(frontmostPid: screen.frontPid, limit: 40)
        let blockers = ScreenTimeReader.currentSleepBlockers()

        let nowMs = UInt64(max(0, Date().timeIntervalSince1970 * 1000.0))
        let battMwh = UInt64(max(0, Int64(batt.rawCurrentMah) * Int64(batt.voltageMv) / 1000))
        let maxMwh = UInt64(max(0, Int64(batt.rawMaxMah) * Int64(batt.voltageMv) / 1000))
        let systemLoadMw = batt.batteryPowerMw < 0
            ? UInt64(-batt.batteryPowerMw)
            : UInt64(max(0, batt.systemLoadMw))

        return TelemetrySample(
            ts_ms: nowMs,
            battery_pct: UInt64(max(0, batt.percent)),
            battery_mwh: battMwh,
            max_mwh: maxMwh,
            design_mah: UInt64(max(0, batt.designMah)),
            raw_max_mah: UInt64(max(0, batt.rawMaxMah)),
            cycles: UInt64(max(0, batt.cycleCount)),
            voltage_mv: UInt64(max(0, batt.voltageMv)),
            system_load_mw: systemLoadMw,
            soc_cpu_mw: UInt64(max(0, rails.cpuMw)),
            soc_gpu_mw: UInt64(max(0, rails.gpuMw)),
            soc_ane_mw: UInt64(max(0, rails.aneMw)),
            external_connected: batt.externalConnected,
            is_charging: batt.isCharging,
            is_idle: screen.isIdle,
            is_sleeping: screen.isScreenLocked,
            front_app: screen.frontApp,
            sleep_blockers: blockers,
            apps: apps
        )
    }

    public static let maxLogBytes: UInt64 = 20 * 1024 * 1024 // 20 MB rotation cap

    public static func appendSample(_ sample: TelemetrySample, to url: URL = defaultLogURL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // Rotate when log exceeds 20 MB so long-running sampling never bloats disk.
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = (attrs[.size] as? NSNumber)?.uint64Value,
           size >= maxLogBytes {
            let rotated = url.appendingPathExtension("1")
            try? FileManager.default.removeItem(at: rotated)
            try? FileManager.default.moveItem(at: url, to: rotated)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var line = try encoder.encode(sample)
        line.append(0x0A) // '\n'

        // Use POSIX O_APPEND + 0600 so concurrent GUI and CLI appends never interleave.
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { close(fd) }
        try line.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var written = 0
            while written < raw.count {
                let n = write(fd, base.advanced(by: written), raw.count - written)
                if n < 0 {
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
                }
                written += n
            }
        }
    }

    /// Locates the compiled Blood `wellbeing-engine` binary next to the real (symlink-resolved)
    /// executable, inside the app bundle Resources, or in standard install locations.
    public static func findEngineBinary() -> URL? {
        let fm = FileManager.default
        let resolvedExe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let exeDir = resolvedExe.deletingLastPathComponent()
        var candidates: [URL] = [
            exeDir.appendingPathComponent("wellbeing-engine"),
            exeDir.appendingPathComponent("../Resources/wellbeing-engine").standardized,
        ]
        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("wellbeing-engine"))
        }
        candidates.append(contentsOf: [
            URL(fileURLWithPath: "/Applications/MacDigitalWellbeing.app/Contents/Resources/wellbeing-engine"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/MacDigitalWellbeing.app/Contents/Resources/wellbeing-engine"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/wellbeing-engine"),
            URL(fileURLWithPath: "/opt/homebrew/bin/wellbeing-engine"),
            URL(fileURLWithPath: "/usr/local/bin/wellbeing-engine"),
            URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("engine/wellbeing-engine"),
        ])
        for url in candidates where fm.isExecutableFile(atPath: url.path) {
            return url
        }
        return nil
    }

    public static func storageStats(for url: URL = defaultLogURL) -> (bytes: UInt64, lines: Int, permsOctal: String) {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path) else {
            return (0, 0, "—")
        }
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        let permsStr = String(format: "%04o", perms)
        let lines: Int
        if let content = try? String(contentsOf: url, encoding: .utf8) {
            lines = content.split(separator: "\n", omittingEmptySubsequences: true).count
        } else {
            lines = 0
        }
        return (size, lines, permsStr)
    }

    public static func clearLog(at url: URL = defaultLogURL) throws {
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    public static func runEngine(logURL: URL = defaultLogURL, format: String = "json") throws -> String {
        guard let engine = findEngineBinary() else {
            throw NSError(
                domain: "MacDigitalWellbeing",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "wellbeing-engine binary not found. Build it with: cd engine && blood build -o wellbeing-engine"]
            )
        }
        let task = Process()
        task.executableURL = engine
        task.arguments = [logURL.path, "--format", format]
        let out = Pipe()
        let err = Pipe()
        task.standardOutput = out
        task.standardError = err
        try task.run()
        let stdoutData = out.fileHandleForReading.readDataToEndOfFile()
        let stderrData = err.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            let msg = String(data: stderrData, encoding: .utf8) ?? "engine exited with status \(task.terminationStatus)"
            throw NSError(domain: "WattTrace", code: Int(task.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return String(data: stdoutData, encoding: .utf8) ?? ""
    }
}
