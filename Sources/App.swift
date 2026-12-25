import SwiftUI
import ServiceManagement

@main
struct RedlineApp: App {
    @StateObject private var stats = Stats()
    @AppStorage("menuBarStyle") private var style = BarStyle.gauges

    init() {
        // Open at login by default; after the first launch the panel toggle is in charge.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didSetUpLoginItem") {
            try? SMAppService.mainApp.register()
            defaults.set(true, forKey: "didSetUpLoginItem")
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(stats: stats)
        } label: {
            Image(nsImage: MenuBarIcon.image(style: style, readings: stats.readings))
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Live stats

@MainActor
final class Stats: ObservableObject {
    @Published private(set) var cpu: Double = 0
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var memoryUsed: Double = 0
    @Published private(set) var temperature: Double?
    private(set) var memoryHistory: [Double] = []
    private(set) var temperatureHistory: [Double] = []
    @Published private(set) var fanSpeeds: [Double] = []

    let memoryTotal = MemoryReader.total
    private let historyLength = 60
    private let cpuReader = CPUReader()
    private let smc = SMC()
    private let thermal = ThermalReader()
    private var timer: Timer?

    init() {
        _ = cpuReader.usage() // prime the baseline
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    var memoryFraction: Double { memoryTotal > 0 ? memoryUsed / memoryTotal : 0 }

    var readings: [Reading] {
        var readings = [
            Reading(text: percent(cpu), health: .cpu(cpu), icon: "cpu", history: cpuHistory),
            Reading(text: percent(memoryFraction), health: .memory(memoryFraction), icon: "memorychip",
                    history: memoryHistory),
        ]
        if let temperature {
            readings.append(Reading(text: "\(Int(temperature.rounded()))°", health: .temperature(temperature),
                                    icon: "thermometer.medium", history: temperatureHistory))
        }
        return readings
    }

    private func refresh() {
        cpu = cpuReader.usage()
        cpuHistory = appending(cpu, to: cpuHistory)
        memoryUsed = MemoryReader.used()
        memoryHistory = appending(memoryFraction, to: memoryHistory)
        temperature = thermal.cpuTemperature()
        if let temperature { temperatureHistory = appending(temperature / 105, to: temperatureHistory) }
        fanSpeeds = smc?.fanSpeeds() ?? []
    }

    private func appending(_ value: Double, to history: [Double]) -> [Double] {
        Array((history + [value]).suffix(historyLength))
    }
}

func percent(_ fraction: Double) -> String {
    "\(Int((fraction * 100).rounded()))%"
}

func gigabytes(_ bytes: Double) -> String {
    String(format: "%.1f GB", bytes / 1_073_741_824)
}

// MARK: - Panel

struct PanelView: View {
    @ObservedObject var stats: Stats
    @AppStorage("menuBarStyle") private var style = BarStyle.gauges
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 8) {
            MetricCard(title: "CPU", value: percent(stats.cpu), health: .cpu(stats.cpu), history: stats.cpuHistory)
            MetricCard(title: "Memory", value: percent(stats.memoryFraction),
                       detail: "\(gigabytes(stats.memoryUsed)) of \(gigabytes(stats.memoryTotal))",
                       health: .memory(stats.memoryFraction), history: stats.memoryHistory)
            if let temperature = stats.temperature {
                MetricCard(title: "Temperature", value: "\(Int(temperature.rounded()))°",
                           detail: fanSummary, health: .temperature(temperature), history: stats.temperatureHistory)
            }

            HStack(spacing: 8) {
                Picker("Menu bar style", selection: $style) {
                    ForEach(BarStyle.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Menu {
                    Toggle("Open at login", isOn: $launchAtLogin)
                    Button("Activity Monitor") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                    }
                    Divider()
                    Button("Quit Redline") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .padding(.top, 4)
        }
        .padding(12)
        .frame(width: 300)
        .onChange(of: launchAtLogin) { _, enabled in
            do {
                if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    /// Fan speed, or nil on Macs without fans.
    private var fanSummary: String? {
        guard let fastest = stats.fanSpeeds.max() else { return nil }
        return fastest < 1 ? "Fans off" : "Fans \(Int(fastest)) RPM"
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    var detail: String?
    let health: Health
    let history: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(.callout.weight(.medium))
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(value).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            Sparkline(values: history, color: Color(nsColor: health.color))
                .frame(height: 28)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let step = geo.size.width / CGFloat(max(values.count - 1, 1))
            let points = values.enumerated().map { i, v in
                CGPoint(x: CGFloat(i) * step, y: geo.size.height * (1 - CGFloat(min(max(v, 0), 1))))
            }
            if points.count > 1 {
                Path { path in
                    path.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                    points.forEach { path.addLine(to: $0) }
                    path.addLine(to: CGPoint(x: points.last!.x, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.05)],
                                     startPoint: .top, endPoint: .bottom))
                Path { path in
                    path.addLines(points)
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
    }
}
