import AppKit
import XCTest
@testable import minimon

@MainActor
final class DockTests: XCTestCase {
  func testDefaultsPersistenceAndMenuActions() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = Preferences(defaults: defaults)
    XCTAssertFalse(prefs.showInDock)
    XCTAssertEqual(prefs.dockMetric, .cpu)
    var output: [DockReading?] = []
    let controller = StatusBarController(preferences: prefs) { output.append($0) }
    let menu = try XCTUnwrap(controller.menu.item(withTitle: "Dock Icon")?.submenu)
    func choose(_ title: String) throws {
      let item = try XCTUnwrap(menu.item(withTitle: title))
      menu.performActionForItem(at: menu.index(of: item))
    }

    controller.update(with: Snapshot(cpu: 0.25, gpu: nil, ram: 0.95, memory: MemorySample(pressure: .normal)))
    XCTAssertEqual(output, [nil])
    try choose("Show in Dock")
    XCTAssertEqual(output.last??.value, "25%")
    try choose("GPU")
    XCTAssertEqual(output.last??.value, "N/A")
    controller.update(with: Snapshot(cpu: 0.5, gpu: 0, ram: 0.95, memory: MemorySample(pressure: .normal)))
    XCTAssertEqual(output.last??.value, "0%")
    try choose("RAM")
    XCTAssertEqual(output.last??.value, "95%")
    XCTAssertEqual(menu.items.filter { $0.state == .on }.map(\.title), ["Show in Dock", "RAM"])
    XCTAssertEqual(prefs.metricVisibility, .defaults)
    let restored = Preferences(defaults: defaults)
    XCTAssertTrue(restored.showInDock)
    XCTAssertEqual(restored.dockMetric, .ram)
    try choose("Show in Dock")
    XCTAssertNil(output.last ?? nil)
    XCTAssertFalse(Preferences(defaults: defaults).showInDock)
    XCTAssertEqual(Preferences(defaults: defaults).dockMetric, .ram)
    try choose("CPU")
    XCTAssertNil(output.last ?? nil)
    try choose("Show in Dock")
    XCTAssertEqual(output.last??.value, "50%")
  }

  func testRenderedTileDistinguishesUnavailableFromIdle() throws {
    @MainActor func render(_ gpu: Double?) throws -> Data {
      let sample = Snapshot(cpu: 0, gpu: gpu, ram: 0)
      let view = DockMetricView(reading: DockReading(metric: .gpu, snapshot: sample))
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
    XCTAssertNotEqual(try render(nil), try render(0))
    XCTAssertNotEqual(try render(0), try render(1))
  }

  func testGraphicsOnlyDockAtSmallSizes() throws {
    for size in [16, 24, 32, 48, 64, 128] {
      var placeholder: Data?
      for metric in Preferences.Metric.allCases {
        let missing = DockMetricView(reading: DockReading(metric: metric, snapshot: nil))
        missing.setFrameSize(NSSize(width: size, height: size))
        let rep = try XCTUnwrap(missing.bitmapImageRepForCachingDisplay(in: missing.bounds))
        missing.cacheDisplay(in: missing.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        if metric == .gpu {
          let center = try XCTUnwrap(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB))
          XCTAssertGreaterThan(center.greenComponent, 0.1)
          XCTAssertEqual(center.redComponent, center.blueComponent, accuracy: 0.05)
        } else {
          if let placeholder { XCTAssertEqual(data, placeholder) }
          placeholder = data
        }
        XCTAssertTrue(missing.accessibilityLabel()?.contains(metric.rawValue.uppercased() + " N/A") == true)
      }
    }
  }

  func testGPUGridReachesEveryEdgeAndPreservesTimeRange() throws {
    for size in [16, 24, 32, 48, 64, 128] {
      for scale in [1, 2] {
        let pixels = size * scale
        let full = try gpuBitmap(Array(repeating: 1, count: 16), size: size, scale: scale)
        let last = pixels - 1
        for edge in [0, last] {
          XCTAssertTrue(isBlue(full, edge, 0))
          XCTAssertTrue(isBlue(full, edge, last))
          XCTAssertFalse(isBlue(full, edge, pixels / 2))
          XCTAssertFalse(isBlue(full, pixels / 2 - 1, edge))
        }
        let widths = (0..<pixels).map { isBlue(full, $0, 0) }.split(separator: false).map(\.count)
        XCTAssertEqual(widths.count, min(16, pixels / 2))
        XCTAssertEqual(Set(widths).count, 1)
        var peaks = [Double?](repeating: nil, count: 16)
        peaks[0] = 1
        peaks[1] = 0
        peaks[15] = 0
        let sparse = try gpuBitmap(peaks, size: size, scale: scale)
        XCTAssertTrue(isBlue(sparse, 0, 0))
        XCTAssertFalse(isBlue(sparse, last, 0))
        XCTAssertTrue(isBlue(sparse, last, last))
        XCTAssertFalse(isBlue(sparse, pixels / 4, last))
        peaks[15] = nil
        let missing = try gpuBitmap(peaks, size: size, scale: scale)
        XCTAssertTrue(isBlue(missing, 0, 0))
        XCTAssertFalse(isBlue(missing, last, last))
      }
    }
  }

  private func gpuBitmap(_ peaks: [Double?], size: Int, scale: Int) throws -> NSBitmapImageRep {
    let sample = Snapshot(cpu: 0, gpu: peaks.last ?? nil, ram: 0)
    let slots = peaks.map { LoadHistory.Slot(gpu: $0) }
    let view = DockMetricView(reading: DockReading(metric: .gpu, snapshot: sample, slots: slots))
    view.setFrameSize(NSSize(width: size, height: size))
    let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size * scale,
      pixelsHigh: size * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    view.draw(view.bounds)
    XCTAssertEqual(view.accessibilityLabel(), "GPU " + view.reading.value)
    return bitmap
  }

  private func isBlue(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
    return color.blueComponent > color.greenComponent && color.greenComponent > color.redComponent
  }

  func testDockHistoryRetainsPeaksAndGapsWhenSwitching() {
    var history = LoadHistory()
    let first = Snapshot(cpu: 0.2, gpu: 0.8, ram: 0.9)
    let last = Snapshot(cpu: 0.5, gpu: 0.3, ram: 0.9)
    history.record(first, at: 0)
    history.record(last, at: 10)
    let cpu = DockReading(metric: .cpu, snapshot: last, slots: history.slots)
    let gpu = DockReading(metric: .gpu, snapshot: last, slots: history.slots)
    XCTAssertEqual(cpu.cpuPeaks.count, 16)
    XCTAssertEqual(cpu.cpuPeaks.suffix(3).map { $0?.total }, [0.2, nil, 0.5])
    XCTAssertEqual(Array(gpu.gpuPeaks.suffix(3)), [0.8, nil, 0.3])
    XCTAssertEqual(cpu.value, "50%")
  }

  func testRAMColorUsesPressureAndDoesNotLeakIntoCPUOrGPU() throws {
    @MainActor func render(_ metric: Preferences.Metric, _ level: MemoryPressure?) throws -> Data {
      let sample = Snapshot(cpu: 1, gpu: 1, ram: 0.98, memory: MemorySample(pressure: level))
      let view = DockMetricView(reading: DockReading(metric: metric, snapshot: sample))
      XCTAssertTrue(view.accessibilityLabel()?.contains(view.reading.value) == true)
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
    XCTAssertEqual(try render(.ram, nil), try render(.ram, .normal))
    XCTAssertNotEqual(try render(.ram, .normal), try render(.ram, .warning))
    XCTAssertNotEqual(try render(.ram, .warning), try render(.ram, .critical))
    for metric in [Preferences.Metric.cpu, .gpu] {
      XCTAssertEqual(try render(metric, .normal), try render(metric, .critical))
    }
  }

  func testDisplayMapsSelectedMetricAndHandlesMissingReadings() {
    let sample = Snapshot(cpu: 1, gpu: 0.426, ram: 0.32)
    XCTAssertEqual(DockReading(metric: .cpu, snapshot: sample).value, "100%")
    XCTAssertEqual(DockReading(metric: .gpu, snapshot: sample).value, "43%")
    XCTAssertEqual(DockReading(metric: .ram, snapshot: sample).value, "32%")
    XCTAssertEqual(DockReading(metric: .gpu, snapshot: nil).value, "N/A")
  }
}
