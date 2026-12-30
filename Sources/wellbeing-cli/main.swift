import Foundation
import WattTraceCore

func printUsage() {
    print("""
    wellbeing — Mac Digital Wellbeing CLI (Swift 6.4 + Blood 0.0.27)

    Usage:
      wellbeing battery                        Live hardware battery & IOReport GPU rail
      wellbeing sample [--out PATH]            Capture one snapshot to JSONL (0600)
      wellbeing watch [SEC] [COUNT] [--out P]  Continuously record samples
      wellbeing report [--json|--md] [--log P] Run Blood attribution engine
      wellbeing assertions                     List sleep-preventing assertions
      wellbeing admin                          Show engine, storage & permission diagnostics
    """)
}

let args = Array(CommandLine.arguments.dropFirst())
let cmd = args.first ?? "battery"

switch cmd {
case "battery":
    let ioReport = IOReportReader()
    guard let batt = BatteryReader.read() else {
        fputs("error: failed to read AppleSmartBattery\n", stderr)
        exit(1)
    }
    let rails = ioReport.sample(warmupMs: 250)
    let screen = ScreenTimeReader.currentScreenState()
    let blockers = ScreenTimeReader.currentSleepBlockers()
    let state = batt.isCharging ? "Charging" : (batt.externalConnected ? "Plugged In (AC)" : "On Battery")
    let eta = batt.timeRemainingMin > 0 ? String(format: "%dh %02dm", batt.timeRemainingMin / 60, batt.timeRemainingMin % 60) : "—"

    print("Mac Digital Wellbeing — Live Hardware Telemetry (zero sudo)")
    print("───────────────────────────────────────────────────────────")
    print(String(format: "State:         %@ (%d%%)", state, batt.percent))
    print(String(format: "Power Draw:    %.2f W (%d mV, %d mA)", batt.dischargeWatts, batt.voltageMv, batt.amperageMa))
    print(String(format: "Capacity:      %d / %d mAh (%.2f / %.2f Wh)", batt.rawCurrentMah, batt.rawMaxMah, batt.currentWh, batt.maxWh))
    print(String(format: "Health:        %.1f%% of %d mAh design · %d cycles", batt.healthPercent, batt.designMah, batt.cycleCount))
    print(String(format: "ETA:           %@", eta))
    if rails.available {
        if rails.cpuMw > 0 {
            print(String(format: "SoC Rails:     CPU %.2f W · GPU %.2f W · ANE %.2f W (IOReport)", Double(rails.cpuMw)/1000, Double(rails.gpuMw)/1000, Double(rails.aneMw)/1000))
        } else {
            print(String(format: "SoC Rails:     GPU %.2f W (IOReport; CPU/ANE restricted without sudo)", Double(rails.gpuMw)/1000))
        }
    }
    print(String(format: "Front App:     %@ (idle: %.0fs, locked: %@)", screen.frontApp, screen.idleSeconds, screen.isScreenLocked ? "yes" : "no"))
    print("Sleep Block:   \(blockers.isEmpty ? "none" : blockers.joined(separator: ", "))")

case "admin":
    let engine = WattTraceStore.findEngineBinary()?.path ?? "NOT FOUND"
    let stats = WattTraceStore.storageStats()
    let battOk = BatteryReader.read() != nil
    let rails = IOReportReader().sample(warmupMs: 200)
    print("Mac Digital Wellbeing — Admin & Diagnostics")
    print("───────────────────────────────────────────")
    print("Blood Engine:  \(engine)")
    print("Data File:     \(WattTraceStore.defaultLogURL.path)")
    print("Storage:       \(stats.bytes) bytes · \(stats.lines) samples · perms \(stats.permsOctal)")
    print("Battery IOKit: \(battOk ? "OK" : "UNAVAILABLE")")
    print("IOReport GPU:  \(rails.available ? "OK (\(rails.gpuMw) mW)" : "UNAVAILABLE")")
    print("Permissions:   sudo=NO · Full Disk Access=NO · Accessibility=NO · Network=NONE")

case "assertions":
    let blockers = ScreenTimeReader.currentSleepBlockers()
    if blockers.isEmpty {
        print("No active sleep-preventing assertions.")
    } else {
        for b in blockers { print("- \(b)") }
    }

case "sample":
    var outURL = WattTraceStore.defaultLogURL
    if let idx = args.firstIndex(of: "--out"), idx + 1 < args.count {
        outURL = URL(fileURLWithPath: args[idx + 1])
    }
    let ioReport = IOReportReader()
    guard let s = WattTraceStore.collectSample(ioReport: ioReport, warmupMs: 250) else {
        fputs("error: failed to collect sample\n", stderr)
        exit(1)
    }
    do {
        try WattTraceStore.appendSample(s, to: outURL)
        print("Appended sample: \(s.battery_pct)% (\(s.battery_mwh) mWh, \(String(format: "%.2f", Double(s.system_load_mw)/1000)) W, front=\(s.front_app), apps=\(s.apps.count)) -> \(outURL.path)")
    } catch {
        fputs("error: \(error.localizedDescription)\n", stderr)
        exit(1)
    }

case "watch":
    let sec = args.count > 1 ? max(1, Double(args[1]) ?? 5.0) : 5.0
    let maxCount = args.count > 2 ? max(0, Int(args[2]) ?? 0) : 0
    var outURL = WattTraceStore.defaultLogURL
    if let idx = args.firstIndex(of: "--out"), idx + 1 < args.count {
        outURL = URL(fileURLWithPath: args[idx + 1])
    }
    let ioReport = IOReportReader()
    _ = ioReport.sample(warmupMs: 100)
    var taken = 0
    while maxCount == 0 || taken < maxCount {
        if let s = WattTraceStore.collectSample(ioReport: ioReport, warmupMs: 0) {
            do {
                try WattTraceStore.appendSample(s, to: outURL)
                taken += 1
                print(String(format: "[#%d] %llu%% · %llu mWh · %.2f W · GPU %.2f W · front=%@ · apps=%d",
                             taken, s.battery_pct, s.battery_mwh,
                             Double(s.system_load_mw)/1000.0,
                             Double(s.soc_gpu_mw)/1000.0,
                             s.front_app, s.apps.count))
                fflush(stdout)
            } catch {
                fputs("error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        if maxCount > 0 && taken >= maxCount { break }
        Thread.sleep(forTimeInterval: sec)
    }

case "report":
    var logURL = WattTraceStore.defaultLogURL
    if let idx = args.firstIndex(of: "--log"), idx + 1 < args.count {
        logURL = URL(fileURLWithPath: args[idx + 1])
    }
    let format: String
    if args.contains("--json") {
        format = "json"
    } else if args.contains("--md") {
        format = "md"
    } else {
        format = "text"
    }
    do {
        let output = try WattTraceStore.runEngine(logURL: logURL, format: format)
        print(output, terminator: "")
    } catch {
        fputs("error: \(error.localizedDescription)\n", stderr)
        exit(1)
    }

case "-h", "--help", "help":
    printUsage()

default:
    fputs("unknown command: \(cmd)\n", stderr)
    printUsage()
    exit(2)
}
