import AppKit
import XCTest
@testable import minimon

/// PROTOTYPE (charts): offscreen render harness. Draws the dropdown chart
/// views with fixture data into PNGs, light and dark, so the look can be
/// reviewed without opening the menu or granting Screen Recording.
///
/// Output: `build/prototype-screenshots/` in the repository (gitignored), or
/// `MINIMON_PROTOTYPE_SCREENSHOTS_DIR`. Skipped on CI.
@MainActor
final class ChartPrototypeRenderTests: XCTestCase {
  private static let scale: CGFloat = 2

  func test_renderVariantAMetricCharts() throws {
    try renderBothAppearances(named: "variant-a-metric-charts") {
      let cpu = MetricChartView(title: "CPU")
      cpu.update(values: Fixtures.cpu, windowSeconds: 60)
      let gpu = MetricChartView(title: "GPU")
      gpu.update(values: Fixtures.gpu, windowSeconds: 60)
      let ram = MetricChartView(title: "RAM")
      ram.update(values: Fixtures.ram, windowSeconds: 60)
      return [cpu, gpu, ram]
    }
  }

  func test_renderVariantAWarmingUp() throws {
    try renderBothAppearances(named: "variant-a-warming-up") {
      let cpu = MetricChartView(title: "CPU")
      cpu.update(values: Array(repeating: nil, count: 45) + Fixtures.cpu.suffix(15), windowSeconds: 60)
      return [cpu]
    }
  }

  func test_renderVariantBTopProcessesOneCoreScale() throws {
    try renderVariantB(named: "variant-b-top-processes-one-core-scale", scale: .oneCore)
  }

  func test_renderVariantBTopProcessesSharedScale() throws {
    try renderVariantB(named: "variant-b-top-processes-shared-scale", scale: .sharedPeak)
  }

  private func renderVariantB(named name: String, scale mode: ProcessChartScale) throws {
    try renderBothAppearances(named: name) {
      let rows = Fixtures.processes
      let scale = mode.maxValue(for: rows)
      var views: [NSView] = [ProcessHeaderView()]
      for row in rows {
        let view = ProcessRowView()
        view.update(row: row, scaleMax: scale)
        views.append(view)
      }
      return views
    }
  }

  // MARK: - Harness

  private func renderBothAppearances(named name: String, makeItems: () -> [NSView]) throws {
    try XCTSkipIf(
      ProcessInfo.processInfo.environment["CI"] == "true",
      "render harness writes review PNGs; run locally"
    )
    let dir = Self.outputDirectory()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (suffix, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      let menu = MenuMockView(items: makeItems())
      let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
      menu.appearance = appearance
      let data = try XCTUnwrap(Self.png(of: menu, appearance: appearance))
      let url = dir.appendingPathComponent("\(name)-\(suffix).png")
      try data.write(to: url)
      XCTAssertGreaterThan(data.count, 1_000, url.path)
    }
  }

  private static func outputDirectory(file: StaticString = #filePath) -> URL {
    if let override = ProcessInfo.processInfo.environment["MINIMON_PROTOTYPE_SCREENSHOTS_DIR"] {
      return URL(fileURLWithPath: override)
    }
    // Tests/minimonTests/<this file> -> repository root.
    return URL(fileURLWithPath: String(describing: file))
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("build/prototype-screenshots")
  }

  private static func png(of view: NSView, appearance: NSAppearance) -> Data? {
    let size = view.bounds.size
    guard let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: Int(size.width * scale),
      pixelsHigh: Int(size.height * scale),
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else { return nil }
    bitmap.size = size
    appearance.performAsCurrentDrawingAppearance {
      view.cacheDisplay(in: view.bounds, to: bitmap)
    }
    return bitmap.representation(using: .png, properties: [:])
  }
}

/// Stand-in for the open dropdown: menu-coloured rounded panel, the chart
/// items stacked at the top, then a few ordinary items for scale. The real
/// menu is translucent (vibrancy), so its background varies with the desktop.
@MainActor
private final class MenuMockView: NSView {
  private static let ordinaryItems = ["\u{2713} CPU  12%", "\u{2713} GPU  4%", "RAM  66%", "Interval", "Chart Prototype"]
  private static let itemHeight: CGFloat = 22
  private static let padding: CGFloat = 6

  init(items: [NSView]) {
    let chartsHeight = items.reduce(0) { $0 + $1.frame.height }
    let height = Self.padding * 2 + chartsHeight + 11 + CGFloat(Self.ordinaryItems.count) * Self.itemHeight
    super.init(frame: NSRect(x: 0, y: 0, width: ChartStyle.menuWidth, height: height))
    var top = height - Self.padding
    for item in items {
      top -= item.frame.height
      item.frame = NSRect(x: 0, y: top, width: ChartStyle.menuWidth, height: item.frame.height)
      addSubview(item)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()

    let ordinaryHeight = CGFloat(Self.ordinaryItems.count) * Self.itemHeight
    let separatorY = Self.padding + ordinaryHeight + 5.5
    NSColor.separatorColor.setStroke()
    let separator = NSBezierPath()
    separator.move(to: NSPoint(x: ChartStyle.horizontalInset, y: separatorY))
    separator.line(to: NSPoint(x: bounds.maxX - ChartStyle.horizontalInset, y: separatorY))
    separator.stroke()

    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.menuFont(ofSize: 13),
      .foregroundColor: NSColor.labelColor,
    ]
    for (index, title) in Self.ordinaryItems.enumerated() {
      let y = Self.padding + ordinaryHeight - CGFloat(index + 1) * Self.itemHeight + 3
      NSAttributedString(string: title, attributes: attributes)
        .draw(at: NSPoint(x: ChartStyle.horizontalInset, y: y))
    }
  }
}

/// Deterministic fixture series, 60 one-second slots each, oldest first.
/// Process names are the current user's own processes: libproc cannot read
/// root or other-user ones (WindowServer, launchd, mds_stores) without privileges.
private enum Fixtures {
  static let cpu: [Float?] = (0..<60).map { i in
    let base = 0.18 + 0.08 * sin(Float(i) / 5)
    let burst: Float = (38...46).contains(i) ? 0.55 : 0
    return min(1, base + burst)
  }

  static let gpu: [Float?] = (0..<60).map { i in
    (20...30).contains(i) ? 0.42 + 0.1 * sin(Float(i)) : 0.04
  }

  static let ram: [Float?] = (0..<60).map { i in 0.61 + Float(i) * 0.0008 }

  private static let processSeeds: [(String, Float, Float)] = [
    ("swift-frontend", 2.4, 1.9),
    ("Safari", 0.35, 0.22),
    ("Terminal", 0.28, 0.31),
    ("Xcode", 0.2, 0.12),
    ("com.apple.WebKit.WebContent", 0.15, 0.18),
    ("Finder", 0.12, 0.0),
    ("Music", 0.06, 0.05),
    ("minimon", 0.01, 0.01),
  ]

  static let processes: [ProcessRow] = processSeeds.enumerated().map { index, entry in
    let (name, peak, last) = entry
    let values: [Float?] = (0..<60).map { i in
      if i == 59 { return last }
      let wave = 0.5 + 0.5 * sin(Float(i + index * 7) / 4)
      return peak * (0.35 + 0.65 * wave)
    }
    return ProcessRow(pid: Int32(100 + index), name: name, values: values)
  }
}
