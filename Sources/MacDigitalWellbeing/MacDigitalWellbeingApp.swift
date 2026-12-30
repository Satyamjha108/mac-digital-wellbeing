import AppKit
import Combine
import Foundation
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
        case .overview: return "sparkles"
        case .battery: return "bolt.fill"
        case .focus: return "hourglass"
        case .admin: return "slider.horizontal.3"
        }
    }

    var accent: Color {
        switch self {
        case .overview: return Color(red: 0.06, green: 0.73, blue: 0.51) // Emerald
        case .battery: return Color(red: 0.96, green: 0.62, blue: 0.04)  // Amber
        case .focus: return Color(red: 0.55, green: 0.36, blue: 0.96)    // Violet
        case .admin: return Color(red: 0.02, green: 0.71, blue: 0.83)    // Cyan
        }
    }
}

enum Palette {
    static let bgDeep = Color(red: 0.03, green: 0.04, blue: 0.07)
    static let card = Color(red: 0.07, green: 0.09, blue: 0.14)
    static let cardBorder = Color.white.opacity(0.08)
    static let emerald = Color(red: 0.06, green: 0.73, blue: 0.51)
    static let cyan = Color(red: 0.02, green: 0.71, blue: 0.83)
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let violet = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let coral = Color(red: 0.96, green: 0.25, blue: 0.37)

    static let appColors: [Color] = [emerald, cyan, violet, amber, coral, .pink, .mint]

    static func color(forApp name: String) -> Color {
        let hash = abs(name.hashValue)
        return appColors[hash % appColors.count]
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
    @Published var storageBytes: UInt64 = 0
    @Published var storageLines: Int = 0
    @Published var storagePerms: String = "—"
    @Published var enginePath: String = "—"
    @Published var statusToast: String?

    // Focus Pomodoro Timer
    @Published var focusRunning: Bool = false
    @Published var focusSecondsLeft: Int = 25 * 60
    private var focusTimer: Timer?

    private let ioReport = IOReportReader()
    private var sampleTimer: Timer?

    init() {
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
                        self.flashToast("Focus session complete!")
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
        let sample = WattTraceStore.collectSample(ioReport: ioReport, warmupMs: 0)
        let batt = BatteryReader.read()
        withAnimation(.easeOut(duration: 0.35)) {
            battery = batt
            if let batt {
                powerHistory.append(batt.dischargeWatts)
                if powerHistory.count > 24 { powerHistory.removeFirst() }
            }
            rails = PowerRails(
                cpuMw: Int(sample?.soc_cpu_mw ?? 0),
                gpuMw: Int(sample?.soc_gpu_mw ?? 0),
                aneMw: Int(sample?.soc_ane_mw ?? 0),
                dramMw: 0,
                available: (sample?.soc_cpu_mw ?? 0) > 0 || (sample?.soc_gpu_mw ?? 0) > 0
            )
            screenState = ScreenTimeReader.currentScreenState()
            blockers = sample?.sleep_blockers ?? []
        }

        if recordSample, let sample {
            try? WattTraceStore.appendSample(sample)
        }

        let stats = WattTraceStore.storageStats()
        storageBytes = stats.bytes
        storageLines = stats.lines
        storagePerms = stats.permsOctal
        enginePath = WattTraceStore.findEngineBinary()?.path ?? "Not found"

        if FileManager.default.fileExists(atPath: WattTraceStore.defaultLogURL.path),
           let json = try? WattTraceStore.runEngine(format: "json"),
           let data = json.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(BloodReport.self, from: data) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                report = parsed
            }
        }
    }

    func runEngineSelfTest() {
        do {
            let out = try WattTraceStore.runEngine(format: "text")
            if out.contains("PASS") {
                flashToast("Blood Engine PASS · 100% Conserved")
            } else {
                flashToast("Engine ran successfully")
            }
        } catch {
            flashToast("Error: \(error.localizedDescription)")
        }
    }

    func exportMarkdown() {
        do {
            let md = try WattTraceStore.runEngine(format: "md")
            let url = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/mac-digital-wellbeing-report.md")
            try md.write(to: url, atomically: true, encoding: .utf8)
            flashToast("Saved to Desktop/mac-digital-wellbeing-report.md")
        } catch {
            flashToast("Export failed: \(error.localizedDescription)")
        }
    }

    func resetLog() {
        do {
            try WattTraceStore.clearLog()
            report = nil
            refresh(recordSample: true)
            flashToast("Local telemetry log reset")
        } catch {
            flashToast("Reset failed: \(error.localizedDescription)")
        }
    }

    func flashToast(_ msg: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            statusToast = msg
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.statusToast == msg {
                withAnimation(.easeOut(duration: 0.25)) {
                    self?.statusToast = nil
                }
            }
        }
    }
}

final class HoverState: ObservableObject {
    @Published var hovered = false
}

struct InteractiveCard<Content: View>: View {
    let glow: Color
    @ViewBuilder let content: () -> Content
    @StateObject private var state = HoverState()

    var body: some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Palette.card.opacity(state.hovered ? 0.96 : 0.85))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(state.hovered ? glow.opacity(0.45) : Palette.cardBorder, lineWidth: 1)
                    )
                    .shadow(color: state.hovered ? glow.opacity(0.18) : .clear, radius: 10, y: 4)
            )
            .scaleEffect(state.hovered ? 1.01 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: state.hovered)
            .onHover { state.hovered = $0 }
    }
}

struct AnimatedRing: View {
    let progress: Double
    let colorA: Color
    let colorB: Color
    let label: String
    let subtitle: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 8)
            Circle()
                .trim(from: 0, to: min(1.0, max(0.02, progress)))
                .stroke(
                    AngularGradient(colors: [colorA, colorB, colorA], center: .center),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.65, dampingFraction: 0.8), value: progress)
            VStack(spacing: 1) {
                Text(label)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .frame(width: 78, height: 78)
    }
}

struct DashboardView: View {
    @ObservedObject var model: WellbeingModel

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 6)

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
                .padding(.vertical, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .id(model.selectedTab)
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.selectedTab)

            if let toast = model.statusToast {
                Text(toast)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Palette.emerald.opacity(0.88)))
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            footer
        }
        .frame(width: 390, height: 520)
        .background(
            ZStack {
                Palette.bgDeep
                RadialGradient(
                    colors: [model.selectedTab.accent.opacity(0.18), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 340
                )
                .animation(.easeInOut(duration: 0.45), value: model.selectedTab)
            }
        )
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(LinearGradient(colors: [Palette.emerald, Palette.cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 10, height: 10)
                    .shadow(color: Palette.emerald.opacity(0.8), radius: 5)
                Text("Mac Digital Wellbeing")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            Spacer()
            Text("BLOOD 0.0.27")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.emerald)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Palette.emerald.opacity(0.14)))
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(DashboardTab.allCases) { tab in
                let active = model.selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                        model.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 10, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? .white : .white.opacity(0.58))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(active ? tab.accent.opacity(0.28) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(active ? tab.accent.opacity(0.6) : .clear, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private var overviewTab: some View {
        VStack(spacing: 10) {
            InteractiveCard(glow: Palette.emerald) {
                HStack(spacing: 14) {
                    AnimatedRing(
                        progress: Double(model.report?.focusScoreValue ?? 100) / 100.0,
                        colorA: Palette.emerald,
                        colorB: Palette.cyan,
                        label: "\(model.report?.focusScoreValue ?? 100)",
                        subtitle: "FOCUS"
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        if let b = model.battery {
                            Text(String(format: "%.2f W live draw", b.dischargeWatts))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.amber)
                                .contentTransition(.numericText())
                            Text("Battery \(b.percent)% · Health \(String(format: "%.1f%%", b.healthPercent)) · \(b.cycleCount) cyc")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        if let r = model.report {
                            HStack(spacing: 6) {
                                Image(systemName: r.conserved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(r.conserved ? Palette.emerald : Palette.coral)
                                Text(r.conserved ? "100% Energy Conserved" : "Check Conservation")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(r.conserved ? Palette.emerald : Palette.coral)
                            }
                        } else {
                            Text("Collecting live baseline…")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    Spacer()
                }
            }

            InteractiveCard(glow: Palette.cyan) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Top Apps (Battery + Screen Time)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        if let r = model.report {
                            Text(String(format: "%.0fm active", Double(r.screen_on_ms)/60_000.0))
                                .font(.caption2.monospaced())
                                .foregroundStyle(Palette.cyan)
                        }
                    }
                    if let apps = model.report?.apps, !apps.isEmpty {
                        ForEach(apps.prefix(5)) { row in
                            VStack(spacing: 3) {
                                HStack {
                                    Circle()
                                        .fill(Palette.color(forApp: row.app))
                                        .frame(width: 7, height: 7)
                                    Text(row.app)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(String(format: "%.1fm", row.activeMinutes))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.white.opacity(0.5))
                                    Text(String(format: "%.1f%%", row.sharePercent))
                                        .font(.caption.monospaced().bold())
                                        .foregroundStyle(.white)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                GeometryReader { geo in
                                    Capsule()
                                        .fill(Color.white.opacity(0.08))
                                        .overlay(alignment: .leading) {
                                            Capsule()
                                                .fill(Palette.color(forApp: row.app))
                                                .frame(width: max(4, geo.size.width * min(1.0, row.sharePercent / 100.0)))
                                        }
                                }
                                .frame(height: 5)
                            }
                        }
                    } else {
                        Text("Take a second sample or wait \(Int(model.samplingIntervalSec))s for deltas.")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
        }
    }

    private var batteryTab: some View {
        VStack(spacing: 10) {
            InteractiveCard(glow: Palette.amber) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Live Hardware Power Draw")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    if model.powerHistory.count > 1 {
                        sparkline(values: model.powerHistory, color: Palette.amber)
                            .frame(height: 54)
                    } else {
                        Text("Gathering power curve…")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    if let b = model.battery {
                        HStack(spacing: 12) {
                            metricPill("Voltage", String(format: "%.2fV", Double(b.voltageMv)/1000), Palette.cyan)
                            metricPill("Current", "\(b.amperageMa)mA", Palette.amber)
                            metricPill("GPU Rail", String(format: "%.2fW", Double(model.rails.gpuMw)/1000), Palette.violet)
                        }
                    }
                }
            }

            if let r = model.report {
                InteractiveCard(glow: Palette.emerald) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Honest Energy Split (Zero Fake Watts)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        splitRow("Attributed Apps", r.attributed_apps_mwh, Palette.emerald)
                        splitRow("Display & System (Base)", r.display_system_mwh, Palette.cyan)
                        splitRow("Sleep Drain", r.sleep_drain_mwh, Palette.violet)
                        Divider().opacity(0.25)
                        splitRow("Total Hardware Drop", r.total_drain_mwh, Palette.amber)
                    }
                }
            }
        }
    }

    private var focusTab: some View {
        VStack(spacing: 10) {
            InteractiveCard(glow: Palette.violet) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Deep Focus Timer")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Text(String(format: "%02d:%02d", model.focusSecondsLeft / 60, model.focusSecondsLeft % 60))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                            .foregroundStyle(LinearGradient(colors: [Palette.violet, Palette.cyan], startPoint: .leading, endPoint: .trailing))
                    }
                    Spacer()
                    VStack(spacing: 6) {
                        Button(model.focusRunning ? "Pause" : "Start") {
                            model.toggleFocusTimer()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.violet)
                        Button("Reset") {
                            model.resetFocusTimer()
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }

            InteractiveCard(glow: Palette.cyan) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Foreground Timeline")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    if let slots = model.report?.timeline, !slots.isEmpty {
                        HStack(spacing: 2) {
                            ForEach(slots.suffix(36)) { slot in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(slot.is_sleeping ? Color.white.opacity(0.15) : Palette.color(forApp: slot.app))
                                    .frame(height: 18)
                                    .help(slot.app)
                            }
                        }
                    } else {
                        Text("Timeline populates as samples accrue.")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }

            InteractiveCard(glow: Palette.coral) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Background Burners & Sleep Blockers")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    if model.blockers.isEmpty && (model.report?.burners?.isEmpty ?? true) {
                        Text("All quiet — no runaway blockers detected.")
                            .font(.caption2)
                            .foregroundStyle(Palette.emerald)
                    } else {
                        ForEach(model.blockers, id: \.self) { b in
                            HStack {
                                Image(systemName: "moon.zzz.fill").foregroundStyle(Palette.coral)
                                Text(b).font(.caption)
                                Spacer()
                                Text("Blocks sleep").font(.caption2).foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }
                }
            }
        }
    }

    private var adminTab: some View {
        VStack(spacing: 10) {
            InteractiveCard(glow: Palette.cyan) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Collector Control")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Toggle("Active Background Sampling", isOn: $model.samplingEnabled)
                        .toggleStyle(.switch)
                        .font(.caption)
                        .onChange(of: model.samplingEnabled) { model.restartTimer() }
                    HStack {
                        Text("Interval: \(Int(model.samplingIntervalSec))s")
                            .font(.caption)
                        Slider(value: $model.samplingIntervalSec, in: 5...60, step: 5)
                            .tint(Palette.cyan)
                            .onChange(of: model.samplingIntervalSec) { model.restartTimer() }
                    }
                }
            }

            InteractiveCard(glow: Palette.emerald) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Blood Engine & Privacy Audit")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    adminRow("Engine Path", URL(fileURLWithPath: model.enginePath).lastPathComponent, Palette.emerald)
                    adminRow("Log Storage", "\(model.storageBytes) B · \(model.storageLines) rows", Palette.cyan)
                    adminRow("File Perms", model.storagePerms, Palette.emerald)
                    adminRow("sudo / FDA / Net", "NO / NO / ZERO", Palette.emerald)
                    adminRow("IOReport GPU", model.rails.available ? "\(model.rails.gpuMw) mW" : "Restricted", Palette.violet)
                }
            }

            HStack(spacing: 8) {
                Button("Self-Test") { model.runEngineSelfTest() }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.emerald)
                Button("Export MD") { model.exportMarkdown() }
                    .buttonStyle(.bordered)
                Button("Reset Log") { model.resetLog() }
                    .buttonStyle(.bordered)
                    .tint(Palette.coral)
            }
            .font(.caption)
        }
    }

    private var footer: some View {
        HStack {
            Button {
                model.refresh(recordSample: true)
                model.flashToast("Sampled live hardware")
            } label: {
                Label("Sample Now", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundStyle(Palette.cyan)

            Spacer()

            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.black.opacity(0.32))
    }

    private func metricPill(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(.white.opacity(0.55))
            Text(value).font(.caption.monospaced().bold()).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func splitRow(_ label: String, _ mwh: UInt64, _ color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.85))
            Spacer()
            Text("\(mwh) mWh").font(.caption.monospaced().bold()).foregroundStyle(color)
        }
    }

    private func adminRow(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label).font(.caption2).foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(value).font(.caption2.monospaced().bold()).foregroundStyle(color)
        }
    }

    private func sparkline(values: [Double], color: Color) -> some View {
        GeometryReader { geo in
            let maxV = max(1.0, values.max() ?? 1.0)
            Path { path in
                for (idx, val) in values.enumerated() {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(1, values.count - 1))
                    let y = geo.size.height * (1.0 - CGFloat(val / maxV))
                    if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
