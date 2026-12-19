import AppKit
import XCTest
@testable import minimon

final class LoadHistoryTests: XCTestCase {
  private func sample(_ level: MemoryPressure?, gpu: Double? = nil) -> Snapshot {
    Snapshot(cpu: 0, gpu: gpu, ram: 0.95, memory: MemorySample(pressure: level))
  }

  func testRAMPeaksUseActualUsageAndPreserveGaps() {
    var history = LoadHistory()
    func record(_ value: Double?, at time: Double) {
      history.record(Snapshot(cpuUsage: nil, gpu: nil, ram: value), at: time)
    }
    XCTAssertTrue(history.slots.allSatisfy { $0.ram == nil })
    record(0.82, at: 0)
    record(0.42, at: 4.9)
    record(nil, at: 5)
    record(.nan, at: 10)
    record(0, at: 20)
    record(1.1, at: 25)
    XCTAssertEqual(history.slots.suffix(6).map(\.ram), [0.82, nil, nil, nil, 0, 1])
    record(nil, at: 325)
    XCTAssertTrue(history.slots.allSatisfy { $0.ram == nil })
  }

  func testTransitionsAndMissingSamples() {
    var history = LoadHistory()
    for (index, state) in [MemoryPressure.normal, .warning, .normal, .critical, nil].enumerated() {
      history.record(sample(state), at: Double(index * 5))
    }
    XCTAssertEqual(history.slots.suffix(5).map(\.pressure), [.normal, .warning, .normal, .critical, nil])
    XCTAssertNil(MemoryPressure(rawValue: 3))
    XCTAssertNil(history.slots.first?.pressure)
  }

  func testPeakWithinSlotAndRealZero() {
    var history = LoadHistory()
    history.record(sample(.warning, gpu: 0.9), at: 0)
    history.record(sample(.normal, gpu: 0.1), at: 0.5)
    XCTAssertEqual(history.slots.last?.gpu, 0.9)
    XCTAssertEqual(history.slots.last?.pressure, .warning)
    history.record(sample(nil, gpu: 0), at: 10)
    XCTAssertEqual(history.slots.suffix(3).map(\.gpu), [0.9, nil, 0])
    XCTAssertNil(sample(nil, gpu: .nan).gpu)
  }

  func testStackedPeakKeepsBothPartsOfTheSameMeasurement() {
    var history = LoadHistory()
    let userHeavy = CPUUsage(total: 0.8, system: 0.1)
    let systemHeavy = CPUUsage(total: 0.7, system: 0.6)
    func record(_ usage: CPUUsage?, at time: Double) {
      history.record(Snapshot(cpuUsage: usage, gpu: nil, ram: 0.4), at: time)
    }
    record(systemHeavy, at: 0)
    record(userHeavy, at: 1)
    record(systemHeavy, at: 2)
    record(nil, at: 4)
    record(systemHeavy, at: 10)
    let expected = [userHeavy, nil, systemHeavy]
    XCTAssertEqual(history.slots.suffix(3).map(\.cpuUsage), expected)
    let latest = Snapshot(cpuUsage: systemHeavy, gpu: nil, ram: 0.4)
    let dock = DockReading(metric: .cpu, snapshot: latest, slots: history.slots)
    XCTAssertEqual(Array(dock.cpuPeaks.suffix(3)), expected)
    XCTAssertEqual(dock.value, "70%")
    XCTAssertEqual(dock.breakdown, "User 10%, System 60%")
  }

  func testCPUPeaksGapsIdleAndExpiry() {
    var history = LoadHistory()
    func record(_ cpu: Double?, at time: Double) {
      history.record(Snapshot(cpu: cpu, gpu: 0.7, ram: 0.9), at: time)
    }
    record(0.8, at: 0)
    record(0.2, at: 4)
    record(nil, at: 4.5)
    record(.nan, at: 5)
    record(0, at: 15)
    XCTAssertEqual(history.slots.suffix(4).map(\.cpu), [0.8, nil, nil, 0])
    record(nil, at: 299)
    XCTAssertEqual(history.slots.first?.cpu, 0.8)
    record(nil, at: 300)
    XCTAssertNil(history.slots.first?.cpu)
    XCTAssertEqual(history.slots.count, 60)
  }

  func testExpiredSamplesAreNeverBackfilled() {
    var history = LoadHistory()
    history.record(sample(.critical, gpu: 1), at: 0)
    history.record(sample(nil), at: 300)
    XCTAssertEqual(history.slots.count, 60)
    XCTAssertTrue(history.slots.allSatisfy { $0.pressure == nil && $0.gpu == nil })
  }
}

@MainActor
final class HistoryMenuTests: XCTestCase {
  func testHistoryShowsCPUEvenWithRAMInDockAndCPUHiddenInBar() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = Preferences(defaults: defaults)
    prefs.showInDock = true
    prefs.dockMetric = .ram
    XCTAssertTrue(prefs.setMetricVisible(.cpu, false))
    var dock: DockReading?
    let controller = StatusBarController(preferences: prefs) { dock = $0 }
    let cpu = controller.menu.items[0]
    controller.update(with: Snapshot(cpu: nil, gpu: 0.5, ram: 0.9))
    XCTAssertTrue(cpu.accessibilityLabel()?.contains("CPU: Unavailable") == true)
    controller.update(with: Snapshot(cpu: 0.42, gpu: 0.5, ram: 0.9))
    XCTAssertTrue(cpu.accessibilityLabel()?.contains("CPU: 42% (User 42%, System 0%)") == true)
    XCTAssertEqual(cpu.state, .off)
    XCTAssertEqual(dock?.metric, .ram)
    XCTAssertEqual(dock?.value, "90%")
  }

  func testAllMenuBarCombinationsKeepHistoryAndDockIndependent() throws {
    for metric in [nil, Preferences.Metric.cpu, .gpu, .ram] {
      let suite = UUID().uuidString
      let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
      defer { defaults.removePersistentDomain(forName: suite) }
      let prefs = Preferences(defaults: defaults)
      prefs.showInDock = metric != nil
      prefs.dockMetric = metric ?? .cpu
      var dock: DockReading?
      let controller = StatusBarController(preferences: prefs) { dock = $0 }
      let menu = controller.menu
      let history = try XCTUnwrap(menu.items[3].view as? LoadHistoryView)
      let sample = Snapshot(cpu: 0.42, gpu: 0.55, ram: 0.9, memory: MemorySample(pressure: .warning))
      controller.update(with: sample)
      let titles = ["CPU", "GPU", "RAM"]
      let items = try titles.map { try XCTUnwrap(menu.item(withTitle: $0)) }
      // Each step toggles one checkbox. Cover every nonempty subset, then restore defaults.
      var previous = 3
      for mask in [3, 1, 5, 4, 6, 2, 3, 7, 3] {
        if previous != mask {
          let item = items[(previous ^ mask).trailingZeroBitCount]
          menu.performActionForItem(at: menu.index(of: item))
        }
        previous = mask
        controller.update(with: sample)
        let expected = [1, 2, 4].map { mask & $0 != 0 }
        let visible = prefs.metricVisibility
        XCTAssertEqual([visible.cpu, visible.gpu, visible.ram], expected)
        XCTAssertEqual(items.map { $0.state == .on }, expected)
        XCTAssertTrue(menu.items[3].view === history)
        XCTAssertFalse(history.isHidden)
        XCTAssertEqual(controller.cpuReading.slots.last?.cpu, 0.42)
        XCTAssertEqual(controller.gpuReading.slots.last?.gpu, 0.55)
        XCTAssertEqual(controller.ramReading.value, "90%")
        XCTAssertEqual(controller.ramReading.slots.last?.ram, 0.9)
        XCTAssertEqual(Preferences(defaults: defaults).metricVisibility, visible)
        XCTAssertEqual(history.history.slots.last?.cpu, 0.42)
        XCTAssertEqual(history.history.slots.last?.gpu, 0.55)
        XCTAssertEqual(history.history.slots.last?.pressure, .warning)
        XCTAssertEqual(dock?.metric, metric)
        XCTAssertEqual(prefs.showInDock, metric != nil)
      }
    }
  }

  func testNativeMetricRowsRemainActionableWhileReadingsRefresh() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = StatusBarController(preferences: Preferences(defaults: defaults)) { _ in }
    let menu = controller.menu
    let readings = [controller.cpuReading, controller.gpuReading, controller.ramReading]
    for (item, reading) in zip(menu.items, readings) {
      XCTAssertEqual(menu.items.filter { $0.title == item.title }.count, 1)
      XCTAssertNil(item.view)
      XCTAssertTrue(item.isEnabled)
      XCTAssertTrue(item.target === controller)
      XCTAssertTrue(item.isAccessibilityElement())
      XCTAssertEqual(item.accessibilityRole(), .menuItem)
      XCTAssertFalse(reading.isAccessibilityElement())
      reading.frame = NSRect(x: 0, y: 0, width: 372, height: 22)
      XCTAssertNil(reading.hitTest(NSPoint(x: 130, y: 10)))
      controller.menu(menu, willHighlight: item)
      controller.update(with: Snapshot(cpu: 0.3, gpu: 0.3, ram: 0.3))
      XCTAssertTrue(reading.highlighted)
      XCTAssertEqual(reading.value, "30%")
      XCTAssertTrue(item.accessibilityLabel()?.contains("show in menu bar") == true)
      controller.update(with: Snapshot(cpu: 0.6, gpu: 0.6, ram: 0.6))
      XCTAssertEqual(reading.value, "60%")
      XCTAssertTrue(item.accessibilityLabel()?.contains("60%") == true)
    }
    controller.menu(menu, willHighlight: nil)
    XCTAssertFalse(readings.contains { $0.highlighted })
  }

  func testMissingRAMLeavesNoStartupSamplesOrFalseZeros() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = Preferences(defaults: defaults)
    prefs.showInDock = true
    prefs.dockMetric = .ram
    var dock: DockReading?
    let controller = StatusBarController(preferences: prefs) { dock = $0 }
    XCTAssertEqual(controller.ramReading.value, "Unavailable")
    controller.update(with: Snapshot(cpuUsage: nil, gpu: nil, ram: nil))
    XCTAssertTrue(controller.ramReading.slots.allSatisfy { $0.ram == nil })
    XCTAssertEqual(controller.ramReading.value, "Unavailable")
    XCTAssertEqual(dock?.value, "N/A")
  }

  func testRAMTintFollowsCurrentPressureOnly() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = Preferences(defaults: defaults)
    prefs.showInDock = true
    prefs.dockMetric = .ram
    var dock: DockReading?
    let controller = StatusBarController(preferences: prefs) { dock = $0 }
    let ram = try XCTUnwrap(controller.menu.item(withTitle: "RAM"))
    let cases: [(Double, MemoryPressure?, String)] = [
      (0.8, .normal, "80%"), (0.42, .warning, "42%"), (0.3, .critical, "30%"),
      (0.99, nil, "99%"), (0.8, .normal, "80%"),
    ]
    for (usage, level, value) in cases {
      controller.update(with: Snapshot(cpu: 0.5, gpu: 0.75, ram: usage, memory: MemorySample(pressure: level)))
      XCTAssertEqual(controller.ramReading.value, value)
      XCTAssertEqual(controller.ramReading.slots.count, 60)
      XCTAssertEqual(controller.cpuReading.valueColor, .labelColor)
      XCTAssertEqual(controller.gpuReading.valueColor, .labelColor)
      let color = controller.ramReading.valueColor
      switch level {
      case .normal, nil: XCTAssertEqual(color, .labelColor)
      case .warning, .critical:
        NSAppearance(named: .darkAqua)!.performAsCurrentDrawingAppearance {
          let rgb = color.usingColorSpace(.sRGB)!
          XCTAssertGreaterThan(rgb.redComponent, 0.9)
          if level == .warning { XCTAssertGreaterThan(rgb.greenComponent, 0.7) }
          else { XCTAssertLessThan(rgb.greenComponent, 0.6) }
        }
      }
      XCTAssertEqual(ram.accessibilityLabel(), "RAM: \(value) used, memory pressure \(level?.label ?? "Unavailable"), show in menu bar")
      XCTAssertEqual(dock?.pressure, level)
      XCTAssertEqual(dock?.value, value)
    }
  }

  func testMenuPreservesActionsAndSeparatesPressureFromRAM() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = StatusBarController(preferences: Preferences(defaults: defaults))
    let menu = controller.menu
    let view = try XCTUnwrap(menu.items[3].view as? LoadHistoryView)
    controller.update(with: Snapshot(cpu: 0.1, gpu: nil, ram: 0.95, memory: MemorySample(pressure: .normal)))
    XCTAssertEqual(view.accessibilityLabel(), "Swap used: Unavailable. CPU, GPU and RAM usage history: 5 minutes, 5 second peaks.")
    XCTAssertEqual(menu.items.prefix(3).map(\.title), ["CPU", "GPU", "RAM"])
    XCTAssertEqual(controller.cpuReading.value, "10%")
    XCTAssertEqual(controller.gpuReading.value, "Unavailable")
    XCTAssertEqual(controller.ramReading.value, "95%")
    XCTAssertTrue(menu.items[4].isSeparatorItem)
    for title in ["CPU", "GPU", "RAM", "Quit Minimon"] {
      XCTAssertNotNil(menu.item(withTitle: title)?.action, title)
    }
    XCTAssertEqual(menu.item(withTitle: "Interval")?.submenu?.items.count, 4)
    XCTAssertTrue(menu.items.contains { $0.title.hasPrefix("Launch at Login") })
    controller.update(with: Snapshot(cpu: 0, gpu: 0, ram: 0.2, memory: MemorySample(pressure: .critical)))
    XCTAssertTrue(menu.items[2].accessibilityLabel()?.contains("Critical") == true)
    XCTAssertEqual(controller.gpuReading.value, "0%")
    XCTAssertEqual(controller.ramReading.value, "20%")
  }
}
