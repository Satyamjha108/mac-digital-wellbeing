<div align="center">

# Mac Digital Wellbeing

**Exact foreground Screen Time + calibrated nanojoule battery attribution for Apple Silicon.**  
Built with **Swift 6.4** + **Blood `0.0.27`** (native `747 KB` engine + **`2.0 KB` gzipped WASM32 widget**).

[![Website](https://img.shields.io/badge/Live_Site-satyamkumar.me-10B981?style=flat-square)](https://satyamkumar.me/mac-digital-wellbeing/)
[![Blood](https://img.shields.io/badge/Engine-Blood_0.0.27-8B5CF6?style=flat-square)](https://github.com/anomalyco/blood)
[![License](https://img.shields.io/badge/License-MIT-06B6D4?style=flat-square)](LICENSE)

</div>

---

## Why Mac Digital Wellbeing?

iPhone gives you Screen Time + exact per-app battery %. Mac gives you an abstract "Energy Impact" score that resets on reboot. **Mac Digital Wellbeing** closes the gap — **zero `sudo`, zero Full Disk Access, zero cloud, zero Electron bloat**.

### Dual-Engine Architecture (Small, Fast & Honest)
| Layer | Stack | Size | Responsibility |
| --- | --- | ---: | --- |
| **Menu Bar App & Collector** | Native **Swift 6.4** + SwiftUI | Lean native | `IOKit` (`AppleSmartBattery`), userspace `IOReport` GPU rail, `proc_pid_rusage(RUSAGE_INFO_V6)` kernel nanojoules, `NSWorkspace` Screen Time, `pmset` sleep blockers, **4 tabs (Overview · Battery · Focus · Admin)** |
| **Attribution Engine** | **Blood `0.0.27`** (`engine/`) | **747 KB** arm64 | Strictly energy-conserving integer math (`uWh`), timeline buckets, background-burner alerts, Focus Score, Markdown/JSON export, `std.sys.MemFs` tests, **`std.Tape` property tests** |
| **Live Web Widget** | **Blood `0.0.27` WASM32** (`engine/wasm/`) | **4.3 KB** (2.0 KB gz) | Freestanding, zero-import WebAssembly powering the live Conservation Simulator on [satyamkumar.me/mac-digital-wellbeing](https://satyamkumar.me/mac-digital-wellbeing/#wasm) |

> **Pre-alpha note:** Blood is early pre-alpha (`0.0.27`). `wellbeing-engine` and `wellbeing.wasm` perform **strictly local pure analytics** — zero cryptography, zero TLS, zero network I/O.

---

## Honest Energy Conservation Model

macOS does not expose physical per-app watt-meters for backlight, Wi-Fi radio, or speakers. Rather than faking milliwatts, **Mac Digital Wellbeing** guarantees:

$$\sum \text{app\_mWh} + \text{display\_system\_mWh} + \text{sleep\_drain\_mWh} \equiv \text{total\_drain\_mWh}$$

Verified continuously by Blood's randomized `std.Tape` property-based test (`engine/attribute_tests.blood`).

---

## Install (Homebrew)

```sh
brew install --cask satyamjha108/tap/mac-digital-wellbeing
```

*(Note: builds are ad-hoc signed rather than Apple Developer ID notarized; if Gatekeeper prompts on first launch, allow via System Settings → Privacy & Security.)*

## Build & Verify From Source

```sh
# 1. Build & property-test the Blood 0.0.27 native engine
cd engine
blood test && blood check && blood lint
blood build -o wellbeing-engine

# 2. Build the Blood WASM32 widget (optional; requires wasm-ld)
cd wasm
blood test && blood check && blood lint
blood build --target wasm32-unknown-unknown -o ../../site/wellbeing.wasm

# 3. Test & build Swift 6.4 collector, CLI, and SwiftUI menu bar app
cd ../..
swift test
swift build -c release
```

## CLI Usage

```sh
wellbeing battery                 # Live hardware battery + GPU rail + front app + sleep blockers
wellbeing watch 5                 # Record 0600 local JSONL samples every 5s
wellbeing report                  # Blood-verified text breakdown
wellbeing report --json           # Machine-readable JSON
wellbeing report --md             # Shareable Markdown digest
wellbeing admin                   # Engine, storage, perms & sensor diagnostics
wellbeing assertions              # Active sleep-preventing assertions
```

## Permission & Privacy Contract
* **No `sudo`** · **No Full Disk Access** (`knowledgeC.db` never touched) · **No Accessibility** · **No network sockets** · **`0600` owner-only local log** (`~/.local/share/mac-digital-wellbeing/samples.jsonl`).

## License
MIT © [Satyam Kumar](https://satyamkumar.me/)
