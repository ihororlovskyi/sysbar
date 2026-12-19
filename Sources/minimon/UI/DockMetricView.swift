import AppKit

struct DockReading: Equatable {
  let metric: Preferences.Metric
  let percent: Int?

  let pressure: MemoryPressure?
  let cpuPeaks: [CPUUsage?]
  let gpuPeaks: [Double?]
  let breakdown: String?

  init(metric: Preferences.Metric, snapshot: Snapshot?, slots: [LoadHistory.Slot] = []) {
    pressure = metric == .ram ? snapshot?.memory.pressure : nil
    self.metric = metric
    let value: Double?
    switch metric {
    case .cpu: value = snapshot?.cpu
    case .gpu: value = snapshot?.gpu
    case .ram: value = snapshot?.ram
    }
    percent = value.map { Int(($0 * 100).rounded()) }
    // Reuse the most recent 80 seconds of the menu's five-second peaks.
    cpuPeaks = metric == .cpu ? (slots.isEmpty ? [snapshot?.cpuUsage] : slots.suffix(16).map(\.cpuUsage)) : []
    gpuPeaks = metric == .gpu ? (slots.isEmpty ? [value] : slots.suffix(16).map(\.gpu)) : []
    breakdown = metric == .cpu ? snapshot?.cpuUsage?.breakdown : nil
  }

  var title: String { metric.rawValue.uppercased() }
  var value: String { percent.map { "\($0)%" } ?? "N/A" }
}

@MainActor
final class DockMetricView: NSView {
  private(set) var reading: DockReading {
    didSet { updateAccessibility() }
  }

  private func updateAccessibility() {
    let pressure = reading.metric == .ram ? ", pressure \(reading.pressure?.label ?? "Unavailable")" : ""
    let split = reading.breakdown.map { ", \($0)" } ?? ""
    setAccessibilityLabel("\(reading.title) \(reading.value)\(split)\(pressure)")
  }

  init(reading: DockReading) {
    self.reading = reading
    super.init(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    updateAccessibility()
  }

  required init?(coder: NSCoder) { nil }

  static func display(_ reading: DockReading?) {
    let tile = NSApp.dockTile
    guard let reading else {
      if tile.contentView is DockMetricView { tile.contentView = nil }
      if NSApp.activationPolicy() == .regular { NSApp.setActivationPolicy(.accessory) }
      return
    }
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    if let view = tile.contentView as? DockMetricView {
      guard view.reading != reading else { return }
      view.reading = reading
    } else {
      tile.contentView = DockMetricView(reading: reading)
    }
    tile.display()
  }

  override func draw(_ dirtyRect: NSRect) {
    // Draw in a fixed design space even when the Dock resizes the tile.
    let scale = min(bounds.width, bounds.height) / 128
    guard scale > 0, let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x: bounds.midX - 64 * scale, y: bounds.midY - 64 * scale)
    context.scaleBy(x: scale, y: scale)
    NSColor.black.setFill()
    if reading.metric == .gpu {
      let square = NSRect(x: 0, y: 0, width: 128, height: 128)
      square.fill()
      if reading.gpuPeaks.allSatisfy({ $0 == nil }) {
        drawUnavailable()
      } else {
        drawGPU(in: square, context: context)
      }
      return
    }

    let tile = NSRect(x: 6, y: 6, width: 116, height: 116)
    NSBezierPath(roundedRect: tile, xRadius: 23, yRadius: 23).fill()
    guard let percent = reading.percent else {
      drawUnavailable()
      return
    }

    let chart = tile.insetBy(dx: 10, dy: 14)
    if reading.metric == .cpu {
      drawCPU(in: chart)
    } else {
      drawRAM(percent, in: chart)
    }
  }

  private func drawUnavailable() {
    let mark = NSBezierPath(ovalIn: NSRect(x: 35, y: 35, width: 58, height: 58))
    mark.move(to: NSPoint(x: 44, y: 84))
    mark.line(to: NSPoint(x: 84, y: 44))
    mark.lineWidth = 7
    NSColor(white: 0.62, alpha: 1).setStroke()
    mark.stroke()
  }

  private func drawCPU(in rect: NSRect) {
    // The green silhouette reaches the total. Red covers its System portion.
    drawLayer(in: rect, color: .systemGreen) { _ in 1 }
    drawLayer(in: rect, color: .systemRed) { $0.total > 0 ? $0.system / $0.total : 0 }
  }

  private func drawLayer(in rect: NSRect, color: NSColor, fraction: (CPUUsage) -> Double) {
    let step = rect.width / CGFloat(reading.cpuPeaks.count)
    let path = NSBezierPath()
    // Close each run separately so a missing measurement never bridges a gap.
    for (i, peak) in reading.cpuPeaks.enumerated() {
      guard let peak else { continue }
      let x = rect.minX + CGFloat(i) * step
      let y = rect.minY + max(2, peak.total * rect.height) * fraction(peak)
      if i == 0 || reading.cpuPeaks[i - 1] == nil {
        path.move(to: NSPoint(x: x, y: rect.minY))
        path.line(to: NSPoint(x: x, y: y))
      }
      path.line(to: NSPoint(x: x + step / 2, y: y))
      if i == reading.cpuPeaks.count - 1 || reading.cpuPeaks[i + 1] == nil {
        path.line(to: NSPoint(x: x + step, y: y))
        path.line(to: NSPoint(x: x + step, y: rect.minY))
        path.close()
      }
    }
    color.setFill()
    path.fill()
  }

  private func drawGPU(in rect: NSRect, context: CGContext) {
    let pixels = max(1, Int(context.convertToDeviceSpace(rect).width.rounded()))
    let peaks = reading.gpuPeaks
    // Reserve a pixel between cells. Merge adjacent time slots only when
    // the raster cannot fit all 16 columns, retaining the full time span.
    let count = min(16, (pixels + 1) / 2)
    let gap = max(1, pixels / 64)
    let unit = rect.width / CGFloat(pixels)
    // Keep every square the same size. Distribute spare pixels across
    // internal gaps and anchor the first and last cells to opposite edges.
    let side = (pixels - (count - 1) * gap) / count
    let length = CGFloat(side) * unit
    func offset(_ index: Int) -> CGFloat {
      let pitch = CGFloat(pixels - side) / CGFloat(max(1, count - 1))
      return (CGFloat(index) * pitch).rounded() * unit
    }

    NSColor(srgbRed: 0.1, green: 0.58, blue: 1, alpha: 1).setFill()
    for column in 0..<count {
      let first = column * peaks.count / count
      let end = (column + 1) * peaks.count / count
      guard let peak = peaks[first..<end].compactMap({ $0 }).max() else { continue }
      let x = offset(column)
      let rows = max(1, Int((peak * Double(count)).rounded()))
      for row in 0..<rows {
        NSRect(x: x, y: offset(row), width: length, height: length).fill()
      }
    }
  }

  private func drawRAM(_ percent: Int, in rect: NSRect) {
    let track = rect.insetBy(dx: 0, dy: 24)
    let outline = NSBezierPath(roundedRect: track, xRadius: 8, yRadius: 8)
    NSColor(white: 0.23, alpha: 1).setFill()
    outline.fill()
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    outline.addClip()
    switch reading.pressure {
    case .critical: NSColor.systemRed.setFill()
    case .warning: NSColor.systemYellow.setFill()
    default: NSColor.white.setFill()
    }
    var fill = track
    fill.size.width *= CGFloat(percent) / 100
    fill.fill()
  }
}
