import Foundation
import CoreFoundation
import Darwin

/// Userspace Apple Silicon power rail reader via `libIOReport` (zero sudo).
/// Uses dynamic symbol resolution against the macOS shared cache so it builds cleanly
/// with Command Line Tools alone and degrades gracefully on hardware without Energy Model channels.
public final class IOReportReader: @unchecked Sendable {
    private typealias CopyChannelsInGroupFn = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFDictionary>?
    private typealias MergeChannelsFn = @convention(c) (CFMutableDictionary, CFDictionary, CFTypeRef?) -> Void
    private typealias CreateSubscriptionFn = @convention(c) (UnsafeMutableRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>?, UInt64, CFTypeRef?) -> UnsafeMutableRawPointer?
    private typealias CreateSamplesFn = @convention(c) (UnsafeMutableRawPointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias CreateSamplesDeltaFn = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias ChannelGetGroupFn = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias ChannelGetChannelNameFn = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias ChannelGetUnitLabelFn = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias SimpleGetIntegerValueFn = @convention(c) (CFDictionary, Int32) -> Int64

    private let lock = NSLock()
    private let handle: UnsafeMutableRawPointer?
    private let copyChannelsInGroup: CopyChannelsInGroupFn?
    private let createSubscription: CreateSubscriptionFn?
    private let createSamples: CreateSamplesFn?
    private let createSamplesDelta: CreateSamplesDeltaFn?
    private let channelGetGroup: ChannelGetGroupFn?
    private let channelGetChannelName: ChannelGetChannelNameFn?
    private let channelGetUnitLabel: ChannelGetUnitLabelFn?
    private let simpleGetIntegerValue: SimpleGetIntegerValueFn?

    private var subscription: UnsafeMutableRawPointer?
    private var subChannels: CFMutableDictionary?
    private var previousSample: CFDictionary?
    private var previousTimestamp: UInt64 = 0

    public init() {
        let h = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW | RTLD_LOCAL)
        self.handle = h
        if let h {
            func sym<T>(_ name: String) -> T? {
                guard let ptr = dlsym(h, name) else { return nil }
                return unsafeBitCast(ptr, to: T.self)
            }
            self.copyChannelsInGroup = sym("IOReportCopyChannelsInGroup")
            self.createSubscription = sym("IOReportCreateSubscription")
            self.createSamples = sym("IOReportCreateSamples")
            self.createSamplesDelta = sym("IOReportCreateSamplesDelta")
            self.channelGetGroup = sym("IOReportChannelGetGroup")
            self.channelGetChannelName = sym("IOReportChannelGetChannelName")
            self.channelGetUnitLabel = sym("IOReportChannelGetUnitLabel")
            self.simpleGetIntegerValue = sym("IOReportSimpleGetIntegerValue")

            setupSubscription()
        } else {
            self.copyChannelsInGroup = nil
            self.createSubscription = nil
            self.createSamples = nil
            self.createSamplesDelta = nil
            self.channelGetGroup = nil
            self.channelGetChannelName = nil
            self.channelGetUnitLabel = nil
            self.simpleGetIntegerValue = nil
        }
    }

    private func setupSubscription() {
        guard let copyChannelsInGroup, let createSubscription else { return }
        guard let rawDict = copyChannelsInGroup("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue() else {
            return
        }
        guard let mutableCopy = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, rawDict) else {
            return
        }
        var outSub: Unmanaged<CFMutableDictionary>?
        guard let sub = createSubscription(nil, mutableCopy, &outSub, 0, nil),
              let subscribed = outSub?.takeRetainedValue()
        else {
            return
        }
        self.subscription = sub
        self.subChannels = subscribed
    }

    /// Reads energy deltas since the last call (or performs a quick window sample if `warmupMs > 0` on first call).
    public func sample(warmupMs: UInt32 = 0) -> PowerRails {
        lock.lock()
        defer { lock.unlock() }

        guard let subscription,
              let subChannels,
              let createSamples,
              let createSamplesDelta,
              let channelGetChannelName,
              let channelGetUnitLabel,
              let simpleGetIntegerValue
        else {
            return .unavailable
        }

        if previousSample == nil {
            guard let first = createSamples(subscription, subChannels, nil)?.takeRetainedValue() else {
                return .unavailable
            }
            previousSample = first
            previousTimestamp = DispatchTime.now().uptimeNanoseconds
            if warmupMs > 0 {
                usleep(warmupMs * 1000)
            } else {
                return .unavailable
            }
        }

        guard let current = createSamples(subscription, subChannels, nil)?.takeRetainedValue(),
              let prev = previousSample
        else {
            return .unavailable
        }
        let nowNs = DispatchTime.now().uptimeNanoseconds
        let elapsedSec = Double(nowNs &- previousTimestamp) / 1_000_000_000.0
        previousSample = current
        previousTimestamp = nowNs

        guard elapsedSec > 0.05,
              let deltaDict = createSamplesDelta(prev, current, nil)?.takeRetainedValue() as? [String: Any],
              let channels = deltaDict["IOReportChannels"] as? [CFDictionary]
        else {
            return .unavailable
        }

        var cpuMj = 0.0
        var gpuMj = 0.0
        var aneMj = 0.0
        var dramMj = 0.0

        for ch in channels {
            let name = (channelGetChannelName(ch)?.takeUnretainedValue() as String?) ?? ""
            let unitRaw = (channelGetUnitLabel(ch)?.takeUnretainedValue() as String?) ?? ""
            let unit = unitRaw.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawVal = Double(simpleGetIntegerValue(ch, 0))
            if rawVal <= 0 { continue }

            let mj: Double
            switch unit {
            case "nJ": mj = rawVal / 1_000_000.0
            case "uJ", "µJ": mj = rawVal / 1_000.0
            case "mJ": mj = rawVal
            case "J": mj = rawVal * 1_000.0
            default: continue
            }

            let upper = name.uppercased()
            if upper.contains("CPU ENERGY") || upper == "CPU" || upper.hasPrefix("EACC") || upper.hasPrefix("PACC") || upper.hasPrefix("ECPU") || upper.hasPrefix("PCPU") {
                // Prefer aggregate "CPU Energy" when present (avoid double-counting clusters later if seen).
                if upper == "CPU ENERGY" {
                    cpuMj = mj
                } else if cpuMj == 0.0 {
                    cpuMj += mj
                }
            } else if upper == "GPU ENERGY" || upper == "GPU" {
                gpuMj = mj
            } else if upper.hasPrefix("ANE") && !upper.contains("DIE") {
                aneMj += mj
            } else if upper.contains("DRAM") {
                dramMj += mj
            }
        }

        return PowerRails(
            cpuMw: Int((cpuMj / elapsedSec).rounded()),
            gpuMw: Int((gpuMj / elapsedSec).rounded()),
            aneMw: Int((aneMj / elapsedSec).rounded()),
            dramMw: Int((dramMj / elapsedSec).rounded()),
            available: true
        )
    }

    deinit {
        if let subscription {
            Unmanaged<CFTypeRef>.fromOpaque(subscription).release()
        }
        if let handle {
            dlclose(handle)
        }
    }
}
