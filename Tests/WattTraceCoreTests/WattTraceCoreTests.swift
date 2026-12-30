import Foundation
import Testing
@testable import WattTraceCore

@Suite("WattTraceCore Tests")
struct WattTraceCoreTests {
    @Test("BatteryReader converts two's-complement 64-bit discharging power correctly")
    func signedTwoComplement() {
        let neg8058 = NSNumber(value: UInt64(18446744073709543558))
        #expect(BatteryReader.toSignedInt(neg8058) == -8058)

        let neg281 = NSNumber(value: UInt64(18446744073709551335))
        #expect(BatteryReader.toSignedInt(neg281) == -281)

        let pos = NSNumber(value: UInt64(12168))
        #expect(BatteryReader.toSignedInt(pos) == 12168)
    }

    @Test("ScreenTimeReader parses pmset sleep-preventing assertions")
    func parseAssertions() {
        let sample = """
        Assertion status system-wide:
           PreventUserIdleDisplaySleep    1
        Listed by owning process:
           pid 412(Google Chrome): [0x00001] 00:02:14 PreventUserIdleDisplaySleep named: "Video Wake Lock"
           pid 88(powerd): [0x00002] 01:00:00 PreventUserIdleSystemSleep named: "Powerd"
           pid 412(Google Chrome): [0x00003] 00:01:00 PreventUserIdleSystemSleep named: "Audio"
           pid 99(WindowServer): [0x00004] 00:00:10 UserIsActive named: "HID"
        """
        let blockers = ScreenTimeReader.parseSleepBlockers(from: sample)
        #expect(blockers == ["Google Chrome", "powerd"])
    }

    @Test("ProcessReader groups nested helper .app bundles under parent .app")
    func groupHelperBundles() {
        let path = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/130/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        let grouped = ProcessReader.groupIdentity(forPath: path, fallbackName: "Helper", runningApp: nil)
        #expect(grouped.app == "Google Chrome")
    }

    @Test("Store appends with O_APPEND and 0600 permissions")
    func storeAppendAndPermissions() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("mdw-test-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let sample = TelemetrySample(
            ts_ms: 1000, battery_pct: 80, battery_mwh: 40_000, max_mwh: 50_000,
            design_mah: 4600, raw_max_mah: 4600, cycles: 10, voltage_mv: 12_000,
            system_load_mw: 5000, soc_cpu_mw: 0, soc_gpu_mw: 100, soc_ane_mw: 0,
            external_connected: false, is_charging: false, is_idle: false, is_sleeping: false,
            front_app: "Safari", sleep_blockers: [], apps: []
        )
        try WattTraceStore.appendSample(sample, to: tmp)
        try WattTraceStore.appendSample(sample, to: tmp)
        let stats = WattTraceStore.storageStats(for: tmp)
        #expect(stats.lines == 2)
        #expect(stats.permsOctal == "0600")
    }
}
