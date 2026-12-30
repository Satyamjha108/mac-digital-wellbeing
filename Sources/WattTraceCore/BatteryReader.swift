import Foundation
import IOKit

/// Reads exact battery telemetry from `AppleSmartBattery` via IOKit (zero sudo).
public enum BatteryReader {
    /// Convert IOKit's unsigned 64-bit representation of a signed integer safely.
    public static func toSignedInt(_ value: Any?) -> Int {
        if let num = value as? NSNumber {
            // Check raw bit pattern as Int64 for large two's-complement values (e.g. 18446744073709543558 -> -8058).
            let raw = num.uint64Value
            let signed = Int64(bitPattern: raw)
            return Int(clamping: signed)
        }
        return 0
    }

    public static func toUInt64(_ value: Any?) -> UInt64 {
        if let num = value as? NSNumber {
            return num.uint64Value
        }
        return 0
    }

    public static func read() -> BatterySnapshot? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsRef?.takeRetainedValue() as? [String: Any]
        else {
            return nil
        }

        let batteryData = props["BatteryData"] as? [String: Any] ?? [:]
        let telemetry = props["PowerTelemetryData"] as? [String: Any] ?? [:]

        let currentPct = toSignedInt(props["CurrentCapacity"])
        let maxPct = max(1, toSignedInt(props["MaxCapacity"]))
        let pct = min(100, max(0, (currentPct * 100) / maxPct))

        let rawCurrentMah = toSignedInt(batteryData["AppleRawCurrentCapacity"])
            != 0 ? toSignedInt(batteryData["AppleRawCurrentCapacity"]) : toSignedInt(props["AppleRawCurrentCapacity"])
        let rawMaxMah = toSignedInt(batteryData["AppleRawMaxCapacity"])
            != 0 ? toSignedInt(batteryData["AppleRawMaxCapacity"]) : toSignedInt(props["AppleRawMaxCapacity"])
        let designMah = toSignedInt(batteryData["DesignCapacity"])
            != 0 ? toSignedInt(batteryData["DesignCapacity"]) : toSignedInt(props["DesignCapacity"])

        let cycleCount = toSignedInt(props["CycleCount"])
        let voltageMv = toSignedInt(props["Voltage"])
        let amperageMa = toSignedInt(props["InstantAmperage"]) != 0
            ? toSignedInt(props["InstantAmperage"])
            : toSignedInt(props["Amperage"])

        let batteryPowerMw = toSignedInt(telemetry["BatteryPower"]) != 0
            ? toSignedInt(telemetry["BatteryPower"])
            : toSignedInt(batteryData["BatteryPower"])
        let systemLoadMw = toSignedInt(telemetry["SystemLoad"])

        let isCharging = (props["IsCharging"] as? Bool) ?? false
        let externalConnected = (props["ExternalConnected"] as? Bool) ?? false

        let timeRemainingRaw = toSignedInt(props["TimeRemaining"])
        let avgTimeToEmpty = toSignedInt(props["AvgTimeToEmpty"])
        let timeRemainingMin: Int
        if isCharging {
            timeRemainingMin = timeRemainingRaw > 0 && timeRemainingRaw < 65535 ? timeRemainingRaw : -1
        } else if avgTimeToEmpty > 0 && avgTimeToEmpty < 65535 {
            timeRemainingMin = avgTimeToEmpty
        } else if timeRemainingRaw > 0 && timeRemainingRaw < 65535 {
            timeRemainingMin = timeRemainingRaw
        } else {
            timeRemainingMin = -1
        }

        let accumDischarge = toUInt64(telemetry["AccumulatedBatteryDischarge"])
        let tempRaw = toSignedInt(props["Temperature"])
        let tempC = tempRaw > 0 ? Double(tempRaw) / 100.0 : 0.0

        return BatterySnapshot(
            percent: pct,
            isCharging: isCharging,
            externalConnected: externalConnected,
            rawCurrentMah: rawCurrentMah,
            rawMaxMah: rawMaxMah,
            designMah: designMah,
            cycleCount: cycleCount,
            voltageMv: voltageMv,
            amperageMa: amperageMa,
            batteryPowerMw: batteryPowerMw,
            systemLoadMw: systemLoadMw,
            timeRemainingMin: timeRemainingMin,
            accumulatedDischargeRaw: accumDischarge,
            temperatureC: tempC
        )
    }
}
