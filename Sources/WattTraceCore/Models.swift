import Foundation

/// Exact hardware telemetry from `AppleSmartBattery` via IOKit (zero sudo).
public struct BatterySnapshot: Codable, Sendable, Equatable {
    public let percent: Int
    public let isCharging: Bool
    public let externalConnected: Bool
    public let rawCurrentMah: Int
    public let rawMaxMah: Int
    public let designMah: Int
    public let cycleCount: Int
    public let voltageMv: Int
    /// Negative when discharging, positive when charging.
    public let amperageMa: Int
    /// Signed battery power in milliwatts (negative when discharging).
    public let batteryPowerMw: Int
    /// System load in milliwatts reported by AppleSmartBattery.
    public let systemLoadMw: Int
    /// Estimated minutes remaining (or -1 if unknown / charging).
    public let timeRemainingMin: Int
    /// Cumulative hardware discharge counter (unsigned 64-bit, may be 0 if unavailable).
    public let accumulatedDischargeRaw: UInt64
    /// Temperature in Celsius (0 if unavailable).
    public let temperatureC: Double

    public var healthPercent: Double {
        guard designMah > 0 else { return 0 }
        return (Double(rawMaxMah) / Double(designMah)) * 100.0
    }

    public var currentWh: Double {
        Double(rawCurrentMah) * Double(voltageMv) / 1_000_000.0
    }

    public var maxWh: Double {
        Double(rawMaxMah) * Double(voltageMv) / 1_000_000.0
    }

    public var dischargeWatts: Double {
        if batteryPowerMw < 0 {
            return Double(-batteryPowerMw) / 1000.0
        }
        if !externalConnected && systemLoadMw > 0 {
            return Double(systemLoadMw) / 1000.0
        }
        return 0
    }

    public init(
        percent: Int,
        isCharging: Bool,
        externalConnected: Bool,
        rawCurrentMah: Int,
        rawMaxMah: Int,
        designMah: Int,
        cycleCount: Int,
        voltageMv: Int,
        amperageMa: Int,
        batteryPowerMw: Int,
        systemLoadMw: Int,
        timeRemainingMin: Int,
        accumulatedDischargeRaw: UInt64,
        temperatureC: Double
    ) {
        self.percent = percent
        self.isCharging = isCharging
        self.externalConnected = externalConnected
        self.rawCurrentMah = rawCurrentMah
        self.rawMaxMah = rawMaxMah
        self.designMah = designMah
        self.cycleCount = cycleCount
        self.voltageMv = voltageMv
        self.amperageMa = amperageMa
        self.batteryPowerMw = batteryPowerMw
        self.systemLoadMw = systemLoadMw
        self.timeRemainingMin = timeRemainingMin
        self.accumulatedDischargeRaw = accumulatedDischargeRaw
        self.temperatureC = temperatureC
    }
}

/// Userspace Apple Silicon power rails via IOReport (`Energy Model`).
public struct PowerRails: Codable, Sendable, Equatable {
    public let cpuMw: Int
    public let gpuMw: Int
    public let aneMw: Int
    public let dramMw: Int
    public let available: Bool

    public var totalSocMw: Int { cpuMw + gpuMw + aneMw + dramMw }

    public static let unavailable = PowerRails(cpuMw: 0, gpuMw: 0, aneMw: 0, dramMw: 0, available: false)

    public init(cpuMw: Int, gpuMw: Int, aneMw: Int, dramMw: Int, available: Bool) {
        self.cpuMw = cpuMw
        self.gpuMw = gpuMw
        self.aneMw = aneMw
        self.dramMw = dramMw
        self.available = available
    }
}

/// Aggregated cumulative rusage counters for a grouped parent `.app` (or process name).
/// Note: matching Blood engine JSON schema (snake_case) for zero-friction decoding.
public struct AppCounterSample: Codable, Sendable, Equatable {
    public let app: String
    public let bundle_id: String
    public let pids: Int
    public let cpu_us: UInt64
    public let wakeups: UInt64
    public let disk_bytes: UInt64
    public let energy_nj: UInt64
    public let is_frontmost: Bool

    public init(
        app: String,
        bundle_id: String,
        pids: Int,
        cpu_us: UInt64,
        wakeups: UInt64,
        disk_bytes: UInt64,
        energy_nj: UInt64,
        is_frontmost: Bool
    ) {
        self.app = app
        self.bundle_id = bundle_id
        self.pids = pids
        self.cpu_us = cpu_us
        self.wakeups = wakeups
        self.disk_bytes = disk_bytes
        self.energy_nj = energy_nj
        self.is_frontmost = is_frontmost
    }
}

/// One telemetry snapshot line written to `samples.jsonl` and consumed by Blood `watttrace-engine`.
/// Field names match Blood's `@derive(std.Json)` struct verbatim.
public struct TelemetrySample: Codable, Sendable, Equatable {
    public let ts_ms: UInt64
    public let battery_pct: UInt64
    public let battery_mwh: UInt64
    public let max_mwh: UInt64
    public let design_mah: UInt64
    public let raw_max_mah: UInt64
    public let cycles: UInt64
    public let voltage_mv: UInt64
    public let system_load_mw: UInt64
    public let soc_cpu_mw: UInt64
    public let soc_gpu_mw: UInt64
    public let soc_ane_mw: UInt64
    public let external_connected: Bool
    public let is_charging: Bool
    public let is_idle: Bool
    public let is_sleeping: Bool
    public let front_app: String
    public let sleep_blockers: [String]
    public let apps: [AppCounterSample]

    public init(
        ts_ms: UInt64,
        battery_pct: UInt64,
        battery_mwh: UInt64,
        max_mwh: UInt64,
        design_mah: UInt64,
        raw_max_mah: UInt64,
        cycles: UInt64,
        voltage_mv: UInt64,
        system_load_mw: UInt64,
        soc_cpu_mw: UInt64,
        soc_gpu_mw: UInt64,
        soc_ane_mw: UInt64,
        external_connected: Bool,
        is_charging: Bool,
        is_idle: Bool,
        is_sleeping: Bool,
        front_app: String,
        sleep_blockers: [String],
        apps: [AppCounterSample]
    ) {
        self.ts_ms = ts_ms
        self.battery_pct = battery_pct
        self.battery_mwh = battery_mwh
        self.max_mwh = max_mwh
        self.design_mah = design_mah
        self.raw_max_mah = raw_max_mah
        self.cycles = cycles
        self.voltage_mv = voltage_mv
        self.system_load_mw = system_load_mw
        self.soc_cpu_mw = soc_cpu_mw
        self.soc_gpu_mw = soc_gpu_mw
        self.soc_ane_mw = soc_ane_mw
        self.external_connected = external_connected
        self.is_charging = is_charging
        self.is_idle = is_idle
        self.is_sleeping = is_sleeping
        self.front_app = front_app
        self.sleep_blockers = sleep_blockers
        self.apps = apps
    }
}

/// Output JSON produced by Blood `wellbeing-engine`.
public struct BloodReport: Codable, Sendable, Equatable {
    public struct AppRow: Codable, Sendable, Equatable, Identifiable {
        public let app: String
        public let active_ms: UInt64
        public let active_mwh: UInt64
        public let bg_mwh: UInt64
        public let total_mwh: UInt64
        public let share_pct_x10: UInt64
        public let is_burner: Bool?

        public var id: String { app }
        public var sharePercent: Double { Double(share_pct_x10) / 10.0 }
        public var totalWh: Double { Double(total_mwh) / 1000.0 }
        public var activeMinutes: Double { Double(active_ms) / 60_000.0 }
    }

    public struct TimelineSlot: Codable, Sendable, Equatable, Identifiable {
        public let ts_ms: UInt64
        public let app: String
        public let drain_uwh: UInt64
        public let is_sleeping: Bool

        public var id: UInt64 { ts_ms }
    }

    public struct BurnerAlert: Codable, Sendable, Equatable, Identifiable {
        public let app: String
        public let bg_mwh: UInt64
        public let reason: String

        public var id: String { app }
    }

    public let samples: UInt64
    public let intervals: UInt64
    public let session_ms: UInt64
    public let screen_on_ms: UInt64
    public let sleep_ms: UInt64
    public let total_drain_mwh: UInt64
    public let attributed_apps_mwh: UInt64
    public let display_system_mwh: UInt64
    public let sleep_drain_mwh: UInt64
    public let display_system_pct_x10: UInt64?
    public let sleep_drain_pct_x10: UInt64?
    public let conserved: Bool
    public let start_pct: UInt64
    public let end_pct: UInt64
    public let avg_watts_x100: UInt64
    public let daily_goal_min: UInt64?
    public let under_goal: Bool?
    public let focus_score: UInt64?
    public let top_blocker: String
    public let apps: [AppRow]
    public let burners: [BurnerAlert]?
    public let timeline: [TimelineSlot]?

    public var avgWatts: Double { Double(avg_watts_x100) / 100.0 }
    public var totalDrainWh: Double { Double(total_drain_mwh) / 1000.0 }
    public var displaySystemWh: Double { Double(display_system_mwh) / 1000.0 }
    public var sleepDrainWh: Double { Double(sleep_drain_mwh) / 1000.0 }
    public var displaySystemPercent: Double { Double(display_system_pct_x10 ?? 0) / 10.0 }
    public var sleepDrainPercent: Double { Double(sleep_drain_pct_x10 ?? 0) / 10.0 }
    public var focusScoreValue: Int { Int(focus_score ?? 100) }
    public var dailyGoalMinutes: Int { Int(daily_goal_min ?? 240) }
}
