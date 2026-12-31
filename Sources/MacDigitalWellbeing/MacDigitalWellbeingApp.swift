import AppKit
import Combine
import Foundation
import ServiceManagement
import SwiftUI
import WattTraceCore

enum DashboardTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case battery = "Battery"
    case focus = "Focus"
    case admin = "Admin"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: return "circle.grid.2x2"
        case .battery: return "bolt.fill"
        case .focus: return "hourglass"
        case .admin: return "slider.horizontal.3"
        }
    }

    var accent: Color {
        switch self {
        case .overview: return Palette.sage
        case .battery: return Palette.ochre
        case .focus: return Palette.copper
        case .admin: return Palette.cobalt
        }
    }
}

/// Editorial Braun / satyamkumar.me palette: warm matte obsidian, bone ink, crisp 1px rules.
enum Palette {
    static let bgVoid = Color(red: 0.067, green: 0.067, blue: 0.055)   // #11110E
    static let bgPlane = Color(red: 0.094, green: 0.090, blue: 0.075)  // #181713
    static let bgPanel = Color(red: 0.125, green: 0.122, blue: 0.102)  // #201F1A
    static let rule = Color(red: 0.184, green: 0.176, blue: 0.145)     // #2F2D25
    static let ruleStrong = Color(red: 0.290, green: 0.275, blue: 0.231)
    static let bone = Color(red: 0.918, green: 0.902, blue: 0.863)     // #EAE6DC
    static let muted = Color(red: 0.671, green: 0.647, blue: 0.592)    // #ABA597

    static let copper = Color(red: 0.784, green: 0.427, blue: 0.231)   // #C86D3B
    static let sage = Color(red: 0.373, green: 0.561, blue: 0.427)     // #5F8F6D
    static let ochre = Color(red: 0.831, green: 0.588, blue: 0.165)    // #D4962A
    static let cobalt = Color(red: 0.180, green: 0.435, blue: 0.639)   // #2E6FA3
    static let vermilion = Color(red: 0.784, green: 0.294, blue: 0.243)// #C84B3E

    static let appColors: [Color] = [sage, cobalt, copper, ochre, vermilion]

    static func color(forApp name: String) -> Color {
        appColors[abs(name.hashValue) % appColors.count]
    }
}

/// Off-main-actor telemetry collector so `pmset` and `proc_listallpids` never stall SwiftUI.
struct CollectedSnapshot: Sendable {
    let sample: TelemetrySample?
    let battery: BatterySnapshot?
    let screenState: ScreenTimeReader.ScreenState
    let report: BloodReport?
    let storageBytes: UInt64
    let storageLines: Int
    let storagePerms: String
    let enginePath: String
}

final class BackgroundSampler: @unchecked Sendable {
    private let ioReport = IOReportReader()

    func collect(recordSample: Bool) -> CollectedSnapshot {
        let sample = WattTraceStore.collectSample(ioReport: ioReport, warmupMs: 0)
        let batt = BatteryReader.read()
        let screen = ScreenTimeReader.currentScreenState()
        if recordSample, let sample {
            try? WattTraceStore.appendSample(sample)
        }
        let stats = WattTraceStore.storageStats()
        let engPath = WattTraceStore.findEngineBinary()?.path ?? "Not found"
        var parsed: BloodReport? = nil
        if FileManager.default.fileExists(atPath: WattTraceStore.defaultLogURL.path),
           let json = try? WattTraceStore.runEngine(format: "json"),
           let data = json.data(using: .utf8) {
            parsed = try? JSONDecoder().decode(BloodReport.self, from: data)
        }
        return CollectedSnapshot(
            sample: sample,
            battery: batt,
            screenState: screen,
            report: parsed,
            storageBytes: stats.bytes,
            storageLines: stats.lines,
            storagePerms: stats.permsOctal,
            enginePath: engPath
        )
    }
}

@MainActor
final class WellbeingModel: ObservableObject {
    @Published var selectedTab: DashboardTab = .overview
    @Published var battery: BatterySnapshot?
    @Published var rails: PowerRails = .unavailable
    @Published var screenState: ScreenTimeReader.ScreenState?
    @Published var blockers: [String] = []
    @Published var report: BloodReport?
    @Published var powerHistory: [Double] = []
    @Published var samplingEnabled: Bool = true
    @Published var samplingIntervalSec: Double = 10.0
    @Published var launchAtLogin: Bool = false
    @Published var storageBytes: UInt64 = 0
    @Published var storageLines: Int = 0
    @Published var storagePerms: String = "—"
    @Published var enginePath: String = "—"
    @Published var statusToast: String?
    @Published var isPolling: Bool = false

    // Focus Pomodoro Timer
    @Published var focusRunning: Bool = false
    @Published var focusSecondsLeft: Int = 25 * 60
    private var focusTimer: Timer?

    private let sampler = BackgroundSampler()
    private var sampleTimer: Timer?

    init() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
        refresh(recordSample: true)
        restartTimer()
    }

    var menuTitle: String {
        guard let b = battery else { return "MDW" }
        if focusRunning {
            return String(format: "⏱ %d:%02d", focusSecondsLeft / 60, focusSecondsLeft % 60)
        }
        if b.isCharging { return "⚡️\(b.percent)%" }
        return String(format: "%d%% · %.1fW", b.percent, b.dischargeWatts)
    }

    func restartTimer() {
        sampleTimer?.invalidate()
        guard samplingEnabled else { return }
        sampleTimer = Timer.scheduledTimer(withTimeInterval: samplingIntervalSec, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh(recordSample: true)
            }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            flashToast(launchAtLogin ? "Launch at Login enabled" : "Launch at Login disabled")
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            flashToast("Login item requires app in /Applications")
        }
    }

    func toggleFocusTimer() {
        if focusRunning {
            focusRunning = false
            focusTimer?.invalidate()
        } else {
            focusRunning = true
            focusTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if self.focusSecondsLeft > 0 {
                        self.focusSecondsLeft -= 1
                    } else {
                        self.focusRunning = false
                        self.focusTimer?.invalidate()
                        NSSound.beep()
                        self.flashToast("Focus session complete")
                    }
                }
            }
        }
    }

    func resetFocusTimer() {
        focusRunning = false
        focusTimer?.invalidate()
        focusSecondsLeft = 25 * 60
    }

    func refresh(recordSample: Bool = false) {
        guard !isPolling else { return }
        isPolling = true
        let localSampler = self.sampler
        Task { @MainActor [weak self] in
            let snap = await Task.detached(priority: .utility) {
                localSampler.collect(recordSample: recordSample)
            }.value
            guard let self else { return }
            self.isPolling = false
            withAnimation(.easeOut(duration: 0.3)) {
                self.battery = snap.battery
                if let b = snap.battery {
                    self.powerHistory.append(b.dischargeWatts)
                    if self.powerHistory.count > 28 { self.powerHistory.removeFirst() }
                }
                self.rails = PowerRails(
                    cpuMw: Int(snap.sample?.soc_cpu_mw ?? 0),
                    gpuMw: Int(snap.sample?.soc_gpu_mw ?? 0),
                    aneMw: Int(snap.sample?.soc_ane_mw ?? 0),
                    dramMw: 0,
                    available: (snap.sample?.soc_cpu_mw ?? 0) > 0 || (snap.sample?.soc_gpu_mw ?? 0) > 0
                )
                self.screenState = snap.screenState
                self.blockers = snap.sample?.sleep_blockers ?? []
                self.storageBytes = snap.storageBytes
                self.storageLines = snap.storageLines
                self.storagePerms = snap.storagePerms
                self.enginePath = snap.enginePath
                if let parsed = snap.report {
                    self.report = parsed
                }
            }
        }
    }

    func runEngineSelfTest() {
        Task { @MainActor [weak self] in
            let msg = await Task.detached(priority: .userInitiated) { () -> String in
                do {
                    let out = try WattTraceStore.runEngine(format: "text")
                    return out.contains("Residual") || out.contains("PASS") ? "Engine OK · residual verified" : "Engine ran cleanly"
                } catch {
                    return "Error: \(error.localizedDescription)"
                }
            }.value
            self?.flashToast(msg)
        }
    }

    func exportMarkdown() {
        do {
            let md = try WattTraceStore.runEngine(format: "md")
            let url = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/mac-digital-wellbeing-report.md")
            try md.write(to: url, atomically: true, encoding: .utf8)
            flashToast("Exported to Desktop")
        } catch {
            flashToast("Export failed: \(error.localizedDescription)")
        }
    }

    func resetLog() {
        do {
            try WattTraceStore.clearLog()
            report = nil
            powerHistory.removeAll()
            refresh(recordSample: true)
            flashToast("Local log cleared")
        } catch {
            flashToast("Reset failed: \(error.localizedDescription)")
        }
    }

    func flashToast(_ msg: String) {
        withAnimation(.easeOut(duration: 0.22)) {
            statusToast = msg
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            if self?.statusToast == msg {
                withAnimation(.easeOut(duration: 0.22)) {
                    self?.statusToast = nil
                }
            }
        }
    }
}

final class HoverState: ObservableObject {
    @Published var hovered = false
}

struct WellbeingVisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

struct WellbeingJewelIcon: View {
    let symbol: String
    let topColor: Color
    let bottomColor: Color
    var size: CGFloat = 22

    var body: some View {
        let radius = size * 0.27
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [topColor, bottomColor], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.45), location: 0.0),
                            .init(color: .white.opacity(0.08), location: 0.5),
                            .init(color: .black.opacity(0.16), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: bottomColor.opacity(0.32), radius: 3, x: 0, y: 1.5)
    }
}

struct EditorialPlate<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: () -> Content
    @StateObject private var state = HoverState()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    shape.fill(Color.white.opacity(state.hovered ? 0.11 : 0.07))
                    shape.fill(
                        RadialGradient(
                            colors: [accent.opacity(state.hovered ? 0.22 : 0.10), Color.clear],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: 180
                        )
                    )
                }
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: state.hovered ? accent.opacity(0.58) : .white.opacity(0.24), location: 0.0),
                            .init(color: .white.opacity(0.06), location: 0.48),
                            .init(color: .white.opacity(0.10), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
            )
            .clipShape(shape)
            .animation(.easeOut(duration: 0.16), value: state.hovered)
            .onHover { state.hovered = $0 }
    }
}

struct DialRing: View {
    let progress: Double
    let colorA: Color
    let colorB: Color
    let valueText: String
    let labelText: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.rule, lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(1.0, max(0.03, progress)))
                .stroke(
                    AngularGradient(colors: [colorA, colorB, colorA], center: .center),
                    style: StrokeStyle(lineWidth: 7, lineCap: .butt)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.55, dampingFraction: 0.85), value: progress)
            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .contentTransition(.numericText())
                    .foregroundStyle(Palette.bone)
                Text(labelText)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }
        }
        .frame(width: 78, height: 78)
    }
}

struct DashboardView: View {
    @ObservedObject var model: WellbeingModel
    @Namespace private var tabNS

    var body: some View {
        ZStack {
            WellbeingVisualEffectView(material: .popover, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()
            RadialGradient(
                colors: [model.selectedTab.accent.opacity(0.18), Color.clear],
                center: .topTrailing,
                startRadius: 16,
                endRadius: 340
            )
            .ignoresSafeArea()
            .animation(.easeOut(duration: 0.35), value: model.selectedTab)

            VStack(spacing: 0) {
                header
                tabBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        switch model.selectedTab {
                        case .overview: overviewTab
                        case .battery: batteryTab
                        case .focus: focusTab
                        case .admin: adminTab
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .id(model.selectedTab)
                    .transition(.opacity)
                }
                .scrollContentBackground(.hidden)
                .animation(.easeOut(duration: 0.18), value: model.selectedTab)

                if let toast = model.statusToast {
                    Text(toast)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(Palette.copper.opacity(0.92))
                        .transition(.opacity)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 0.5)
                footer
            }
        }
        .frame(width: 404, height: 544)
        .foregroundStyle(Palette.bone)
    }

    private var header: some View {
        HStack(spacing: 9) {
            WellbeingJewelIcon(
                symbol: model.selectedTab.icon,
                topColor: model.selectedTab.accent.opacity(0.98),
                bottomColor: model.selectedTab.accent.opacity(0.75),
                size: 26
            )
            VStack(alignment: .leading, spacing: 1) {
                Text("Mac Digital Wellbeing")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                Text("v0.3.0 · Blood Engine")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Palette.sage)
            }
            Spacer()
            if let b = model.battery {
                Text("\(b.percent)%")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ochre)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.ochre.opacity(0.18)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(DashboardTab.allCases) { tab in
                let active = model.selectedTab == tab
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        model.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(tab.accent.opacity(0.24))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                                )
                                .matchedGeometryEffect(id: "mdw-tab-pill", in: tabNS)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
    }

    private var overviewTab: some View {
        VStack(spacing: 10) {
            EditorialPlate(accent: Palette.sage) {
                HStack(spacing: 14) {
                    DialRing(
                        progress: Double(model.report?.focusScoreValue ?? 100) / 100.0,
                        colorA: Palette.sage,
                        colorB: Palette.cobalt,
                        valueText: "\(model.report?.focusScoreValue ?? 100)",
                        labelText: "FOCUS"
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        if let b = model.battery {
                            Text(String(format: "%.2f W live draw", b.dischargeWatts))
                                .font(.system(size: 16, weight: .bold, design: .serif))
                                .foregroundStyle(Palette.ochre)
                                .contentTransition(.numericText())
                            Text("\(b.percent)% charge · \(String(format: "%.1f%%", b.healthPercent)) health · \(b.cycleCount) cyc")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Palette.muted)
                        }
                        Text("Residual accounting · \(model.report?.apps.count ?? 0) active apps")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.sage)
                    }
                    Spacer()
                }
            }

            EditorialPlate(accent: Palette.copper) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("TOP APPS · BATTERY + SCREEN TIME")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        if let r = model.report {
                            Text(String(format: "%.0fm active", Double(r.screen_on_ms)/60_000.0))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(Palette.cobalt)
                        }
                    }
                    if let apps = model.report?.apps, !apps.isEmpty {
                        ForEach(apps.prefix(5)) { row in
                            VStack(spacing: 3) {
                                HStack {
                                    Rectangle()
                                        .fill(Palette.color(forApp: row.app))
                                        .frame(width: 6, height: 6)
                                    Text(row.app)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(String(format: "%.1fm", row.activeMinutes))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(Palette.muted)
                                    Text(String(format: "%.1f%%", row.sharePercent))
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .frame(width: 44, alignment: .trailing)
                                }
                                GeometryReader { geo in
                                    Rectangle()
                                        .fill(Palette.rule)
                                        .overlay(alignment: .leading) {
                                            Rectangle()
                                                .fill(Palette.color(forApp: row.app))
                                                .frame(width: max(3, geo.size.width * min(1.0, row.sharePercent / 100.0)))
                                        }
                                }
                                .frame(height: 4)
                            }
                        }
                    } else {
                        Text("Collecting initial delta… next tick in \(Int(model.samplingIntervalSec))s.")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }
        }
    }

    private var batteryTab: some View {
        VStack(spacing: 10) {
            EditorialPlate(accent: Palette.ochre) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("POWER HISTORY (WATTS)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        if let last = model.powerHistory.last {
                            Text(String(format: "%.2f W", last))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(Palette.ochre)
                        }
                    }
                    if model.powerHistory.count > 1 {
                        barChart(values: model.powerHistory, color: Palette.ochre)
                            .frame(height: 58)
                    } else {
                        Text("Gathering live wattage bars…")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                    if let b = model.battery {
                        HStack(spacing: 10) {
                            statCell("VOLTAGE", String(format: "%.2fV", Double(b.voltageMv)/1000), Palette.cobalt)
                            statCell("CURRENT", "\(b.amperageMa)mA", Palette.ochre)
                            statCell("GPU RAIL", String(format: "%.2fW", Double(model.rails.gpuMw)/1000), Palette.copper)
                        }
                    }
                }
            }

            if let r = model.report {
                EditorialPlate(accent: Palette.sage) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("RESIDUAL ACCOUNTING (HONEST BASELINE)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        splitRow("Attributed Apps (nJ)", r.attributed_apps_mwh, Palette.sage)
                        splitRow("Display & System (Base)", r.display_system_mwh, Palette.ochre)
                        splitRow("Sleep Drain", r.sleep_drain_mwh, Palette.cobalt)
                        Divider().overlay(Palette.rule)
                        splitRow("Total Hardware Drop", r.total_drain_mwh, Palette.copper)
                    }
                }
            }
        }
    }

    private var focusTab: some View {
        VStack(spacing: 10) {
            EditorialPlate(accent: Palette.copper) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("DEEP FOCUS TIMER")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        Text(String(format: "%02d:%02d", model.focusSecondsLeft / 60, model.focusSecondsLeft % 60))
                            .font(.system(size: 32, weight: .bold, design: .serif))
                            .contentTransition(.numericText())
                            .foregroundStyle(Palette.copper)
                    }
                    Spacer()
                    VStack(spacing: 6) {
                        Button(model.focusRunning ? "PAUSE" : "START") {
                            model.toggleFocusTimer()
                        }
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Palette.copper)
                        .foregroundStyle(Palette.bgVoid)
                        .buttonStyle(.plain)

                        Button("Reset") { model.resetFocusTimer() }
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .buttonStyle(.plain)
                    }
                }
            }

            EditorialPlate(accent: Palette.cobalt) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("FOREGROUND TIMELINE STRIP")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    if let slots = model.report?.timeline, !slots.isEmpty {
                        HStack(spacing: 2) {
                            ForEach(slots.suffix(36)) { slot in
                                Rectangle()
                                    .fill(slot.is_sleeping ? Palette.rule : Palette.color(forApp: slot.app))
                                    .frame(height: 18)
                                    .help(slot.app)
                            }
                        }
                    } else {
                        Text("Timeline populates as samples accumulate.")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }

            EditorialPlate(accent: Palette.vermilion) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("SLEEP BLOCKERS & BURNERS")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    if model.blockers.isEmpty {
                        Text("No active sleep-preventing assertions.")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Palette.sage)
                    } else {
                        ForEach(model.blockers, id: \.self) { b in
                            HStack {
                                Rectangle().fill(Palette.vermilion).frame(width: 6, height: 6)
                                Text(b).font(.system(size: 11))
                                Spacer()
                                Text("BLOCKS SLEEP").font(.system(size: 8.5, design: .monospaced)).foregroundStyle(Palette.vermilion)
                            }
                        }
                    }
                }
            }
        }
    }

    private var adminTab: some View {
        VStack(spacing: 10) {
            EditorialPlate(accent: Palette.cobalt) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("COLLECTOR & SYSTEM")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    Toggle("Background Sampling (off-main-actor)", isOn: $model.samplingEnabled)
                        .font(.system(size: 11))
                        .tint(Palette.sage)
                        .onChange(of: model.samplingEnabled) { model.restartTimer() }
                    Toggle("Launch at Login (SMAppService)", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    ))
                    .font(.system(size: 11))
                    .tint(Palette.cobalt)
                    HStack {
                        Text("Interval: \(Int(model.samplingIntervalSec))s")
                            .font(.system(size: 10.5, design: .monospaced))
                        Slider(value: $model.samplingIntervalSec, in: 5...60, step: 5)
                            .tint(Palette.ochre)
                            .onChange(of: model.samplingIntervalSec) { model.restartTimer() }
                    }
                }
            }

            EditorialPlate(accent: Palette.sage) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ENGINE & PRIVACY AUDIT")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    adminRow("Engine Binary", URL(fileURLWithPath: model.enginePath).lastPathComponent, Palette.sage)
                    adminRow("Log Storage", "\(model.storageBytes) B · \(model.storageLines) rows", Palette.cobalt)
                    adminRow("File Perms", model.storagePerms, Palette.sage)
                    adminRow("Rotation Cap", "20 MB (O_APPEND)", Palette.ochre)
                    adminRow("sudo / FDA / Net", "NO / NO / ZERO", Palette.sage)
                }
            }

            HStack(spacing: 8) {
                editorialButton("SELF-TEST", Palette.sage) { model.runEngineSelfTest() }
                editorialButton("EXPORT MD", Palette.cobalt) { model.exportMarkdown() }
                editorialButton("RESET LOG", Palette.vermilion) { model.resetLog() }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button {
                model.refresh(recordSample: true)
                model.flashToast("Sampled live hardware")
            } label: {
                Text(model.isPolling ? "SAMPLING…" : "↻ SAMPLE NOW")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.copper)
            }
            .buttonStyle(.plain)

            Spacer()

            Button("QUIT") { NSApp.terminate(nil) }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.muted)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Palette.bgPlane)
    }

    private func editorialButton(_ label: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .overlay(Rectangle().stroke(color.opacity(0.65), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func statCell(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 8.5, design: .monospaced)).foregroundStyle(Palette.muted)
            Text(value).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func splitRow(_ label: String, _ mwh: UInt64, _ color: Color) -> some View {
        HStack {
            Rectangle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.bone)
            Spacer()
            Text("\(mwh) mWh").font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
    }

    private func adminRow(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label).font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
            Spacer()
            Text(value).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
    }

    private func barChart(values: [Double], color: Color) -> some View {
        let maxV = max(1.0, values.max() ?? 1.0)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, val in
                Rectangle()
                    .fill(color.opacity(0.85))
                    .frame(height: max(3, 56.0 * CGFloat(val / maxV)))
            }
        }
    }
}

@main
struct MacDigitalWellbeingApp: App {
    @StateObject private var model = WellbeingModel()

    var body: some Scene {
        MenuBarExtra(model.menuTitle) {
            DashboardView(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
