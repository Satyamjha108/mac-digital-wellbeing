# Changelog

All notable changes to **Mac Digital Wellbeing** are documented here.

## [0.3.0] — 2026-12-30
### Added
- **Editorial landing page redesign** matching `satyamkumar.me` (`Newsreader` + `Instrument Sans` + `IBM Plex Mono`, sharp `0px` architectural rules, Obsidian/Paper theme toggle, colorful Braun palette: Copper, Sage, Ochre, Cobalt, Vermilion).
- **Custom Retina `AppIcon.icns`** (`16`–`1024px` colorful segmented wellbeing dial).
- **Launch at Login (`SMAppService.mainApp`)** toggle in the **Admin** tab.
- **Blood `0.0.27` CI verification job** in `.github/workflows/ci.yml` (`blood test && blood check && blood lint` on `ubuntu-latest`).
- `CONTRIBUTING.md`, `CHANGELOG.md`, and GitHub bug report template.

### Changed
- Moved telemetry polling (`pmset`, `proc_listallpids`, `IOReport`, `wellbeing-engine`) off `@MainActor` onto a dedicated background utility task so SwiftUI never stalls.
- Re-styled the native SwiftUI menu bar app to match the warm editorial Copper / Sage / Ochre / Cobalt / Vermilion palette.

## [0.2.1] — 2026-12-30
### Fixed
- Resolved symlinks in `Store.findEngineBinary()` so Homebrew-symlinked `wellbeing` finds `Contents/Resources/wellbeing-engine`.
- Removed personal dev-machine fallback path from production code.
- Switched JSONL appends to POSIX `O_APPEND` (`0600`) with 20 MB rotation.
- Replaced Finder-style zip with clean `zip -r -X` (zero `__MACOSX` metadata).
- Replaced self-scored table with an honest capability matrix, added `1200×630` `og.png`, FAQ section + `FAQPage` JSON-LD, and residual-accounting framing.

## [0.2.0] — 2026-12-30
### Added
- Initial public release of **Mac Digital Wellbeing** (Swift 6.4 + Blood `0.0.27` engine + `2.0 KB` gzipped WASM32 simulator).
- Four native SwiftUI tabs: **Overview**, **Battery**, **Focus**, and **Admin**.
