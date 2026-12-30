# Contributing to Mac Digital Wellbeing

Thanks for helping make Mac Digital Wellbeing more accurate, lighter, and more honest.

## Non-Negotiable Principles
1. **Zero `sudo`, zero Full Disk Access, zero Accessibility** — never read `knowledgeC.db`, window titles, URLs, or keystrokes.
2. **Zero outbound network calls** — local-only `0600` JSONL log (`O_APPEND` + 20 MB rotation).
3. **Honest attribution** — never fabricate per-app display/radio watts; reserve an explicit **Display & System (Base)** residual slice.
4. **Stay lean** — no Electron, no heavy frameworks, minimal dependencies.

## Local Setup
* **macOS 14+ (Apple Silicon)** with Swift 6.0+ Command Line Tools (`swift test` uses **Swift Testing**, not XCTest).
* **Blood `0.0.27`** (`curl -fsSL https://blood-lang.org/install.sh | sh`; `blood update --check`).

## Checks Before Opening a PR
```sh
swift test
swift build -c release

cd engine
blood test && blood check && blood lint

cd wasm
blood check && blood lint
```

GitHub Actions runs both the Swift (`macos-15`) and Blood (`ubuntu-latest`) jobs on every pull request.
