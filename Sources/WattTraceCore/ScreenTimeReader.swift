import AppKit
import CoreGraphics
import Foundation

/// Foreground Screen Time + idle + sleep-blocker inspection (zero Full Disk Access, zero Accessibility).
public enum ScreenTimeReader {
    public struct ScreenState: Sendable, Equatable {
        public let frontApp: String
        public let frontPid: pid_t
        public let idleSeconds: Double
        public let isScreenLocked: Bool
        public let isIdle: Bool

        public init(frontApp: String, frontPid: pid_t, idleSeconds: Double, isScreenLocked: Bool, isIdle: Bool) {
            self.frontApp = frontApp
            self.frontPid = frontPid
            self.idleSeconds = idleSeconds
            self.isScreenLocked = isScreenLocked
            self.isIdle = isIdle
        }
    }

    public static func currentScreenState(idleThresholdSeconds: Double = 180.0) -> ScreenState {
        let front = NSWorkspace.shared.frontmostApplication
        let appName = front?.localizedName ?? "Desktop"
        let pid = front?.processIdentifier ?? 0

        let anyInput = CGEventType(rawValue: ~0) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)

        var isLocked = false
        if let dict = CGSessionCopyCurrentDictionary() as? [String: Any] {
            if let locked = dict["CGSSessionScreenIsLocked"] as? Bool {
                isLocked = locked
            }
        }

        let isIdle = isLocked || idle >= idleThresholdSeconds
        return ScreenState(
            frontApp: isLocked ? "Locked" : appName,
            frontPid: isLocked ? 0 : pid,
            idleSeconds: max(0, idle),
            isScreenLocked: isLocked,
            isIdle: isIdle
        )
    }

    /// Parses `pmset -g assertions` output to list processes holding sleep-preventing assertions.
    public static func parseSleepBlockers(from output: String) -> [String] {
        var blockers: [String] = []
        var seen = Set<String>()
        for line in output.split(separator: "\n") {
            let s = line.trimmingCharacters(in: .whitespaces)
            guard s.hasPrefix("pid ") else { continue }
            guard s.contains("PreventUserIdleSystemSleep") || s.contains("PreventSystemSleep") || s.contains("PreventUserIdleDisplaySleep") else {
                continue
            }
            // Example: `pid 412(Google Chrome): [0x000...] PreventUserIdleDisplaySleep ...`
            guard let openParen = s.firstIndex(of: "("),
                  let closeParen = s.firstIndex(of: ")"),
                  openParen < closeParen
            else { continue }
            let proc = String(s[s.index(after: openParen)..<closeParen])
            if !proc.isEmpty && seen.insert(proc).inserted {
                blockers.append(proc)
            }
        }
        return blockers.sorted()
    }

    public static func currentSleepBlockers() -> [String] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = ["-g", "assertions"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard let text = String(data: data, encoding: .utf8) else { return [] }
            return parseSleepBlockers(from: text)
        } catch {
            return []
        }
    }
}
