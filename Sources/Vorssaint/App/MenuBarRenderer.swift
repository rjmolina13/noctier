// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// A live reading the user can pin next to the menu bar icon.
enum MenuBarMetric: String, CaseIterable, Identifiable {
    case cpu, gpu, memory, cpuTemperature, gpuTemperature, batteryTemperature, network, diskUsage, diskActivity, battery, batteryTime, peripheralBattery, power, fanSpeed, connectedDevices

    var id: String { rawValue }

    var defaultsKey: String {
        switch self {
        case .cpu: return DefaultsKey.menuBarCPU
        case .gpu: return DefaultsKey.menuBarGPU
        case .memory: return DefaultsKey.menuBarMemory
        case .cpuTemperature: return DefaultsKey.menuBarCPUTemperature
        case .gpuTemperature: return DefaultsKey.menuBarGPUTemperature
        case .batteryTemperature: return DefaultsKey.menuBarBatteryTemperature
        case .network: return DefaultsKey.menuBarNetwork
        case .diskUsage: return DefaultsKey.menuBarDiskUsage
        case .diskActivity: return DefaultsKey.menuBarDiskActivity
        case .battery: return DefaultsKey.menuBarBattery
        case .batteryTime: return DefaultsKey.menuBarBatteryTime
        case .peripheralBattery: return DefaultsKey.menuBarPeripheralBattery
        case .power: return DefaultsKey.menuBarPower
        case .connectedDevices: return DefaultsKey.menuBarConnectedDevices
        case .fanSpeed: return DefaultsKey.menuBarFanSpeed
        }
    }

    var symbolName: String {
        switch self {
        case .cpu: return "cpu"
        case .gpu: return "rectangle.connected.to.line.below"
        case .memory: return "memorychip"
        case .cpuTemperature: return "cpu"
        case .gpuTemperature: return "rectangle.connected.to.line.below"
        case .batteryTemperature: return "battery.100"
        case .network: return "network"
        case .diskUsage: return "internaldrive"
        case .diskActivity: return "internaldrive.fill"
        case .battery: return "battery.100"
        case .batteryTime: return "clock"
        case .peripheralBattery: return "keyboard"
        case .connectedDevices: return "cable.connector"
        case .power: return "powerplug.fill"
        case .fanSpeed: return "fanblades"
        }
    }

    func title(_ strings: Strings) -> String {
        switch self {
        case .cpu: return strings.monitorShowCPU
        case .gpu: return strings.monitorShowGPU
        case .memory: return strings.monitorShowMemory
        case .cpuTemperature: return strings.monitorShowCPUTemperature
        case .gpuTemperature: return strings.monitorShowGPUTemperature
        case .batteryTemperature: return strings.monitorShowBatteryTemperature
        case .network: return strings.monitorShowNetwork
        case .diskUsage: return strings.monitorItemDiskUsage
        case .diskActivity: return strings.monitorItemDiskActivity
        case .battery: return strings.batteryLabel
        case .batteryTime: return FeatureStrings.batteryTime(L10n.shared.language).title
        case .peripheralBattery: return strings.monitorShowPeripheralBattery
        case .connectedDevices: return FeatureStrings.connectedDevices(L10n.shared.language).title
        case .power: return strings.monitorShowPowerLabel
        case .fanSpeed: return FeatureStrings.fanControl(L10n.shared.language).menuBarTitle
        }
    }

    static let defaultOrder: [MenuBarMetric] = [
        .cpu, .cpuTemperature,
        .gpu, .gpuTemperature,
        .memory,
        .battery, .batteryTime, .batteryTemperature, .peripheralBattery,
        .network, .diskUsage, .diskActivity, .connectedDevices, .power, .fanSpeed,
    ]

    static func order(in defaults: UserDefaults) -> [MenuBarMetric] {
        let raw = defaults.string(forKey: DefaultsKey.menuBarMetricOrder) ?? ""
        return Defaults.sanitizedMenuBarMetricOrder(raw).compactMap(MenuBarMetric.init(rawValue:))
    }

    static func setOrder(_ order: [MenuBarMetric], in defaults: UserDefaults = .standard) {
        let raw = order.map(\.rawValue).joined(separator: ",")
        defaults.set(raw, forKey: DefaultsKey.menuBarMetricOrder)
    }

    /// The hub feature this metric belongs to; temperatures ride with their
    /// parent metric. A pinned metric whose feature is off in the hub stays
    /// pinned in defaults but stops rendering (and sampling) until it returns.
    var feature: AppFeature {
        switch self {
        case .cpu, .cpuTemperature: return .monitorCPU
        case .gpu, .gpuTemperature: return .monitorGPU
        case .memory: return .monitorMemory
        case .network: return .monitorNetwork
        case .diskUsage, .diskActivity: return .monitorDisk
        case .connectedDevices: return .connectedDevices
        case .battery, .batteryTime, .batteryTemperature, .peripheralBattery, .power: return .monitorPower
        case .fanSpeed: return .fanControl
        }
    }

    var isAvailableOnCurrentHardware: Bool {
        switch self {
        case .battery, .batteryTime, .batteryTemperature:
            return PowerSampler.hasInternalBattery
        case .fanSpeed:
            return SystemMonitor.fanTelemetryAvailable
        default:
            return true
        }
    }

    static func enabled(in defaults: UserDefaults) -> [MenuBarMetric] {
        order(in: defaults).filter {
            defaults.bool(forKey: $0.defaultsKey)
                && defaults.bool(forKey: $0.feature.availabilityKey)
                && $0.isAvailableOnCurrentHardware
        }
    }

    static func anyEnabled(in defaults: UserDefaults) -> Bool {
        allCases.contains {
            defaults.bool(forKey: $0.defaultsKey)
                && defaults.bool(forKey: $0.feature.availabilityKey)
                && $0.isAvailableOnCurrentHardware
        }
    }
}

enum MenuBarPreset: String, CaseIterable {
    case readable, dense

    static var current: MenuBarPreset {
        let raw = UserDefaults.standard.string(forKey: DefaultsKey.menuBarPreset) ?? ""
        let preset = Defaults.sanitizedMenuBarPreset(raw)
        return MenuBarPreset(rawValue: preset) ?? .dense
    }
}

/// How the Memory metric appears in the menu bar: a colored pressure dot, the
/// percentage of RAM in use, or both.
enum MemoryMenuBarStyle: String, CaseIterable {
    case dot, percent, both

    static var current: MemoryMenuBarStyle {
        let raw = UserDefaults.standard.string(forKey: DefaultsKey.menuBarMemoryStyle) ?? ""
        let style = Defaults.sanitizedMenuBarMemoryStyle(raw)
        return MemoryMenuBarStyle(rawValue: style) ?? .percent
    }

    var showsDot: Bool { self == .dot || self == .both }
    var showsPercent: Bool { self == .percent || self == .both }
}

/// Which memory figure the monitor displays across the menu bar and panel.
enum MonitorMemoryMetric: String, CaseIterable {
    case used, app

    static var current: MonitorMemoryMetric {
        let raw = UserDefaults.standard.string(forKey: DefaultsKey.monitorMemoryMetric) ?? ""
        let metric = Defaults.sanitizedMonitorMemoryMetric(raw)
        return MonitorMemoryMetric(rawValue: metric) ?? .used
    }

    func value(in snapshot: SystemSnapshot) -> UInt64? {
        MetricFormat.selectedMemory(used: snapshot.memoryUsed,
                                    app: snapshot.memoryAppUsed,
                                    metric: rawValue)
    }

    func history(in snapshot: SystemSnapshot) -> [Double] {
        self == .app ? snapshot.memoryAppHistory : snapshot.memoryHistory
    }

    func title(in strings: Strings) -> String {
        self == .app ? strings.memoryMetricApp : strings.memoryMetricUsed
    }
}

enum MenuBarLabelStyle: String, CaseIterable {
    case compact, classic

    static var current: MenuBarLabelStyle {
        let raw = UserDefaults.standard.string(forKey: DefaultsKey.menuBarLabelStyle) ?? ""
        let style = Defaults.sanitizedMenuBarLabelStyle(raw)
        return MenuBarLabelStyle(rawValue: style) ?? .compact
    }
}

/// One drawable piece of the menu bar text: plain (adaptive) text, or the memory
/// pressure dot, which carries a green/yellow/red color.
enum MenuBarSegment {
    case text(String)
    case symbol(String)
    case largeSymbol(String)
    case metricBlock(label: String, value: String, minimumValue: String, style: MenuBarBlockStyle,
                     pressure: MemoryPressure?, warning: BatteryWarning = .none)
    case cleanMetricBlock(label: String?, value: String, minimumValue: String, style: MenuBarBlockStyle,
                          pressure: MemoryPressure?, warning: BatteryWarning = .none)
    case usageBarBlock(label: String, fraction: Double?, style: MenuBarBlockStyle, pressure: MemoryPressure?)
    case networkBlock(down: String, up: String, style: MenuBarBlockStyle)
    case diskActivityBlock(read: String, write: String, style: MenuBarBlockStyle)
    case verticalLabelRateBlock(label: String?, top: String, bottom: String, style: MenuBarBlockStyle)
    case batteryBlock(percent: Int, isCharging: Bool, externalConnected: Bool,
                      warning: BatteryWarning = .none, style: MenuBarBlockStyle)
    case batteryPillBlock(percent: Int, isCharging: Bool, externalConnected: Bool,
                          warning: BatteryWarning = .none, style: MenuBarBlockStyle)
    case batteryIconOnlyBlock(percent: Int, isCharging: Bool, externalConnected: Bool,
                              warning: BatteryWarning = .none, style: MenuBarBlockStyle)
    case dividerBlock(single: Bool)
    case dot(MemoryPressure)
    case blockSpacer(CGFloat)
    case separator
    indirect case verticalOffset(CGFloat, MenuBarSegment)
}

enum MenuBarBlockStyle {
    case readable, dense
}

/// Builds the compact content shown next to the icon.
///
/// Output is a list of segments so two consumers stay in sync: the status item
/// turns them into a colored attributed string, and the onboarding preview into
/// SwiftUI views. Labels are intentionally abbreviated because the menu bar is
/// a scarce space, especially on notched MacBooks.
enum MenuBarRenderer {
    private static let stackedFontSize: CGFloat = 9.4
    private static let singleLineFontSize: CGFloat = 11.6
    private static let statusTextGapColumns = 1
    private static let countdownColumns = 7
    private static let glyphAndButtonChrome: CGFloat = 26
    private static let separatorWidth = 3
    private static let rateBlockReservedLines = [
        "↓999Kb", "↑999Kb", "R8888B", "W8888B",
        "↓8888M", "↑8888M", "R8888M", "W8888M",
    ]
    private static let blockImageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 300
        // The keys embed live metric values, so continuously changing numbers
        // mint new entries all day; the byte ceiling keeps that harmless.
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    /// Estimated bitmap bytes of a rendered block at 2x backing scale.
    private static func blockImageCost(_ image: NSImage) -> Int {
        max(1, Int(image.size.width * image.size.height) * 16)
    }

    private struct MetricItem {
        var metric: MenuBarMetric
        var segments: [MenuBarSegment]
        var width: Int
    }

    static func lines(for snapshot: SystemSnapshot,
                      metrics: [MenuBarMetric],
                      allowStacked: Bool = true) -> [[MenuBarSegment]] {
        let customEnabled = MenuBarCustomStatsSupport.isEnabled()
        let elementConfigs = MenuBarCustomStatsSupport.configs()
        let denseSegments = (customEnabled || !elementConfigs.isEmpty)
            ? customBlockSegments(for: snapshot,
                                  metrics: metrics,
                                  style: .dense,
                                  customStatsEnabled: customEnabled,
                                  elementConfigs: elementConfigs)
            : blockSegments(for: snapshot, metrics: metrics, style: .dense)
        return denseSegments.isEmpty ? [] : [denseSegments]
    }

    static func segments(for snapshot: SystemSnapshot,
                         metrics: [MenuBarMetric],
                         allowStacked: Bool = true) -> [MenuBarSegment] {
        var segments: [MenuBarSegment] = []
        for (index, line) in lines(for: snapshot, metrics: metrics, allowStacked: allowStacked).enumerated() {
            if index > 0 { segments.append(.text("\n")) }
            segments.append(contentsOf: line)
        }
        return segments
    }

    static func usesStackedLayout(for snapshot: SystemSnapshot,
                                  metrics: [MenuBarMetric],
                                  allowStacked: Bool = true) -> Bool {
        lines(for: snapshot, metrics: metrics, allowStacked: allowStacked).count > 1
    }

    static func statusFont(stacked: Bool) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: statusFontSize(stacked: stacked),
                                    weight: stacked ? .semibold : .medium)
    }

    static func statusFontSize(stacked: Bool) -> CGFloat {
        stacked ? stackedFontSize : singleLineFontSize
    }

    static func statusLineHeight(stacked: Bool) -> CGFloat {
        stacked ? 10.2 : 14
    }

    static func networkBlockFontSize(style: MenuBarBlockStyle) -> CGFloat {
        style == .readable ? 9.8 : 9.2
    }

    static func networkBlockLineHeight(style: MenuBarBlockStyle) -> CGFloat {
        style == .readable ? 11.0 : 10.0
    }

    static func rateBlockWidth(style: MenuBarBlockStyle) -> CGFloat {
        rateBlockWidth(candidates: rateBlockReservedLines, style: style)
    }

    static func usageBarSize(style: MenuBarBlockStyle,
                             showsPressure: Bool,
                             spacing: MenuBarMetricSpacing = .current) -> CGSize {
        let baseWidth: CGFloat
        if style == .readable {
            baseWidth = 21
        } else {
            baseWidth = spacing == .compact ? 17 : 19
        }
        return CGSize(width: baseWidth + (showsPressure ? 7 : 0),
                      height: style == .readable ? 22 : 20)
    }

    static func reservedStatusItemLength(for metrics: [MenuBarMetric],
                                         includesCountdown: Bool,
                                         allowStacked: Bool = true) -> CGFloat {
        let preset = MenuBarPreset.current
        let stacked = !includesCountdown && estimatedUsesStackedLayout(for: metrics,
                                                                       preset: preset,
                                                                       allowStacked: allowStacked)
        let font = statusFont(stacked: stacked)
        let estimated = NSMutableAttributedString()
        if includesCountdown {
            estimated.append(NSAttributedString(string: "888 min  "))
        }
        let fanCount = metrics.contains(.fanSpeed) ? SystemMonitor.fanTelemetryCount : 0
        estimated.append(attributed(for: estimatedSnapshot(fanCount: fanCount),
                                    metrics: metrics,
                                    allowStacked: allowStacked && !includesCountdown,
                                    linePrefix: includesCountdown ? " " : ""))
        guard estimated.length > 0 else { return NSStatusItem.variableLength }

        estimated.addAttribute(.font, value: font, range: NSRange(location: 0, length: estimated.length))
        let rect = estimated.boundingRect(with: NSSize(width: 2000, height: 80),
                                          options: [.usesLineFragmentOrigin, .usesFontLeading])
        return ceil(glyphAndButtonChrome + rect.width + 8)
    }

    static func reservedContentColumns(for metrics: [MenuBarMetric],
                                       includesCountdown: Bool,
                                       allowStacked: Bool = true) -> Int {
        let columns = reservedColumns(for: metrics,
                                      includesCountdown: includesCountdown,
                                      allowStacked: allowStacked)
        return columns > 0 ? columns + statusTextGapColumns : 0
    }

    private static func blockSegments(for snapshot: SystemSnapshot,
                                      metrics: [MenuBarMetric],
                                      style: MenuBarBlockStyle) -> [MenuBarSegment] {
        var groups: [[MenuBarSegment]] = []
        let appearance = MenuBarMetricAppearance.current
        let usesBars = appearance == .bars
        let combineTemperatures = appearance.allowsCombinedTemperatures
            && UserDefaults.standard.bool(forKey: DefaultsKey.menuBarCombineTemperatures)
        let enabled = Set(metrics)
        var renderedCPU = false
        var renderedGPU = false
        var renderedBattery = false

        for metric in metrics {
            switch metric {
            case .cpu, .cpuTemperature:
                if combineTemperatures {
                    guard !renderedCPU else { break }
                    renderedCPU = true
                    let usageFraction = enabled.contains(.cpu) ? snapshot.cpuUsage : nil
                    let usage = usageFraction.map(percent)
                    let temperature = enabled.contains(.cpuTemperature) ? snapshot.cpuTemperature.map(temperatureCompact) : nil
                    if usesBars {
                        let group = usageAndTemperatureSegments(label: "CPU",
                                                                fraction: usageFraction,
                                                                temperature: temperature,
                                                                style: style)
                        if !group.isEmpty { groups.append(group) }
                    } else if let value = combinedComponentValue(primary: usage, temperature: temperature) {
                        groups.append([.metricBlock(label: combinedComponentLabel("CPU",
                                                                                  hasPrimary: usage != nil,
                                                                                  hasTemperature: temperature != nil),
                                                    value: value,
                                                    minimumValue: minimumCombinedValue(primary: usage != nil,
                                                                                       temperature: temperature != nil),
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                guard metric == .cpu else {
                    if let temperature = snapshot.cpuTemperature {
                        groups.append([.metricBlock(label: temperatureLabel("CPU"),
                                                    value: temperatureCompact(temperature),
                                                    minimumValue: "999°",
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                if let usage = snapshot.cpuUsage {
                    if usesBars {
                        groups.append([.usageBarBlock(label: "CPU",
                                                      fraction: usage,
                                                      style: style,
                                                      pressure: nil)])
                    } else {
                        groups.append([.metricBlock(label: "CPU",
                                                    value: percent(usage),
                                                    minimumValue: "100%",
                                                    style: style,
                                                    pressure: nil)])
                    }
                }
            case .gpu, .gpuTemperature:
                if combineTemperatures {
                    guard !renderedGPU else { break }
                    renderedGPU = true
                    let usageFraction = enabled.contains(.gpu) ? snapshot.gpuUsage : nil
                    let usage = usageFraction.map(percent)
                    let temperature = enabled.contains(.gpuTemperature) ? snapshot.gpuTemperature.map(temperatureCompact) : nil
                    if usesBars {
                        let group = usageAndTemperatureSegments(label: "GPU",
                                                                fraction: usageFraction,
                                                                temperature: temperature,
                                                                style: style)
                        if !group.isEmpty { groups.append(group) }
                    } else if let value = combinedComponentValue(primary: usage, temperature: temperature) {
                        groups.append([.metricBlock(label: combinedComponentLabel("GPU",
                                                                                  hasPrimary: usage != nil,
                                                                                  hasTemperature: temperature != nil),
                                                    value: value,
                                                    minimumValue: minimumCombinedValue(primary: usage != nil,
                                                                                       temperature: temperature != nil),
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                guard metric == .gpu else {
                    if let temperature = snapshot.gpuTemperature {
                        groups.append([.metricBlock(label: temperatureLabel("GPU"),
                                                    value: temperatureCompact(temperature),
                                                    minimumValue: "999°",
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                if let usage = snapshot.gpuUsage {
                    if usesBars {
                        groups.append([.usageBarBlock(label: "GPU",
                                                      fraction: usage,
                                                      style: style,
                                                      pressure: nil)])
                    } else {
                        groups.append([.metricBlock(label: "GPU",
                                                    value: percent(usage),
                                                    minimumValue: "100%",
                                                    style: style,
                                                    pressure: nil)])
                    }
                }
            case .memory:
                let memoryStyle = MemoryMenuBarStyle.current
                let memoryValue = MonitorMemoryMetric.current.value(in: snapshot)
                if usesBars {
                    groups.append([.usageBarBlock(label: "RAM",
                                                  fraction: MenuBarUsageBarSupport.memoryFraction(used: memoryValue,
                                                                                                  total: snapshot.memoryTotal),
                                                  style: style,
                                                  pressure: memoryStyle.showsDot ? snapshot.memoryPressure : nil)])
                } else {
                    let value = memoryStyle.showsPercent
                        ? MetricFormat.menuBarMemoryPercent(used: memoryValue, total: snapshot.memoryTotal)
                        : ""
                    groups.append([.metricBlock(label: "RAM",
                                                value: value,
                                                minimumValue: memoryStyle.showsPercent ? "100%" : "",
                                                style: style,
                                                pressure: memoryStyle.showsDot ? snapshot.memoryPressure : nil)])
                }
            case .network:
                if let down = snapshot.netDownBytesPerSec, let up = snapshot.netUpBytesPerSec {
                    groups.append([.networkBlock(down: MetricFormat.networkRateCompact(down),
                                                 up: MetricFormat.networkRateCompact(up),
                                                 style: style)])
                }
            case .diskUsage:
                if let disk = primaryDisk(from: snapshot.disk) {
                    let diskStyle = DiskMenuBarStyle.current
                    if usesBars && diskStyle.showsPercentage {
                        groups.append([.usageBarBlock(label: "DSK",
                                                      fraction: disk.usedFraction,
                                                      style: style,
                                                      pressure: nil)])
                    } else {
                        groups.append([.metricBlock(label: "DSK",
                                                    value: diskStyle.value(for: disk),
                                                    minimumValue: diskStyle.minimumValue,
                                                    style: style,
                                                    pressure: nil)])
                    }
                }
            case .diskActivity:
                if let activity = diskActivity(from: snapshot.disk) {
                    groups.append([.diskActivityBlock(read: MetricFormat.bytesPerSecCompact(activity.read),
                                                      write: MetricFormat.bytesPerSecCompact(activity.write),
                                                      style: style)])
                }
            case .battery, .batteryTemperature:
                if combineTemperatures {
                    guard !renderedBattery else { break }
                    renderedBattery = true
                    let charge = enabled.contains(.battery)
                        ? snapshot.power?.chargePercent.map { "\(max(0, min(100, $0)))%" }
                        : nil
                    let temperature = enabled.contains(.batteryTemperature)
                        ? snapshot.batteryTemperature.map(temperatureCompact)
                        : nil
                    if charge != nil, temperature != nil,
                       let value = combinedComponentValue(primary: charge, temperature: temperature) {
                        groups.append([.metricBlock(label: "BAT",
                                                    value: value,
                                                    minimumValue: "100% 999°",
                                                    style: style,
                                                    pressure: nil,
                                                    warning: batteryWarning(for: snapshot.power))])
                    } else if let chargePercent = enabled.contains(.battery) ? snapshot.power?.chargePercent : nil {
                        groups.append([.batteryBlock(percent: chargePercent,
                                                     isCharging: snapshot.power?.isCharging ?? false,
                                                     externalConnected: snapshot.power?.externalConnected ?? false,
                                                     warning: batteryWarning(for: snapshot.power),
                                                     style: style)])
                    } else if let temperature {
                        groups.append([.metricBlock(label: temperatureLabel("BAT"),
                                                    value: temperature,
                                                    minimumValue: "999°",
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                guard metric == .battery else {
                    if let temperature = snapshot.batteryTemperature {
                        groups.append([.metricBlock(label: temperatureLabel("BAT"),
                                                    value: temperatureCompact(temperature),
                                                    minimumValue: "999°",
                                                    style: style,
                                                    pressure: nil)])
                    }
                    break
                }
                if let charge = snapshot.power?.chargePercent {
                    groups.append([.batteryBlock(percent: charge,
                                                 isCharging: snapshot.power?.isCharging ?? false,
                                                 externalConnected: snapshot.power?.externalConnected ?? false,
                                                 warning: batteryWarning(for: snapshot.power),
                                                 style: style)])
                }
            case .batteryTime:
                if let power = snapshot.power,
                   let seconds = power.timeRemainingSeconds,
                   let value = BatteryTimeSupport.formatted(seconds: seconds) {
                    groups.append([.metricBlock(label: "BAT",
                                                value: value,
                                                minimumValue: "99h 59m",
                                                style: style,
                                                pressure: nil)])
                } else if let power = snapshot.power,
                          power.hasBattery, !power.externalConnected, !power.isCharging {
                    groups.append([.metricBlock(label: "BAT",
                                                value: "...",
                                                minimumValue: "99h 59m",
                                                style: style,
                                                pressure: nil)])
                }
            case .peripheralBattery:
                if let metricValue = PeripheralBatterySupport.menuBarMetric(for: snapshot.peripheralBatteries) {
                    groups.append([.metricBlock(label: metricValue.label,
                                                value: metricValue.value,
                                                minimumValue: "100%+9",
                                                style: style,
                                                pressure: nil)])
                }
            case .connectedDevices:
                let count = snapshot.connectedDevices.count
                guard count > 0 else { break }
                groups.append([.metricBlock(label: FeatureStrings.connectedDevices(L10n.shared.language).menuBarLabel,
                                            value: "\(count)",
                                            minimumValue: "99",
                                            style: style,
                                            pressure: nil)])
            case .power:
                if let power = snapshot.power,
                   let value = MenuBarCustomStatsSupport.powerMenuBarValue(
                    systemWatts: power.systemWatts,
                    adapterWatts: power.adapterWatts,
                    batteryWatts: power.batteryWatts,
                    isCharging: power.isCharging,
                    externalConnected: power.externalConnected,
                    hasBattery: power.hasBattery,
                    style: .powerSigned
                   ) {
                    groups.append([.metricBlock(label: "PWR",
                                                value: value,
                                                minimumValue: "-99W",
                                                style: style,
                                                pressure: nil)])
                }
            case .fanSpeed:
                if let value = FanControlPolicy.menuBarValue(for: snapshot.fanSpeeds) {
                    let minimumValue = Array(repeating: "20000", count: snapshot.fanSpeeds.count)
                        .joined(separator: "/")
                    groups.append([.metricBlock(label: "RPM",
                                                value: value,
                                                minimumValue: minimumValue,
                                                style: style,
                                                pressure: nil)])
                }
            }
        }
        return blockJoined(groups, style: style)
    }

    private static func usageAndTemperatureSegments(label: String,
                                                    fraction: Double?,
                                                    temperature: String?,
                                                    style: MenuBarBlockStyle) -> [MenuBarSegment] {
        var segments: [MenuBarSegment] = []
        if let fraction {
            segments.append(.usageBarBlock(label: label,
                                           fraction: fraction,
                                           style: style,
                                           pressure: nil))
        }
        if let temperature {
            if !segments.isEmpty {
                let spacing = MenuBarMetricSpacing.current
                if let width = MenuBarSpacingSupport.blockSpacerWidth(readableStyle: style == .readable,
                                                                      spacing: spacing) {
                    segments.append(.blockSpacer(width))
                } else {
                    segments.append(.text(MenuBarSpacingSupport.blockGlue(readableStyle: style == .readable,
                                                                          spacing: spacing)))
                }
            }
            segments.append(.metricBlock(label: temperatureLabel(label),
                                         value: temperature,
                                         minimumValue: "999°",
                                         style: style,
                                         pressure: nil))
        }
        return segments
    }

    private static func estimatedUsesStackedLayout(for metrics: [MenuBarMetric],
                                                   preset: MenuBarPreset,
                                                   allowStacked: Bool) -> Bool {
        false
    }

    private static func reservedColumns(for metrics: [MenuBarMetric],
                                        includesCountdown: Bool,
                                        allowStacked: Bool) -> Int {
        let preset = MenuBarPreset.current
        let items = estimatedMetricItems(for: metrics, preset: preset)
        guard !items.isEmpty else { return includesCountdown ? countdownColumns : 0 }

        if includesCountdown {
            return countdownColumns + 2 + joinedWidth(items, usesSeparators: true)
        }

        return joinedWidth(items, usesSeparators: preset != .dense)
    }

    private static func estimatedMetricItems(for metrics: [MenuBarMetric],
                                             preset: MenuBarPreset) -> [MetricItem] {
        metrics.map {
            MetricItem(metric: $0, segments: [], width: reservedWidth(for: $0, preset: preset))
        }
    }

    private static func reservedWidth(for metric: MenuBarMetric, preset: MenuBarPreset) -> Int {
        switch (preset, metric) {
        case (_, .cpu), (_, .gpu):
            return 11      // symbol + " CPU 100%"
        case (_, .memory):
            return MemoryMenuBarStyle.current.showsDot ? 13 : 11
        case (_, .cpuTemperature), (_, .gpuTemperature), (_, .batteryTemperature):
            return 11      // symbol + " CPU 999°" / " GPU 999°" / " BAT 999°"
        case (_, .peripheralBattery):
            return 12      // symbol + " KBD 100%+9"
        case (_, .network):
            return 15      // down symbol + 999Kb/1023K + up symbol + 999Kb/1023K
        case (_, .diskUsage):
            return DiskMenuBarStyle.current.showsPercentage ? 11 : 14
        case (_, .diskActivity):
            return 15      // R1.0G + W1.0G
        case (_, .battery), (_, .power):
            return 11      // symbol + " BAT 100%" / " PWR 99W"
        case (_, .batteryTime):
            return 12      // clock symbol + "99h 59m"
        case (_, .connectedDevices):
            return 6       // symbol + " 99"
        case (_, .fanSpeed):
            let count = max(1, SystemMonitor.fanTelemetryCount)
            return FanControlPolicy.menuBarWidthUnits(fanCount: count)
        }
    }

    private static func joinedWidth(_ items: [MetricItem], usesSeparators: Bool) -> Int {
        let separatorColumns = usesSeparators ? separatorWidth : 1
        let separators = max(0, items.count - 1) * separatorColumns
        return items.reduce(0) { $0 + $1.width } + separators
    }

    private static func joined(_ items: [MetricItem], usesSeparators: Bool) -> [MenuBarSegment] {
        var segments: [MenuBarSegment] = []
        for item in items {
            if !segments.isEmpty {
                segments.append(usesSeparators ? .separator : .text(" "))
            }
            segments.append(contentsOf: item.segments)
        }
        return segments
    }

    private static func blockJoined(_ groups: [[MenuBarSegment]], style: MenuBarBlockStyle) -> [MenuBarSegment] {
        let spacing = MenuBarMetricSpacing.current
        let glueSegment: MenuBarSegment
        if let width = MenuBarSpacingSupport.blockSpacerWidth(readableStyle: style == .readable, spacing: spacing) {
            glueSegment = .blockSpacer(width)
        } else {
            glueSegment = .text(MenuBarSpacingSupport.blockGlue(readableStyle: style == .readable, spacing: spacing))
        }
        var segments: [MenuBarSegment] = []
        for group in groups {
            if !segments.isEmpty { segments.append(glueSegment) }
            segments.append(contentsOf: group)
        }
        return segments
    }

    private struct CustomSegmentGroup {
        let segments: [MenuBarSegment]
        let dividerBefore: MenuBarDividerStyle
        let trailingGap: CGFloat?
    }

    /// Renders menu bar metrics with per-element styles, custom labels,
    /// vertical-label rate stacks, filled battery pill, dividers, and exact
    /// global or per-element spacing.
    private static func customBlockSegments(for snapshot: SystemSnapshot,
                                            metrics: [MenuBarMetric],
                                            style: MenuBarBlockStyle,
                                            customStatsEnabled: Bool,
                                            elementConfigs: [String: MenuBarElementConfig]) -> [MenuBarSegment] {
        var groups: [CustomSegmentGroup] = []
        let appearance = MenuBarMetricAppearance.current
        let combineTemperatures = appearance.allowsCombinedTemperatures
            && UserDefaults.standard.bool(forKey: DefaultsKey.menuBarCombineTemperatures)
        let enabled = Set(metrics)
        var renderedCPU = false
        var renderedGPU = false
        var renderedBattery = false

        func metricSegment(label: String?,
                           value: String,
                           minimumValue: String,
                           pressure: MemoryPressure?,
                           warning: BatteryWarning = .none) -> MenuBarSegment {
            if customStatsEnabled || label == nil {
                return .cleanMetricBlock(label: label,
                                         value: value,
                                         minimumValue: minimumValue,
                                         style: style,
                                         pressure: pressure,
                                         warning: warning)
            }
            return .metricBlock(label: label ?? "",
                                value: value,
                                minimumValue: minimumValue,
                                style: style,
                                pressure: pressure,
                                warning: warning)
        }

        for metric in metrics {
            let config = elementConfigs[metric.rawValue] ?? MenuBarElementConfig()
            let elementStyle = MenuBarCustomStatsSupport.effectiveStyle(
                for: metric.rawValue,
                customStatsEnabled: customStatsEnabled,
                globalAppearance: appearance,
                config: config
            )
            let divider = config.dividerBefore ?? .none
            let trailingGap = config.trailingGap.map { CGFloat($0) }
            let elementYOffset = config.verticalOffset.map { CGFloat($0) } ?? 0

            func appendGroup(_ segs: [MenuBarSegment]) {
                guard !segs.isEmpty else { return }
                let shifted = elementYOffset == 0 ? segs : segs.map { MenuBarSegment.verticalOffset(elementYOffset, $0) }
                groups.append(CustomSegmentGroup(segments: shifted,
                                                 dividerBefore: divider,
                                                 trailingGap: trailingGap))
            }

            switch metric {
            case .cpu, .cpuTemperature:
                let label = MenuBarCustomStatsSupport.resolvedLabel(for: "cpu",
                                                                    fallback: "CPU",
                                                                    customStatsEnabled: customStatsEnabled,
                                                                    config: elementConfigs["cpu"] ?? MenuBarElementConfig())
                if combineTemperatures {
                    guard !renderedCPU else { break }
                    renderedCPU = true
                    let cpuConfig = elementConfigs["cpu"] ?? MenuBarElementConfig()
                    let cpuStyle = MenuBarCustomStatsSupport.effectiveStyle(
                        for: "cpu", customStatsEnabled: customStatsEnabled,
                        globalAppearance: appearance, config: cpuConfig
                    )
                    let usageFraction = enabled.contains(.cpu) ? snapshot.cpuUsage : nil
                    let usage = usageFraction.map(percent)
                    let temperature = enabled.contains(.cpuTemperature) ? snapshot.cpuTemperature.map(temperatureCompact) : nil
                    if cpuStyle == .verticalBar {
                        appendGroup(usageAndTemperatureSegments(label: label ?? "CPU",
                                                                fraction: usageFraction,
                                                                temperature: temperature,
                                                                style: style))
                    } else if let value = combinedComponentValue(primary: usage, temperature: temperature) {
                        let resolvedLabel = label.map {
                            combinedComponentLabel($0, hasPrimary: usage != nil, hasTemperature: temperature != nil)
                        }
                        appendGroup([metricSegment(label: resolvedLabel,
                                                   value: value,
                                                   minimumValue: minimumCombinedValue(primary: usage != nil,
                                                                                      temperature: temperature != nil),
                                                   pressure: nil)])
                    }
                    break
                }
                guard metric == .cpu else {
                    if let temperature = snapshot.cpuTemperature {
                        let tempLabel = MenuBarCustomStatsSupport.resolvedLabel(
                            for: metric.rawValue,
                            fallback: temperatureLabel("CPU"),
                            customStatsEnabled: customStatsEnabled,
                            config: config
                        )
                        appendGroup([metricSegment(label: tempLabel,
                                                   value: temperatureCompact(temperature),
                                                   minimumValue: "999°",
                                                   pressure: nil)])
                    }
                    break
                }
                if let usage = snapshot.cpuUsage {
                    if elementStyle == .verticalBar {
                        appendGroup([.usageBarBlock(label: label ?? "CPU",
                                                    fraction: usage,
                                                    style: style,
                                                    pressure: nil)])
                    } else {
                        appendGroup([metricSegment(label: label,
                                                   value: percent(usage),
                                                   minimumValue: "100%",
                                                   pressure: nil)])
                    }
                }
            case .gpu, .gpuTemperature:
                let label = MenuBarCustomStatsSupport.resolvedLabel(for: "gpu",
                                                                    fallback: "GPU",
                                                                    customStatsEnabled: customStatsEnabled,
                                                                    config: elementConfigs["gpu"] ?? MenuBarElementConfig())
                if combineTemperatures {
                    guard !renderedGPU else { break }
                    renderedGPU = true
                    let gpuConfig = elementConfigs["gpu"] ?? MenuBarElementConfig()
                    let gpuStyle = MenuBarCustomStatsSupport.effectiveStyle(
                        for: "gpu", customStatsEnabled: customStatsEnabled,
                        globalAppearance: appearance, config: gpuConfig
                    )
                    let usageFraction = enabled.contains(.gpu) ? snapshot.gpuUsage : nil
                    let usage = usageFraction.map(percent)
                    let temperature = enabled.contains(.gpuTemperature) ? snapshot.gpuTemperature.map(temperatureCompact) : nil
                    if gpuStyle == .verticalBar {
                        appendGroup(usageAndTemperatureSegments(label: label ?? "GPU",
                                                                fraction: usageFraction,
                                                                temperature: temperature,
                                                                style: style))
                    } else if let value = combinedComponentValue(primary: usage, temperature: temperature) {
                        let resolvedLabel = label.map {
                            combinedComponentLabel($0, hasPrimary: usage != nil, hasTemperature: temperature != nil)
                        }
                        appendGroup([metricSegment(label: resolvedLabel,
                                                   value: value,
                                                   minimumValue: minimumCombinedValue(primary: usage != nil,
                                                                                      temperature: temperature != nil),
                                                   pressure: nil)])
                    }
                    break
                }
                guard metric == .gpu else {
                    if let temperature = snapshot.gpuTemperature {
                        let tempLabel = MenuBarCustomStatsSupport.resolvedLabel(
                            for: metric.rawValue,
                            fallback: temperatureLabel("GPU"),
                            customStatsEnabled: customStatsEnabled,
                            config: config
                        )
                        appendGroup([metricSegment(label: tempLabel,
                                                   value: temperatureCompact(temperature),
                                                   minimumValue: "999°",
                                                   pressure: nil)])
                    }
                    break
                }
                if let usage = snapshot.gpuUsage {
                    if elementStyle == .verticalBar {
                        appendGroup([.usageBarBlock(label: label ?? "GPU",
                                                    fraction: usage,
                                                    style: style,
                                                    pressure: nil)])
                    } else {
                        appendGroup([metricSegment(label: label,
                                                   value: percent(usage),
                                                   minimumValue: "100%",
                                                   pressure: nil)])
                    }
                }
            case .memory:
                let memoryStyle = MemoryMenuBarStyle.current
                let memoryValue = MonitorMemoryMetric.current.value(in: snapshot)
                let label = MenuBarCustomStatsSupport.resolvedLabel(for: "memory",
                                                                    fallback: customStatsEnabled ? "MEM" : "RAM",
                                                                    customStatsEnabled: customStatsEnabled,
                                                                    config: config)
                if elementStyle == .verticalBar {
                    appendGroup([.usageBarBlock(label: label ?? (customStatsEnabled ? "MEM" : "RAM"),
                                                fraction: MenuBarUsageBarSupport.memoryFraction(used: memoryValue,
                                                                                                total: snapshot.memoryTotal),
                                                style: style,
                                                pressure: memoryStyle.showsDot ? snapshot.memoryPressure : nil)])
                } else {
                    let value = memoryStyle.showsPercent
                        ? MetricFormat.menuBarMemoryPercent(used: memoryValue, total: snapshot.memoryTotal)
                        : ""
                    appendGroup([metricSegment(label: label,
                                               value: value,
                                               minimumValue: memoryStyle.showsPercent ? "100%" : "",
                                               pressure: memoryStyle.showsDot ? snapshot.memoryPressure : nil)])
                }
            case .network:
                if let down = snapshot.netDownBytesPerSec, let up = snapshot.netUpBytesPerSec {
                    let uploadFirst = UserDefaults.standard.bool(forKey: DefaultsKey.menuBarNetworkUploadFirst)
                    switch elementStyle {
                    case .verticalLabelRates:
                        let top = MetricFormat.networkRateMenuBar(uploadFirst ? up : down)
                        let bottom = MetricFormat.networkRateMenuBar(uploadFirst ? down : up)
                        let label = MenuBarCustomStatsSupport.resolvedLabel(for: "network",
                                                                            fallback: "NET",
                                                                            customStatsEnabled: customStatsEnabled,
                                                                            config: config)
                        appendGroup([.verticalLabelRateBlock(label: label, top: top, bottom: bottom, style: style)])
                    case .ratesOnly:
                        let top = MetricFormat.networkRateMenuBar(uploadFirst ? up : down)
                        let bottom = MetricFormat.networkRateMenuBar(uploadFirst ? down : up)
                        appendGroup([.verticalLabelRateBlock(label: nil, top: top, bottom: bottom, style: style)])
                    default:
                        appendGroup([.networkBlock(down: MetricFormat.networkRateCompact(down),
                                                   up: MetricFormat.networkRateCompact(up),
                                                   style: style)])
                    }
                }
            case .diskUsage:
                if let disk = primaryDisk(from: snapshot.disk) {
                    let diskStyle = DiskMenuBarStyle.current
                    let label = MenuBarCustomStatsSupport.resolvedLabel(for: "diskUsage",
                                                                        fallback: "DSK",
                                                                        customStatsEnabled: customStatsEnabled,
                                                                        config: config)
                    if elementStyle == .verticalBar && diskStyle.showsPercentage {
                        appendGroup([.usageBarBlock(label: label ?? "DSK",
                                                    fraction: disk.usedFraction,
                                                    style: style,
                                                    pressure: nil)])
                    } else {
                        appendGroup([metricSegment(label: label,
                                                   value: diskStyle.value(for: disk),
                                                   minimumValue: diskStyle.minimumValue,
                                                   pressure: nil)])
                    }
                }
            case .diskActivity:
                if let activity = diskActivity(from: snapshot.disk) {
                    switch elementStyle {
                    case .verticalLabelRates:
                        let label = MenuBarCustomStatsSupport.resolvedLabel(for: "diskActivity",
                                                                            fallback: "SSD",
                                                                            customStatsEnabled: customStatsEnabled,
                                                                            config: config)
                        appendGroup([.verticalLabelRateBlock(label: label,
                                                             top: MetricFormat.bytesPerSecMenuBar(activity.read),
                                                             bottom: MetricFormat.bytesPerSecMenuBar(activity.write),
                                                             style: style)])
                    case .ratesOnly:
                        appendGroup([.verticalLabelRateBlock(label: nil,
                                                             top: MetricFormat.bytesPerSecMenuBar(activity.read),
                                                             bottom: MetricFormat.bytesPerSecMenuBar(activity.write),
                                                             style: style)])
                    default:
                        appendGroup([.diskActivityBlock(read: MetricFormat.bytesPerSecCompact(activity.read),
                                                        write: MetricFormat.bytesPerSecCompact(activity.write),
                                                        style: style)])
                    }
                }
            case .battery, .batteryTemperature:
                let batConfig = elementConfigs["battery"] ?? MenuBarElementConfig()
                let batStyle = MenuBarCustomStatsSupport.effectiveStyle(
                    for: "battery", customStatsEnabled: customStatsEnabled,
                    globalAppearance: appearance, config: batConfig
                )
                let batLabel = MenuBarCustomStatsSupport.resolvedLabel(for: "battery",
                                                                       fallback: "BAT",
                                                                       customStatsEnabled: customStatsEnabled,
                                                                       config: batConfig)
                let batDivider = batConfig.dividerBefore ?? .none
                let batGap = batConfig.trailingGap.map { CGFloat($0) }

                func batteryChargeSegment(_ percent: Int) -> MenuBarSegment {
                    let charging = snapshot.power?.isCharging ?? false
                    let external = snapshot.power?.externalConnected ?? false
                    let warning = batteryWarning(for: snapshot.power)
                    switch batStyle {
                    case .batteryPill:
                        return .batteryPillBlock(percent: percent, isCharging: charging,
                                                 externalConnected: external, warning: warning, style: style)
                    case .batteryIconOnly:
                        return .batteryIconOnlyBlock(percent: percent, isCharging: charging,
                                                     externalConnected: external, warning: warning, style: style)
                    case .batteryPercentOnly:
                        return .cleanMetricBlock(label: nil,
                                                 value: "\(max(0, min(100, percent)))%",
                                                 minimumValue: "100%",
                                                 style: style,
                                                 pressure: nil,
                                                 warning: warning)
                    case .stacked:
                        return metricSegment(label: batLabel,
                                             value: "\(max(0, min(100, percent)))%",
                                             minimumValue: "100%",
                                             pressure: nil,
                                             warning: warning)
                    default:
                        return .batteryBlock(percent: percent, isCharging: charging,
                                             externalConnected: external, warning: warning, style: style)
                    }
                }

                if combineTemperatures {
                    guard !renderedBattery else { break }
                    renderedBattery = true
                    let charge = enabled.contains(.battery)
                        ? snapshot.power?.chargePercent.map { "\(max(0, min(100, $0)))%" }
                        : nil
                    let temperature = enabled.contains(.batteryTemperature)
                        ? snapshot.batteryTemperature.map(temperatureCompact)
                        : nil
                    if charge != nil, temperature != nil,
                       let value = combinedComponentValue(primary: charge, temperature: temperature) {
                        groups.append(CustomSegmentGroup(
                            segments: [metricSegment(label: batLabel,
                                                     value: value,
                                                     minimumValue: "100% 999°",
                                                     pressure: nil,
                                                     warning: batteryWarning(for: snapshot.power))],
                            dividerBefore: batDivider,
                            trailingGap: batGap
                        ))
                    } else if let chargePercent = enabled.contains(.battery) ? snapshot.power?.chargePercent : nil {
                        groups.append(CustomSegmentGroup(
                            segments: [batteryChargeSegment(chargePercent)],
                            dividerBefore: batDivider,
                            trailingGap: batGap
                        ))
                    } else if let temperature {
                        appendGroup([metricSegment(label: temperatureLabel("BAT"),
                                                   value: temperature,
                                                   minimumValue: "999°",
                                                   pressure: nil)])
                    }
                    break
                }
                guard metric == .battery else {
                    if let temperature = snapshot.batteryTemperature {
                        let tempLabel = MenuBarCustomStatsSupport.resolvedLabel(
                            for: metric.rawValue,
                            fallback: temperatureLabel("BAT"),
                            customStatsEnabled: customStatsEnabled,
                            config: config
                        )
                        appendGroup([metricSegment(label: tempLabel,
                                                   value: temperatureCompact(temperature),
                                                   minimumValue: "999°",
                                                   pressure: nil)])
                    }
                    break
                }
                if let charge = snapshot.power?.chargePercent {
                    appendGroup([batteryChargeSegment(charge)])
                }
            case .batteryTime:
                let label = MenuBarCustomStatsSupport.resolvedLabel(for: "batteryTime",
                                                                    fallback: "BAT",
                                                                    customStatsEnabled: customStatsEnabled,
                                                                    config: config)
                if let power = snapshot.power,
                   let seconds = power.timeRemainingSeconds,
                   let value = BatteryTimeSupport.formatted(seconds: seconds) {
                    appendGroup([metricSegment(label: label, value: value, minimumValue: "99h 59m", pressure: nil)])
                } else if let power = snapshot.power,
                          power.hasBattery, !power.externalConnected, !power.isCharging {
                    appendGroup([metricSegment(label: label, value: "...", minimumValue: "99h 59m", pressure: nil)])
                }
            case .peripheralBattery:
                if let metricValue = PeripheralBatterySupport.menuBarMetric(for: snapshot.peripheralBatteries) {
                    let label = MenuBarCustomStatsSupport.resolvedLabel(for: "peripheralBattery",
                                                                        fallback: metricValue.label,
                                                                        customStatsEnabled: customStatsEnabled,
                                                                        config: config)
                    appendGroup([metricSegment(label: label, value: metricValue.value, minimumValue: "100%+9", pressure: nil)])
                }
            case .connectedDevices:
                let count = snapshot.connectedDevices.count
                guard count > 0 else { break }
                let label = MenuBarCustomStatsSupport.resolvedLabel(
                    for: "connectedDevices",
                    fallback: FeatureStrings.connectedDevices(L10n.shared.language).menuBarLabel,
                    customStatsEnabled: customStatsEnabled,
                    config: config
                )
                appendGroup([metricSegment(label: label, value: "\(count)", minimumValue: "99", pressure: nil)])
            case .power:
                if let power = snapshot.power,
                   let value = MenuBarCustomStatsSupport.powerMenuBarValue(
                    systemWatts: power.systemWatts,
                    adapterWatts: power.adapterWatts,
                    batteryWatts: power.batteryWatts,
                    isCharging: power.isCharging,
                    externalConnected: power.externalConnected,
                    hasBattery: power.hasBattery,
                    style: elementStyle
                   ) {
                    let label = MenuBarCustomStatsSupport.resolvedLabel(for: "power",
                                                                        fallback: "PWR",
                                                                        customStatsEnabled: customStatsEnabled,
                                                                        config: config)
                    appendGroup([metricSegment(label: label, value: value, minimumValue: "-99W", pressure: nil)])
                }
            case .fanSpeed:
                if let value = FanControlPolicy.menuBarValue(for: snapshot.fanSpeeds) {
                    let minimumValue = Array(repeating: "20000", count: snapshot.fanSpeeds.count)
                        .joined(separator: "/")
                    let label = MenuBarCustomStatsSupport.resolvedLabel(for: "fanSpeed",
                                                                        fallback: "RPM",
                                                                        customStatsEnabled: customStatsEnabled,
                                                                        config: config)
                    appendGroup([metricSegment(label: label, value: value, minimumValue: minimumValue, pressure: nil)])
                }
            }
        }

        let spacing = MenuBarMetricSpacing.current
        let defaultGlue: MenuBarSegment
        if let width = MenuBarSpacingSupport.blockSpacerWidth(readableStyle: style == .readable, spacing: spacing) {
            defaultGlue = .blockSpacer(width)
        } else {
            defaultGlue = .text(MenuBarSpacingSupport.blockGlue(readableStyle: style == .readable, spacing: spacing))
        }

        var segments: [MenuBarSegment] = []
        for (index, group) in groups.enumerated() {
            if index > 0 {
                let previousGap = groups[index - 1].trailingGap
                let gapSegment: MenuBarSegment = previousGap.map { .blockSpacer($0) } ?? defaultGlue
                if group.dividerBefore != .none {
                    segments.append(gapSegment)
                    segments.append(.dividerBlock(single: group.dividerBefore == .single))
                    segments.append(.blockSpacer(5.5))
                } else {
                    segments.append(gapSegment)
                }
            } else if group.dividerBefore != .none {
                segments.append(.dividerBlock(single: group.dividerBefore == .single))
                segments.append(.blockSpacer(5.5))
            }
            segments.append(contentsOf: group.segments)
        }
        return segments
    }

    /// The colored attributed string for the status item. Only alert/status dots
    /// get fixed colors; text and image-backed metric blocks use dynamic system
    /// colors so they follow the menu bar appearance over each wallpaper.
    static func attributed(for snapshot: SystemSnapshot,
                           metrics: [MenuBarMetric],
                           allowStacked: Bool = true,
                           linePrefix: String = "") -> NSAttributedString {
        let result = NSMutableAttributedString()
        let stacked = usesStackedLayout(for: snapshot, metrics: metrics, allowStacked: allowStacked)
        func render(_ segment: MenuBarSegment) -> NSAttributedString {
            switch segment {
            case let .verticalOffset(offset, inner):
                let shifted = NSMutableAttributedString(attributedString: render(inner))
                if offset != 0 {
                    shifted.enumerateAttribute(.attachment,
                                               in: NSRange(location: 0, length: shifted.length)) { value, _, _ in
                        if let attachment = value as? NSTextAttachment {
                            attachment.bounds.origin.y += offset
                        }
                    }
                }
                return shifted
            case let .text(string):
                let rendered = string == "\n" && !linePrefix.isEmpty ? "\n" + linePrefix : string
                return NSAttributedString(string: rendered)
            case let .symbol(name):
                return symbolAttachment(named: name, stacked: stacked)
            case let .largeSymbol(name):
                return symbolAttachment(named: name, stacked: stacked, enlarged: true)
            case let .metricBlock(label, value, minimumValue, style, pressure, warning):
                return metricBlockAttachment(label: label,
                                             value: value,
                                             minimumValue: minimumValue,
                                             style: style,
                                             pressure: pressure,
                                             warning: warning)
            case let .cleanMetricBlock(label, value, minimumValue, style, pressure, warning):
                return cleanMetricBlockAttachment(label: label,
                                                  value: value,
                                                  minimumValue: minimumValue,
                                                  style: style,
                                                  pressure: pressure,
                                                  warning: warning)
            case let .usageBarBlock(label, fraction, style, pressure):
                return usageBarBlockAttachment(label: label,
                                               fraction: fraction,
                                               style: style,
                                               pressure: pressure)
            case let .networkBlock(down, up, style):
                return networkBlockAttachment(down: down, up: up, style: style)
            case let .diskActivityBlock(read, write, style):
                return diskActivityBlockAttachment(read: read, write: write, style: style)
            case let .verticalLabelRateBlock(label, top, bottom, style):
                return verticalLabelRateBlockAttachment(label: label, top: top, bottom: bottom, style: style)
            case let .batteryBlock(percent, isCharging, externalConnected, warning, style):
                return batteryBlockAttachment(percent: percent,
                                              isCharging: isCharging,
                                              externalConnected: externalConnected,
                                              warning: warning,
                                              style: style)
            case let .batteryPillBlock(percent, isCharging, externalConnected, warning, style):
                return batteryPillBlockAttachment(percent: percent,
                                                  isCharging: isCharging,
                                                  externalConnected: externalConnected,
                                                  warning: warning,
                                                  style: style)
            case let .batteryIconOnlyBlock(percent, isCharging, externalConnected, warning, style):
                return batteryIconOnlyBlockAttachment(percent: percent,
                                                      isCharging: isCharging,
                                                      externalConnected: externalConnected,
                                                      warning: warning,
                                                      style: style)
            case let .dividerBlock(single):
                return dividerBlockAttachment(single: single)
            case let .dot(pressure):
                return NSAttributedString(string: "●", attributes: [.foregroundColor: nsColor(for: pressure)])
            case let .blockSpacer(width):
                return MenuBarSpacingSupport.spacerAttachment(width: width)
            case .separator:
                return NSAttributedString(string: " │ ",
                                          attributes: [.foregroundColor: NSColor.tertiaryLabelColor])
            }
        }
        for segment in segments(for: snapshot, metrics: metrics, allowStacked: allowStacked) {
            result.append(render(segment))
        }
        return result
    }

    /// macOS 26 lays out button titles dominated by tall attachments about
    /// 0.25pt higher than macOS 27, where every block offset below was
    /// calibrated; older systems get a downward nudge so the blocks center
    /// on the menu bar like the system's own icons.
    private static let legacyBlockAttachmentNudge: CGFloat = {
        if #unavailable(macOS 27) { return -0.25 }
        return 0
    }()

    private static func symbolAttachment(named name: String,
                                         stacked: Bool,
                                         enlarged: Bool = false) -> NSAttributedString {
        let configuration = NSImage.SymbolConfiguration(pointSize: enlarged ? 13.6 : (stacked ? 8.8 : 10.8),
                                                        weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.labelColor]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else {
            return NSAttributedString(string: "")
        }
        image.isTemplate = false
        let attachment = NSTextAttachment()
        attachment.image = image
        let side: CGFloat = enlarged ? 14.2 : (stacked ? 9.2 : 11.4)
        attachment.bounds = NSRect(x: 0, y: enlarged ? -3.0 : (stacked ? -1.0 : -1.8), width: side, height: side)
        return NSAttributedString(attachment: attachment)
    }

    private static func metricBlockAttachment(label: String,
                                              value: String,
                                              minimumValue: String,
                                              style: MenuBarBlockStyle,
                                              pressure: MemoryPressure?,
                                              warning: BatteryWarning) -> NSAttributedString {
        let image = metricBlockImage(label: label,
                                     value: value,
                                     minimumValue: minimumValue,
                                     style: style,
                                     pressure: pressure,
                                     warning: warning)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func usageBarBlockAttachment(label: String,
                                                fraction: Double?,
                                                style: MenuBarBlockStyle,
                                                pressure: MemoryPressure?) -> NSAttributedString {
        let image = usageBarBlockImage(label: label,
                                       fraction: fraction,
                                       style: style,
                                       pressure: pressure)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func networkBlockAttachment(down: String, up: String, style: MenuBarBlockStyle) -> NSAttributedString {
        let image = networkBlockImage(down: down, up: up, style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func diskActivityBlockAttachment(read: String,
                                                    write: String,
                                                    style: MenuBarBlockStyle) -> NSAttributedString {
        let image = diskActivityBlockImage(read: read, write: write, style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func batteryBlockAttachment(percent: Int,
                                               isCharging: Bool,
                                               externalConnected: Bool,
                                               warning: BatteryWarning,
                                               style: MenuBarBlockStyle) -> NSAttributedString {
        let image = batteryBlockImage(percent: percent,
                                      isCharging: isCharging,
                                      externalConnected: externalConnected,
                                      warning: warning,
                                      style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func cleanMetricBlockAttachment(label: String?,
                                                   value: String,
                                                   minimumValue: String,
                                                   style: MenuBarBlockStyle,
                                                   pressure: MemoryPressure?,
                                                   warning: BatteryWarning) -> NSAttributedString {
        let image = cleanMetricBlockImage(label: label,
                                          value: value,
                                          minimumValue: minimumValue,
                                          style: style,
                                          pressure: pressure,
                                          warning: warning)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func verticalLabelRateBlockAttachment(label: String?,
                                                         top: String,
                                                         bottom: String,
                                                         style: MenuBarBlockStyle) -> NSAttributedString {
        let image = verticalLabelRateBlockImage(label: label, top: top, bottom: bottom, style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func batteryPillBlockAttachment(percent: Int,
                                                   isCharging: Bool,
                                                   externalConnected: Bool,
                                                   warning: BatteryWarning,
                                                   style: MenuBarBlockStyle) -> NSAttributedString {
        let image = batteryPillBlockImage(percent: percent,
                                          isCharging: isCharging,
                                          externalConnected: externalConnected,
                                          warning: warning,
                                          style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func batteryIconOnlyBlockAttachment(percent: Int,
                                                       isCharging: Bool,
                                                       externalConnected: Bool,
                                                       warning: BatteryWarning,
                                                       style: MenuBarBlockStyle) -> NSAttributedString {
        let image = batteryIconOnlyBlockImage(percent: percent,
                                              isCharging: isCharging,
                                              externalConnected: externalConnected,
                                              warning: warning,
                                              style: style)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func dividerBlockAttachment(single: Bool) -> NSAttributedString {
        let image = dividerBlockImage(single: single)
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0,
                                   y: MenuBarCustomStatsSupport.attachmentY(imageHeight: image.size.height,
                                                                            legacyNudge: legacyBlockAttachmentNudge,
                                                                            in: UserDefaults.standard),
                                   width: image.size.width,
                                   height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private static func metricBlockImage(label: String,
                                         value: String,
                                         minimumValue reservedValue: String,
                                         style: MenuBarBlockStyle,
                                         pressure: MemoryPressure?,
                                         warning: BatteryWarning) -> NSImage {
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        // Compact spacing hugs the value's digit count (with a stability
        // floor, see MenuBarSpacingSupport) instead of the metric's absolute
        // maximum; dynamic spacing hugs the exact current text width so CPU
        // never keeps a wide 3-digit reserve after a brief spike.
        let minimumValue: String
        if dynamicSpacing {
            minimumValue = value
        } else if MenuBarMetricSpacing.current == .compact {
            minimumValue = MenuBarSpacingSupport.compactReserve(label: label, value: value)
        } else {
            minimumValue = reservedValue
        }
        let pressureKey = pressure.map(String.init(describing:)) ?? "none"
        let cacheKey = "metric|\(label)|\(value)|\(minimumValue)|\(style)|\(pressureKey)|\(warning)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let labelFont = typography.labelNSFont(baseSize: style == .readable ? 7.2 : 6.6, baseWeight: .medium)
        let valueFont = typography.valueNSFont(baseSize: style == .readable ? 13.0 : 12.0, baseWeight: .semibold)
        let sizingLabelAttrs: [NSAttributedString.Key: Any] = [.font: labelFont]
        let sizingValueAttrs: [NSAttributedString.Key: Any] = [.font: valueFont]
        let labelSize = (label as NSString).size(withAttributes: sizingLabelAttrs)
        let valueSize = (value as NSString).size(withAttributes: sizingValueAttrs)
        let minimumValueSize = (minimumValue as NSString).size(withAttributes: sizingValueAttrs)
        let dotDiameter: CGFloat = pressure == nil ? 0 : (style == .readable ? 5.2 : 4.8)
        let dotGap: CGFloat = pressure == nil || value.isEmpty ? 0 : 4
        let reservedValueWidth = dynamicSpacing ? valueSize.width : max(valueSize.width, minimumValueSize.width)
        let reservedGroupWidth = dotDiameter + dotGap + reservedValueWidth
        let drawnGroupWidth = dotDiameter + dotGap + valueSize.width
        let width = ceil(max(labelSize.width, reservedGroupWidth) + (style == .readable ? 2 : 0.5))
        let baseHeight: CGFloat = style == .readable ? 23 : 21
        let verticalGap = typography.resolvedAppKitLabelValueGap(labelHeight: labelSize.height,
                                                                 valueHeight: valueSize.height,
                                                                 blockHeight: baseHeight)
        let stackedTotalH = labelSize.height + valueSize.height + verticalGap
        let height: CGFloat = typography.isCustom ? max(baseHeight, min(24, ceil(stackedTotalH))) : baseHeight
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let labelAttrs = dynamicTextAttributes(font: labelFont)
            var valueAttrs = dynamicTextAttributes(font: valueFont)
            if let warningColor = nsColor(for: warning) { valueAttrs[.foregroundColor] = warningColor }
            let labelY: CGFloat
            let valueY: CGFloat
            if typography.isCustom {
                valueY = (height - stackedTotalH) / 2
                labelY = valueY + valueSize.height + verticalGap
            } else {
                labelY = style == .readable ? 12.9 : 12.0
                valueY = style == .readable ? -0.4 : -0.8
            }
            (label as NSString).draw(at: NSPoint(x: (width - labelSize.width) / 2,
                                     y: labelY),
                                     withAttributes: labelAttrs)
            var valueX = (width - drawnGroupWidth) / 2
            if let pressure {
                let dotRect = NSRect(x: valueX,
                                     y: valueY + max(0, (valueSize.height - dotDiameter) / 2),
                                     width: dotDiameter,
                                     height: dotDiameter)
                nsColor(for: pressure).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
                valueX += dotDiameter + dotGap
            }
            (value as NSString).draw(at: NSPoint(x: valueX, y: valueY),
                                     withAttributes: valueAttrs)
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    private static func usageBarBlockImage(label: String,
                                           fraction: Double?,
                                           style: MenuBarBlockStyle,
                                           pressure: MemoryPressure?) -> NSImage {
        let spacing = MenuBarMetricSpacing.current
        let innerSteps = style == .readable ? 17 : 15
        let fillLevel = fraction.map { MenuBarUsageBarSupport.fillLevel(for: $0, steps: innerSteps) }
        let fillColorHex = fraction.map {
            MenuBarUsageBarSupport.currentColorHex(for: MenuBarUsageBarSupport.currentLevel(for: $0))
        } ?? "missing"
        let pressureKey = pressure.map(String.init(describing:)) ?? "none"
        let levelKey = fillLevel.map(String.init) ?? "missing"
        let cacheKey = "usageBar|\(label)|\(levelKey)|\(fillColorHex)|\(style)|\(spacing.rawValue)|\(pressureKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let size = usageBarSize(style: style, showsPressure: pressure != nil, spacing: spacing)
        let labelFont = NSFont.systemFont(ofSize: style == .readable ? 6.5 : 6.1, weight: .semibold)
        let labelAttributes = dynamicTextAttributes(font: labelFont)
        let labelWidth: CGFloat = style == .readable ? 6.5 : 6
        let labelGap: CGFloat = (style == .dense && spacing == .compact) ? 1.5 : 2
        let dotDiameter: CGFloat = pressure == nil ? 0 : (style == .readable ? 4.8 : 4.4)
        let dotGap: CGFloat = pressure == nil ? 0 : 2.2
        let barWidth: CGFloat = style == .readable ? 10 : 9
        let barHeight: CGFloat = style == .readable ? 20 : 18
        let barX = labelWidth + labelGap + dotDiameter + dotGap
        let barY = (size.height - barHeight) / 2

        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()

            let characters = Array(label.prefix(3)).map(String.init)
            let rowHeight = (size.height - 2) / 3
            for (index, character) in characters.enumerated() {
                let characterSize = (character as NSString).size(withAttributes: labelAttributes)
                let x = (labelWidth - characterSize.width) / 2
                let y = size.height - 1 - rowHeight * CGFloat(index + 1)
                    + (rowHeight - characterSize.height) / 2
                (character as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: labelAttributes)
            }

            if let pressure {
                let dotRect = NSRect(x: labelWidth + labelGap,
                                     y: (size.height - dotDiameter) / 2,
                                     width: dotDiameter,
                                     height: dotDiameter)
                nsColor(for: pressure).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }

            let outlineRect = NSRect(x: barX + 0.5,
                                     y: barY + 0.5,
                                     width: barWidth - 1,
                                     height: barHeight - 1)
            let outline = NSBezierPath(roundedRect: outlineRect, xRadius: 2.2, yRadius: 2.2)
            NSColor.labelColor.setStroke()
            outline.lineWidth = 1.15
            outline.stroke()

            let innerRect = outlineRect.insetBy(dx: 1.6, dy: 1.6)
            if let fillLevel, fillLevel > 0 {
                let fillHeight = max(1, min(innerRect.height,
                                            innerRect.height * CGFloat(fillLevel) / CGFloat(innerSteps)))
                let fillRect = NSRect(x: innerRect.minX,
                                      y: innerRect.minY,
                                      width: innerRect.width,
                                      height: fillHeight)
                usageBarColor(hex: fillColorHex).setFill()
                NSBezierPath(roundedRect: fillRect, xRadius: 1.2, yRadius: 1.2).fill()
            } else if fillLevel == nil {
                NSColor.secondaryLabelColor.setStroke()
                let dash = NSBezierPath()
                dash.move(to: NSPoint(x: innerRect.minX + 0.3, y: innerRect.midY))
                dash.line(to: NSPoint(x: innerRect.maxX - 0.3, y: innerRect.midY))
                dash.lineWidth = 1
                dash.stroke()
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    private static func usageBarColor(hex: String) -> NSColor {
        let rgb = MenuBarUsageBarSupport.rgb(for: hex,
                                             fallback: MenuBarUsageBarSupport.defaultNormalColor)
        return NSColor(srgbRed: CGFloat(rgb.red),
                       green: CGFloat(rgb.green),
                       blue: CGFloat(rgb.blue),
                       alpha: 1)
    }

    private static func networkBlockImage(down: String, up: String, style: MenuBarBlockStyle) -> NSImage {
        let uploadFirst = UserDefaults.standard.bool(forKey: DefaultsKey.menuBarNetworkUploadFirst)
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let cacheKey = "network|\(down)|\(up)|\(style)|\(uploadFirst)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let rows = uploadFirst ? [("↑", up), ("↓", down)] : [("↓", down), ("↑", up)]
        return stackedRatesImage(rows: rows,
                                 reservedLines: ["↓000B", "↑000B"],
                                 cacheKey: cacheKey,
                                 style: style)
    }

    private static func diskActivityBlockImage(read: String,
                                               write: String,
                                               style: MenuBarBlockStyle) -> NSImage {
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let cacheKey = "diskActivity|\(read)|\(write)|\(style)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        return stackedRatesImage(rows: [("R", read), ("W", write)],
                                 reservedLines: ["R000B", "W000B"],
                                 cacheKey: cacheKey,
                                 style: style)
    }

    /// Each row's label (an arrow, R or W) sits in a fixed column at the
    /// block's left edge and its value is right-aligned, so the labels line up
    /// whatever the readings. Dynamic spacing sizes to the live readings;
    /// otherwise the block's width is reserved for the widest reading.
    private static func stackedRatesImage(rows: [(label: String, value: String)],
                                          reservedLines: [String],
                                          cacheKey: NSString,
                                          style: MenuBarBlockStyle) -> NSImage {
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let font = typography.rateNSFont(baseSize: networkBlockFontSize(style: style),
                                         baseWeight: .semibold,
                                         monospacedDefault: true)
        let lineHeight = networkBlockLineHeight(style: style)
        let baseHeight: CGFloat = style == .readable ? 22 : 20
        let sizingAttrs: [NSAttributedString.Key: Any] = [.font: font]
        let sampleText = reservedLines.first ?? rows.first.map { $0.label + $0.value } ?? "8"
        let textSize = (sampleText as NSString).size(withAttributes: sizingAttrs)
        let rowGap = typography.resolvedAppKitLabelValueGap(labelHeight: textSize.height,
                                                            valueHeight: textSize.height,
                                                            blockHeight: baseHeight)
        let customTotalH = textSize.height * 2 + rowGap
        let height: CGFloat = typography.isCustom ? max(baseHeight, min(24, ceil(customTotalH))) : baseHeight
        let width: CGFloat
        if dynamicSpacing {
            let rowWidth = rows.map { row -> CGFloat in
                let lw = (row.label as NSString).size(withAttributes: sizingAttrs).width
                let vw = (row.value as NSString).size(withAttributes: sizingAttrs).width
                return lw + 2.0 + vw
            }.max() ?? 22
            width = ceil(rowWidth + 1.0)
        } else {
            width = rateBlockWidth(style: style)
        }
        let imageSize = NSSize(width: width, height: height)
        let image = NSImage(size: imageSize, flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let attrs = dynamicTextAttributes(font: font)
            let bottomY: CGFloat
            let rowStep: CGFloat
            if typography.isCustom {
                bottomY = (imageSize.height - customTotalH) / 2
                rowStep = textSize.height + rowGap
            } else {
                let contentHeight = lineHeight + textSize.height
                bottomY = (imageSize.height - contentHeight) / 2
                rowStep = lineHeight
            }
            for (index, row) in rows.enumerated() {
                let y = bottomY + rowStep * CGFloat(1 - index)
                let labelWidth = (row.label as NSString).size(withAttributes: attrs).width
                let valueWidth = (row.value as NSString).size(withAttributes: attrs).width
                (row.label as NSString).draw(at: NSPoint(x: 0.5, y: y), withAttributes: attrs)
                let valueX = max(0.5 + labelWidth, imageSize.width - valueWidth - 0.5)
                (row.value as NSString).draw(at: NSPoint(x: valueX, y: y), withAttributes: attrs)
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    private static func rateBlockWidth(candidates: [String], style: MenuBarBlockStyle) -> CGFloat {
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let font = typography.rateNSFont(baseSize: networkBlockFontSize(style: style),
                                         baseWeight: .semibold,
                                         monospacedDefault: true)
        let sizingAttrs: [NSAttributedString.Key: Any] = [.font: font]
        let contentWidth = candidates.map { ($0 as NSString).size(withAttributes: sizingAttrs).width }.max() ?? 22
        return ceil(contentWidth + (style == .readable ? 1.5 : 1.0))
    }

    private static func batteryBlockImage(percent: Int,
                                          isCharging: Bool,
                                          externalConnected: Bool,
                                          warning: BatteryWarning,
                                          style: MenuBarBlockStyle) -> NSImage {
        let clampedPercent = max(0, min(100, percent))
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let cacheKey = "battery|\(clampedPercent)|\(isCharging)|\(externalConnected)|\(warning)|\(style)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let symbolName = BatteryPowerSupport.menuBarSymbol(percent: percent,
                                                           isCharging: isCharging,
                                                           externalConnected: externalConnected)
        let warningColor = nsColor(for: warning)
        let symbolPointSize: CGFloat = style == .readable ? 17.0 : 15.5
        let valueFont = typography.valueNSFont(baseSize: style == .readable ? 13.0 : 12.0, baseWeight: .semibold)
        let value = "\(clampedPercent)%"
        let sizingValueAttrs: [NSAttributedString.Key: Any] = [.font: valueFont]
        let valueSize = (value as NSString).size(withAttributes: sizingValueAttrs)
        let reservedValueSize = dynamicSpacing
            ? valueSize.width
            : max(valueSize.width, ("100%" as NSString).size(withAttributes: sizingValueAttrs).width)
        let symbolWidth: CGFloat = style == .readable ? 20 : 18
        let gap: CGFloat = style == .readable ? 5 : 4
        let height: CGFloat = style == .readable ? 22 : 20
        let imageSize = NSSize(width: ceil(symbolWidth + gap + reservedValueSize), height: height)
        let image = NSImage(size: imageSize, flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [warningColor ?? .labelColor]))
            if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(symbolConfig) {
                let symbolSize = symbol.size
                // draw(in:) stretches the image to exactly fill the rect, so
                // clamping only the width while leaving height at
                // the symbol's full natural size squished wide glyphs like
                // the battery icon. Scale both dimensions together to keep
                // the glyph's own proportions.
                let scale = min(symbolWidth / symbolSize.width, 1)
                let drawSize = NSSize(width: symbolSize.width * scale, height: symbolSize.height * scale)
                let symbolRect = NSRect(x: 0,
                                        y: (height - drawSize.height) / 2,
                                        width: drawSize.width,
                                        height: drawSize.height)
                symbol.draw(in: symbolRect)
            }
            var valueAttrs = dynamicTextAttributes(font: valueFont)
            if let warningColor { valueAttrs[.foregroundColor] = warningColor }
            let valueY = (height - valueSize.height) / 2
            (value as NSString).draw(at: NSPoint(x: symbolWidth + gap, y: valueY),
                                     withAttributes: valueAttrs)
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    private static func dynamicTextAttributes(font: NSFont) -> [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.labelColor]
    }

    /// Clean two-line stat block matching high-density telemetry: regular
    /// uppercase sans-serif label over crisp tabular sans-serif value.
    private static func cleanMetricBlockImage(label: String?,
                                              value: String,
                                              minimumValue reservedValue: String,
                                              style: MenuBarBlockStyle,
                                              pressure: MemoryPressure?,
                                              warning: BatteryWarning) -> NSImage {
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let spacing = MenuBarMetricSpacing.current
        let minimumValue: String
        if dynamicSpacing {
            minimumValue = value
        } else if spacing == .standard {
            minimumValue = reservedValue
        } else {
            minimumValue = MenuBarSpacingSupport.compactReserve(label: label ?? value, value: value)
        }
        let pressureKey = pressure.map(String.init(describing:)) ?? "none"
        let cacheKey = "cleanMetric|\(label ?? "_")|\(value)|\(minimumValue)|\(style)|\(pressureKey)|\(warning)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let labelFont = typography.labelNSFont(baseSize: style == .readable ? 7.8 : 7.4, baseWeight: .regular)
        let valueFont = typography.valueNSFont(baseSize: label == nil ? 12.2 : (style == .readable ? 12.2 : 11.4),
                                               baseWeight: label == nil ? .medium : .regular)
        let sizingLabelAttrs: [NSAttributedString.Key: Any] = [.font: labelFont]
        let sizingValueAttrs: [NSAttributedString.Key: Any] = [.font: valueFont]
        let labelSize = label.map { ($0 as NSString).size(withAttributes: sizingLabelAttrs) } ?? .zero
        let valueSize = (value as NSString).size(withAttributes: sizingValueAttrs)
        let minimumValueSize = (minimumValue as NSString).size(withAttributes: sizingValueAttrs)
        let dotDiameter: CGFloat = pressure == nil ? 0 : 4.8
        let dotGap: CGFloat = pressure == nil || value.isEmpty ? 0 : 3.5
        let reservedValueWidth = dynamicSpacing ? valueSize.width : max(valueSize.width, minimumValueSize.width)
        let reservedGroupWidth = dotDiameter + dotGap + reservedValueWidth
        let drawnGroupWidth = dotDiameter + dotGap + valueSize.width
        let width = ceil(max(labelSize.width, reservedGroupWidth) + 0.5)
        let baseHeight: CGFloat = style == .readable ? 22 : 20
        let verticalGap = typography.resolvedAppKitLabelValueGap(labelHeight: labelSize.height,
                                                                 valueHeight: valueSize.height,
                                                                 blockHeight: baseHeight)
        let stackedTotalH = labelSize.height + valueSize.height + verticalGap
        let height: CGFloat = (label != nil && typography.isCustom) ? max(baseHeight, min(24, ceil(stackedTotalH))) : baseHeight
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let labelAttrs = dynamicTextAttributes(font: labelFont)
            var valueAttrs = dynamicTextAttributes(font: valueFont)
            if let warningColor = nsColor(for: warning) { valueAttrs[.foregroundColor] = warningColor }
            if let label {
                let labelY: CGFloat
                let valueY: CGFloat
                if typography.isCustom {
                    valueY = (height - stackedTotalH) / 2
                    labelY = valueY + valueSize.height + verticalGap
                } else {
                    labelY = style == .readable ? 12.0 : 11.1
                    valueY = style == .readable ? -0.4 : -0.6
                }
                (label as NSString).draw(at: NSPoint(x: (width - labelSize.width) / 2, y: labelY),
                                         withAttributes: labelAttrs)
                var valueX = (width - drawnGroupWidth) / 2
                if let pressure {
                    let dotRect = NSRect(x: valueX,
                                         y: valueY + max(0, (valueSize.height - dotDiameter) / 2),
                                         width: dotDiameter,
                                         height: dotDiameter)
                    nsColor(for: pressure).setFill()
                    NSBezierPath(ovalIn: dotRect).fill()
                    valueX += dotDiameter + dotGap
                }
                (value as NSString).draw(at: NSPoint(x: valueX, y: valueY),
                                         withAttributes: valueAttrs)
            } else {
                var valueX = (width - drawnGroupWidth) / 2
                if let pressure {
                    let dotRect = NSRect(x: valueX,
                                         y: (height - dotDiameter) / 2,
                                         width: dotDiameter,
                                         height: dotDiameter)
                    nsColor(for: pressure).setFill()
                    NSBezierPath(ovalIn: dotRect).fill()
                    valueX += dotDiameter + dotGap
                }
                (value as NSString).draw(at: NSPoint(x: valueX, y: (height - valueSize.height) / 2),
                                         withAttributes: valueAttrs)
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    /// Vertical bold 3-letter label (e.g. S/S/D or N/E/T) paired with two
    /// right-aligned readable rate rows ("460 KB/s", "4.2 MB/s").
    static func verticalLabelRateBlockWidth(hasLabel: Bool,
                                            top: String,
                                            bottom: String,
                                            style: MenuBarBlockStyle) -> CGFloat {
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let font = typography.rateNSFont(baseSize: style == .readable ? 9.8 : 9.2,
                                         baseWeight: .regular,
                                         monospacedDefault: false)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let topWidth = (top as NSString).size(withAttributes: attrs).width
        let bottomWidth = (bottom as NSString).size(withAttributes: attrs).width
        let ratesWidth: CGFloat
        if dynamicSpacing {
            ratesWidth = max(topWidth, bottomWidth)
        } else {
            let reserve = ("888 KB/s" as NSString).size(withAttributes: attrs).width
            ratesWidth = max(reserve, topWidth, bottomWidth)
        }
        let labelGapDelta: CGFloat = typography.labelValueSpacingAuto ? 0 : CGFloat(typography.labelValueSpacing)
        let labelColumn: CGFloat = hasLabel ? max(7.0, (style == .readable ? 10.5 : 9.5) + labelGapDelta) : 0
        return ceil(labelColumn + ratesWidth + 1.0)
    }

    private static func verticalLabelRateBlockImage(label: String?,
                                                    top: String,
                                                    bottom: String,
                                                    style: MenuBarBlockStyle) -> NSImage {
        let cleanLabel = label.map { String($0.prefix(3)) }
        let dynamicSpacing = MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: UserDefaults.standard)
        let typography = MenuBarTypography.current(in: UserDefaults.standard)
        let cacheKey = "vRate|\(cleanLabel ?? "_")|\(top)|\(bottom)|\(style)|\(dynamicSpacing)|\(typography.cacheKey)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let baseHeight: CGFloat = style == .readable ? 22 : 20
        let width = verticalLabelRateBlockWidth(hasLabel: cleanLabel != nil, top: top, bottom: bottom, style: style)
        let rateFont = typography.rateNSFont(baseSize: style == .readable ? 9.8 : 9.2,
                                             baseWeight: .regular,
                                             monospacedDefault: false)
        let letterFont = typography.labelNSFont(baseSize: style == .readable ? 6.2 : 5.8, baseWeight: .bold)
        let rateTextH = ("8" as NSString).size(withAttributes: [.font: rateFont]).height
        let rowGap = typography.resolvedAppKitLabelValueGap(labelHeight: rateTextH,
                                                            valueHeight: rateTextH,
                                                            blockHeight: baseHeight)
        let customTotalH = rateTextH * 2 + rowGap
        let height: CGFloat = typography.isCustom ? max(baseHeight, min(24, ceil(customTotalH))) : baseHeight
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let rateAttrs = dynamicTextAttributes(font: rateFont)
            if let cleanLabel, !cleanLabel.isEmpty {
                let letterAttrs = dynamicTextAttributes(font: letterFont)
                let chars = Array(cleanLabel).map(String.init)
                let labelWidth: CGFloat = style == .readable ? 7.0 : 6.2
                let usableHeight = height - 2.0
                let step = usableHeight / CGFloat(chars.count)
                for (index, ch) in chars.enumerated() {
                    let chSize = (ch as NSString).size(withAttributes: letterAttrs)
                    let x = (labelWidth - chSize.width) / 2
                    let y = height - 1.0 - step * CGFloat(index + 1) + (step - chSize.height) / 2
                    (ch as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: letterAttrs)
                }
            }
            let topWidth = (top as NSString).size(withAttributes: rateAttrs).width
            let bottomWidth = (bottom as NSString).size(withAttributes: rateAttrs).width
            let topY: CGFloat
            let bottomY: CGFloat
            if typography.isCustom {
                bottomY = (height - customTotalH) / 2
                topY = bottomY + rateTextH + rowGap
            } else {
                topY = style == .readable ? 10.6 : 9.6
                bottomY = style == .readable ? 0.2 : -0.2
            }
            (top as NSString).draw(at: NSPoint(x: width - topWidth - 0.5, y: topY), withAttributes: rateAttrs)
            (bottom as NSString).draw(at: NSPoint(x: width - bottomWidth - 0.5, y: bottomY), withAttributes: rateAttrs)
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    /// Proportional filled capsule battery badge with knockout bold percentage
    /// digits inside (adapts cleanly to both light and dark menu bars).
    private static func batteryPillBlockImage(percent: Int,
                                              isCharging: Bool,
                                              externalConnected: Bool,
                                              warning: BatteryWarning,
                                              style: MenuBarBlockStyle) -> NSImage {
        let clamped = max(0, min(100, percent))
        let cacheKey = "batPill|\(clamped)|\(isCharging)|\(externalConnected)|\(warning)|\(style)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let pillWidth: CGFloat = clamped == 100 ? 29 : 25
        let pillHeight: CGFloat = style == .readable ? 14.5 : 13.5
        let boltWidth: CGFloat = isCharging ? 9.5 : 0
        let height: CGFloat = style == .readable ? 22 : 20
        let totalWidth = ceil(pillWidth + boltWidth)
        let warningColor = nsColor(for: warning)

        let image = NSImage(size: NSSize(width: totalWidth, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()

            let pillRect = NSRect(x: 0, y: (height - pillHeight) / 2, width: pillWidth, height: pillHeight)
            let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 3.4, yRadius: 3.4)
            let baseColor = warningColor ?? NSColor.labelColor

            NSGraphicsContext.saveGraphicsState()
            pillPath.addClip()
            // Unfilled remaining capacity track.
            baseColor.withAlphaComponent(0.38).setFill()
            pillRect.fill()
            // Proportional filled portion from left.
            let fillWidth = pillRect.width * CGFloat(clamped) / 100.0
            if fillWidth > 0 {
                baseColor.setFill()
                NSRect(x: pillRect.minX, y: pillRect.minY, width: fillWidth, height: pillRect.height).fill()
            }
            NSGraphicsContext.restoreGraphicsState()

            // Cut out the percentage digits with `.destinationOut` so the menu
            // bar background shines through cleanly in both light and dark modes.
            let text = "\(clamped)"
            let font = NSFont.monospacedDigitSystemFont(ofSize: clamped == 100 ? 9.0 : 10.2, weight: .bold)
            let textAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
            let textSize = (text as NSString).size(withAttributes: textAttrs)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            (text as NSString).draw(
                at: NSPoint(x: pillRect.minX + (pillRect.width - textSize.width) / 2,
                            y: pillRect.minY + (pillRect.height - textSize.height) / 2 + 0.2),
                withAttributes: textAttrs
            )
            NSGraphicsContext.restoreGraphicsState()

            if isCharging {
                let boltConfig = NSImage.SymbolConfiguration(pointSize: 10.0, weight: .bold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [baseColor]))
                if let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                    .withSymbolConfiguration(boltConfig) {
                    let boltSize = bolt.size
                    let drawRect = NSRect(x: pillWidth + 1.5,
                                          y: (height - boltSize.height) / 2,
                                          width: min(8, boltSize.width),
                                          height: boltSize.height)
                    bolt.draw(in: drawRect)
                }
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    private static func batteryIconOnlyBlockImage(percent: Int,
                                                  isCharging: Bool,
                                                  externalConnected: Bool,
                                                  warning: BatteryWarning,
                                                  style: MenuBarBlockStyle) -> NSImage {
        let clamped = max(0, min(100, percent))
        let cacheKey = "batIcon|\(clamped)|\(isCharging)|\(externalConnected)|\(warning)|\(style)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let symbolName = BatteryPowerSupport.menuBarSymbol(percent: clamped,
                                                           isCharging: isCharging,
                                                           externalConnected: externalConnected)
        let warningColor = nsColor(for: warning)
        let width: CGFloat = style == .readable ? 21 : 19
        let height: CGFloat = style == .readable ? 22 : 20
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let config = NSImage.SymbolConfiguration(pointSize: style == .readable ? 17.0 : 15.5, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [warningColor ?? .labelColor]))
            if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let symbolSize = symbol.size
                let scale = min(width / symbolSize.width, 1)
                let drawSize = NSSize(width: symbolSize.width * scale, height: symbolSize.height * scale)
                symbol.draw(in: NSRect(x: (width - drawSize.width) / 2,
                                       y: (height - drawSize.height) / 2,
                                       width: drawSize.width,
                                       height: drawSize.height))
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    /// Single `|` or crisp double `||` vertical divider matching the menu bar
    /// rhythm before the battery pill.
    private static func dividerBlockImage(single: Bool) -> NSImage {
        let cacheKey = "divider|\(single)" as NSString
        if let cached = blockImageCache.object(forKey: cacheKey) { return cached }

        let width: CGFloat = single ? 2.5 : 6.5
        let height: CGFloat = 20
        let barWidth: CGFloat = single ? 1.5 : 2.0
        let barHeight: CGFloat = 13.0
        let barY = (height - barHeight) / 2
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            NSColor.labelColor.setFill()
            if single {
                NSBezierPath(roundedRect: NSRect(x: (width - barWidth) / 2, y: barY, width: barWidth, height: barHeight),
                             xRadius: 0.75, yRadius: 0.75).fill()
            } else {
                NSBezierPath(roundedRect: NSRect(x: 0.5, y: barY, width: barWidth, height: barHeight),
                             xRadius: 1.0, yRadius: 1.0).fill()
                NSBezierPath(roundedRect: NSRect(x: 4.0, y: barY, width: barWidth, height: barHeight),
                             xRadius: 1.0, yRadius: 1.0).fill()
            }
            return true
        }
        image.isTemplate = false
        blockImageCache.setObject(image, forKey: cacheKey, cost: blockImageCost(image))
        return image
    }

    /// The island's low battery warning, which the menu bar reading shares.
    private static func batteryWarning(for power: PowerReading?) -> BatteryWarning {
        NotchSupport.menuBarBatteryWarning(percent: power?.chargePercent,
                                           externalConnected: power?.externalConnected ?? false)
    }

    static func nsColor(for warning: BatteryWarning) -> NSColor? {
        switch warning {
        case .low: return .systemRed
        case .early: return .systemOrange
        case .none: return nil
        }
    }

    private static func estimatedSnapshot(fanCount: Int) -> SystemSnapshot {
        var snapshot = SystemSnapshot()
        snapshot.cpuUsage = 1
        snapshot.gpuUsage = 1
        snapshot.memoryUsed = 100
        snapshot.memoryAppUsed = 100
        snapshot.memoryTotal = 100
        snapshot.memoryPressure = .normal
        snapshot.cpuTemperature = 125
        snapshot.gpuTemperature = 125
        snapshot.batteryTemperature = 125
        snapshot.fanSpeeds = Array(repeating: 20_000, count: fanCount)
        snapshot.netDownBytesPerSec = 1_000_000_000
        snapshot.netUpBytesPerSec = 1_000_000_000
        snapshot.disk = DiskReading(devices: [
            DiskDeviceReading(id: "main",
                              name: "Macintosh HD",
                              mountPath: "/",
                              bsdName: "disk3s1",
                              wholeDisk: "disk3",
                              ioCounterID: "disk3",
                              fileSystem: "APFS",
                              totalBytes: 1_000_000_000_000,
                              freeBytes: 0,
                              purgeableBytes: nil,
                              usedBytes: 1_000_000_000_000,
                              isInternal: true,
                              isRemovable: false,
                              isEjectable: false,
                              smart: nil,
                              readBytesPerSec: 1_000_000_000,
                              writeBytesPerSec: 1_000_000_000,
                              totalReadBytes: nil,
                              totalWrittenBytes: nil),
        ])
        var power = PowerReading()
        power.systemWatts = 99
        power.chargePercent = 100
        power.timeRemainingSeconds = 359_940
        power.isCharging = true
        snapshot.power = power
        snapshot.peripheralBatteries = [
            PeripheralBatteryDevice(id: "mouse", name: "Magic Mouse", percent: 100, kind: .mouse),
        ]
        return snapshot
    }

    private static func primaryDisk(from reading: DiskReading?) -> DiskDeviceReading? {
        reading?.primaryDevice
    }

    private static func diskActivity(from reading: DiskReading?) -> (read: Double, write: Double)? {
        let devices = reading?.uniqueIODevices ?? []
        guard !devices.isEmpty else { return nil }
        let readValues = devices.compactMap(\.readBytesPerSec)
        let writeValues = devices.compactMap(\.writeBytesPerSec)
        guard !readValues.isEmpty || !writeValues.isEmpty else { return nil }
        return (readValues.reduce(0, +), writeValues.reduce(0, +))
    }

    static func nsColor(for pressure: MemoryPressure) -> NSColor {
        switch pressure {
        case .normal: return .systemGreen
        case .warning: return .systemYellow
        case .critical: return .systemRed
        case .unknown: return .secondaryLabelColor
        }
    }

    /// A compact 0...1 fraction: "5%", "47%", "100%".
    private static func percent(_ fraction: Double) -> String {
        let value = Int((max(0, min(1, fraction)) * 100).rounded())
        return "\(value)%"
    }

    private static func temperatureCompact(_ celsius: Double) -> String {
        let unit = TemperatureUnit(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.temperatureUnit) ?? "")
            ?? .celsius
        return MetricFormat.temperatureCompact(celsius, unit: unit)
    }

    private static func temperatureLabel(_ component: String) -> String {
        let unit = TemperatureUnit(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.temperatureUnit) ?? "")
            ?? .celsius
        return component + MetricFormat.temperatureUnitSuffix(unit)
    }

    private static func combinedComponentLabel(_ component: String,
                                               hasPrimary: Bool,
                                               hasTemperature: Bool) -> String {
        if hasPrimary { return component }
        return hasTemperature ? temperatureLabel(component) : component
    }

    private static func combinedComponentValue(primary: String?, temperature: String?) -> String? {
        var values: [String] = []
        if let primary { values.append(primary) }
        if let temperature { values.append(temperature) }
        return values.isEmpty ? nil : values.joined(separator: " ")
    }

    private static func minimumCombinedValue(primary: Bool, temperature: Bool) -> String {
        switch (primary, temperature) {
        case (true, true): return "100% 999°"
        case (true, false): return "100%"
        case (false, true): return "999°"
        case (false, false): return ""
        }
    }
}
