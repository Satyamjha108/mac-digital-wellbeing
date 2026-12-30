# WattTrace — Architecture & Build Plan

> **Exact Screen Time + Calibrated Per-App Battery Attribution for Apple Silicon Macs**
> Native Swift 6.4 (`IOKit` + `IOReport` + `proc_pid_rusage` + `NSWorkspace`) + **Blood `0.0.27`** verified attribution & analytics engine.

---

## 1. Benchmark & Ranked Teardown

| Tool | Score | What It Nails (Steal This) | Fatal Blind Spot (Fix This) |
| --- | :---: | --- | --- |
| **Activity Monitor (Energy)** | 5.5/10 | Zero setup, `12 hr Power`, wake/sleep flags | Abstract score (no `%`, Wh, mAh), resets on reboot, no Screen Time correlation |
| **macOS Battery Settings** | 5.5/10 | Clean built-in UI & 24h/10d chart | No iOS-style per-app `%` battery breakdown; coarse granularity |
| **coconutBattery** | 6.5/10 | Exact hardware health, mAh, cycle count, temp | Zero per-app drain tracking, zero Screen Time |
| **Stats (OSS)** | 7.0/10 | Free, lightweight menu bar, live W/CPU/RAM | Real-time only — no historical per-app battery drain attribution |
| **iStat Menus** | 7.2/10 | Polished menu bar graphs & "significant energy" list | Paid; dashboard-focused, not a calibrated Screen Time + battery-% logger |
| **AlDente / BatFi** | 7.0/10 | Charge limiting & battery lifespan care | Charging controller only; no app attribution or Screen Time |
| **`macmon` / `macpow`** | 7.5/10 | Sudo-free Apple Silicon `IOReport` power rails + process view | Terminal-only; no persistent session log, no Screen Time, no GUI |
| **WattTrace (ours)** | **Target: 9.0/10** | **Sudo-free hardware `mWh`/`W` + `IOReport` + exact foreground Screen Time + Blood-verified energy conservation + lightweight native menu bar app** | Pre-alpha Blood engine (local analytics only, zero crypto/network); per-app non-CPU/display power explicitly labeled as unattributed system baseline |

---

## 2. Platform Honesty & Energy Conservation Model

macOS does **not** expose separate physical watt-meters for display backlight, Wi-Fi radio, speakers, or shared DRAM per app. Any app claiming "exact per-app milliwatts down to 0.01 W" is fabricating precision.

WattTrace separates **exact hardware facts** from **calibrated attribution**:

1. **Exact (Zero-`sudo`, Hardware/OS):**
   - `AppleSmartBattery` (`IOKit`): `AppleRawCurrentCapacity` (mAh), `AppleRawMaxCapacity` (mAh), `DesignCapacity` (mAh), `CycleCount`, `Voltage` (mV), signed `InstantAmperage` (mA), signed `BatteryPower` (mW), `SystemLoad` (mW), `IsCharging`, `ExternalConnected`, `TimeRemaining`.
   - `IOReport` (userspace via `libIOReport.tbd`): Apple Silicon cluster power (`CPU`, `GPU`, `ANE`, `DRAM` when exposed by chip/OS).
   - `proc_pid_rusage` (`rusage_info_v4`): per-PID CPU user/system time (ns), `ri_interrupt_wkups`, `ri_pkg_idle_wkups`, `ri_diskio_bytesread` + `ri_diskio_byteswritten`, `ri_energy_nj` (when populated by kernel).
   - Foreground Screen Time: `NSWorkspace.shared.frontmostApplication` + `CGEventSource.secondsSinceLastEventType` (idle detection, zero Full Disk Access needed) + `IOPM` sleep/wake awareness.
   - Sleep Blockers: `pmset -g assertions` (`PreventUserIdleSystemSleep`, `PreventSystemSleep`, etc.).
2. **Calibrated Attribution (Blood Engine — Energy-Conserving):**
   - For each unplugged sampling interval `dt` with measured hardware discharge `ΔmWh > 0`:
     - Compute each grouped parent `.app`'s raw energy weight from `Δcpu_ns`, `Δwakeups`, `Δdisk_bytes`, and `Δenergy_nj` (calibrated against `IOReport` SoC watts when available).
     - Split `ΔmWh` into:
       - **Attributed App Active** (app was frontmost during Screen On)
       - **Attributed App Background** (app drew CPU/wakeups while not frontmost)
       - **Display & System (Unattributed Baseline)** (the honest remainder — backlight, Wi-Fi radio, kernel/windowserver base, idle floor — never hidden or faked!)
       - **Sleep Drain** (energy lost while screen off / system sleeping)
     - **Conservation Invariant (Property-Tested with `std.Tape`):**
       $$\sum \text{app\_mWh} + \text{display\_system\_mWh} + \text{sleep\_mWh} \equiv \Delta\text{mWh}$$
       Zero negative buckets, zero NaN/overflow, integer micro-Wh (`u64`) arithmetic.

---

## 3. Architecture (Dual-Engine: Swift + Blood)

```text
watttrace/
├── plan.md                          # This document
├── Package.swift                    # Swift 6.4 package (CLT-only, Swift Testing)
├── Sources/
│   ├── WattTraceCore/               # IOKit, IOReport, proc_pid_rusage, Screen Time, JSONL writer
│   ├── watttrace-cli/               # CLI sampler (`sample`, `daemon`, `report`, `battery`, `health`)
│   └── WattTraceBar/                # Minimal SwiftUI menu bar popover (<0.2% CPU)
├── Tests/
│   └── WattTraceCoreTests/          # Swift Testing (@Suite, @Test, #expect)
└── engine/                          # Blood 0.0.27 pure attribution & analytics engine
    ├── package.blood
    ├── main.blood                   # Reads JSONL via `needs { std.sys.Fs }`, writes JSON/text report
    ├── attribute.blood              # Energy-conserving integer mWh/uWh attribution + session rollups
    └── attribute_tests.blood        # Unit + `std.Tape` property tests + `std.sys.MemFs` tests
```

### Data Flow (Local-Only, Zero Network, Zero Telemetry)
- Swift collector writes compact newline-delimited JSON samples to `~/.local/share/watttrace/samples.jsonl` (only when on battery or state changes; configurable interval default 10s).
- `engine/watttrace-engine` (compiled Blood native binary) reads `samples.jsonl` and produces deterministic JSON/text reports consumed by both `watttrace-cli report` and `WattTraceBar`.
- Zero third-party dependencies in both Swift and Blood.

---

## 4. Security & Privacy Model
- 100% local — no network sockets, no cloud sync, no analytics.
- Zero `sudo` required, zero Full Disk Access (`knowledgeC.db` NOT touched), zero Accessibility/Input Monitoring permissions (uses `CGEventSourceSecondsSinceLastEventType(.combinedSessionState, .anyInputEventType)` which only returns idle seconds).
- App names & bundle IDs only — never records window titles, URLs, or keystrokes.
- Safe atomic file appends with user-only permissions (`0600`).

---

## 5. Verification Plan
1. `blood test` (unit + `MemFs` + `std.Tape` conservation property tests) + `blood check` + `blood lint` + `blood build` (`engine/watttrace-engine`).
2. `swift test` (Swift Testing) + `swift build -c release` (`watttrace-cli`, `WattTraceBar`).
3. Live run on this Apple Silicon MacBook: capture real unplugged battery samples (including `AppleSmartBattery`, `IOReport`, `proc_pid_rusage`, and foreground app), run `watttrace-engine` on the real `samples.jsonl`, and inspect exact output verifying 100% energy conservation and sensible numbers.
