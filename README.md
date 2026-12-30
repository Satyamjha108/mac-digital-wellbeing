<div align="center">

<a href="https://satyamkumar.me/mac-digital-wellbeing/">
  <img src="./site/og.png" alt="Mac Digital Wellbeing, native macOS screen time and battery attribution ledger" width="100%" />
</a>

# Mac Digital Wellbeing

**Exact foreground Screen Time and calibrated nanojoule battery attribution for Apple Silicon.**  
Built with **Swift 6** (toolchain `6.0`, tested on macOS 15 CI) and **Blood `0.0.27`** (native `747 KB` engine + **`2.0 KB` gzipped WASM32 widget**).

<p>
  <a href="https://github.com/Satyamjha108/mac-digital-wellbeing/releases/latest"><img src="https://img.shields.io/badge/v0.3.0-C86D3B?style=flat-square&label=release&labelColor=11110E" alt="Release v0.3.0" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/MIT-5F8F6D?style=flat-square&label=license&labelColor=11110E" alt="MIT License" /></a>
  <a href="https://github.com/Satyamjha108/mac-digital-wellbeing/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Satyamjha108/mac-digital-wellbeing/ci.yml?style=flat-square&label=swift%20%2B%20blood&color=5F8F6D&labelColor=11110E" alt="CI Status" /></a>
  <a href="https://github.com/Satyamjha108/homebrew-tap"><img src="https://img.shields.io/badge/cask-11110E?style=flat-square&label=homebrew&labelColor=201F1A" alt="Homebrew Cask" /></a>
  <a href="https://satyamkumar.me/mac-digital-wellbeing/"><img src="https://img.shields.io/badge/satyamkumar.me-11110E?style=flat-square&label=live&labelColor=C86D3B" alt="Live Site" /></a>
</p>

</div>

<p align="center">
  <img src="./site/assets/app-overview.png" width="380" alt="Mac Digital Wellbeing Overview tab rendered from SwiftUI views (2x)" />
  &nbsp;&nbsp;
  <img src="./site/assets/app-battery.png" width="380" alt="Mac Digital Wellbeing Battery tab rendered from SwiftUI views (2x)" />
</p>
<p align="center"><sub>Rendered from the app's SwiftUI views (<code>ImageRenderer</code>, 2x). Real session data from an Apple Silicon MacBook (66% to 51%, 8550 mWh drained, <code>5976 + 2574 + 0 = 8550</code> conserved).</sub></p>

```text
$ wellbeing battery
State:         On Battery (100%)
Power Draw:    4.67 W (13127 mV, -395 mA)
Capacity:      4472 / 4641 mAh (58.70 / 60.92 Wh)
Health:        100.3% of 4629 mAh design · 70 cycles
SoC Rails:     GPU 0.15 W (IOReport; CPU/ANE restricted without sudo)
Sleep Block:   Safari, coreaudiod, powerd, runningboardd
```

---

## Why Mac Digital Wellbeing?

iPhone gives you Screen Time and per-app battery percentages. Mac gives you an abstract "Energy Impact" score that resets on reboot. **Mac Digital Wellbeing** closes the gap with **zero `sudo`, zero Full Disk Access, zero cloud, and zero Electron bloat**.

### Dual-Engine Architecture (Small, Fast &amp; Honest)
| Layer | Stack | Size | Responsibility |
| --- | --- | ---: | --- |
| **Menu Bar App &amp; Collector** | Native **Swift 6** + SwiftUI | Lean native | `IOKit` (`AppleSmartBattery`), userspace `IOReport` GPU rail, `proc_pid_rusage(RUSAGE_INFO_V6)` kernel nanojoules, `NSWorkspace` Screen Time, `pmset` sleep blockers, **4 tabs (Overview · Battery · Focus · Admin)** |
| **Attribution Engine** | **Blood `0.0.27`** (`engine/`) | **747 KB** arm64 | Strictly energy-conserving integer math (`uWh`), timeline buckets, background-burner alerts, Focus Score, Markdown/JSON export, `std.sys.MemFs` tests, **`std.Tape` property tests** |
| **Live Web Widget** | **Blood `0.0.27` WASM32** (`engine/wasm/`) | **4.3 KB** (2.0 KB gz) | Freestanding, zero-import WebAssembly powering the live Conservation Simulator on [satyamkumar.me/mac-digital-wellbeing](https://satyamkumar.me/mac-digital-wellbeing/#wasm) |

> **Pre-alpha note:** Blood is early pre-alpha (`0.0.27`). `wellbeing-engine` and `wellbeing.wasm` perform **strictly local pure analytics**: zero cryptography, zero TLS, zero network I/O.

---

## Honest Energy Conservation Model

macOS does not expose physical per-app watt-meters for backlight, Wi-Fi radio, or speakers. Rather than faking milliwatts, **Mac Digital Wellbeing** publishes the unmeasurable display and system residual and guarantees:

$$\sum \text{app\_mWh} + \text{display\_system\_mWh} + \text{sleep\_drain\_mWh} \equiv \text{total\_drain\_mWh}$$

Verified continuously by Blood's randomized `std.Tape` property-based test (`engine/attribute_tests.blood`).

---

## Install (Homebrew)

```sh
brew install --cask satyamjha108/tap/mac-digital-wellbeing
```

*(Ad-hoc signed. Developer ID notarization is the one paid external dependency ($99/yr Apple Developer Program); tracked for v0.4. Until then, allow via System Settings &rarr; Privacy &amp; Security on first launch.)*

## Build &amp; Verify From Source

```sh
# 1. Build & property-test the Blood 0.0.27 native engine
cd engine
blood test && blood check && blood lint
blood build -o wellbeing-engine

# 2. Build the Blood WASM32 widget (optional; requires wasm-ld)
cd wasm
blood test && blood check && blood lint
blood build --target wasm32-unknown-unknown -o ../../site/wellbeing.wasm

# 3. Test & build Swift 6 (toolchain 6.0) collector, CLI, and SwiftUI menu bar app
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

## Permission &amp; Privacy Contract
* **No `sudo`** · **No Full Disk Access** (`knowledgeC.db` never touched) · **No Accessibility** · **No network sockets** · **`0600` owner-only local log** (`~/.local/share/mac-digital-wellbeing/samples.jsonl`).

## License
MIT © [Satyam Kumar](https://satyamkumar.me/)

---

More from the studio · [Mac Digital Wellbeing](https://github.com/Satyamjha108/mac-digital-wellbeing) · [Tare Suite](https://github.com/Satyamjha108/tare-mac) · [Phone Link for Mac](https://github.com/Satyamjha108/phone-link-mac) · [MacLink Hotspot](https://github.com/Satyamjha108/maclink-hotspot) · [satyamkumar.me](https://satyamkumar.me/)
