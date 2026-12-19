import AppKit

@MainActor
final class LoadHistoryView: NSView {
  private(set) var history = LoadHistory()
  private var swap = "Unavailable"

  init() {
    super.init(frame: NSRect(x: 0, y: 0, width: 372, height: 24))
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
  }

  required init?(coder: NSCoder) { nil }

  func update(_ sample: Snapshot) {
    history.record(sample, at: Date.timeIntervalSinceReferenceDate)
    swap = sample.memory.swapBytes.map {
      ByteCountFormatter.string(fromByteCount: Int64(clamping: $0), countStyle: .memory)
    } ?? "Unavailable"
    setAccessibilityLabel("Swap used: \(swap). CPU, GPU and RAM usage history: 5 minutes, 5 second peaks.")
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    text("Swap used", y: 3)
    text(swap, y: 3, right: true)
  }

  fileprivate static func segment(_ index: Int, y: CGFloat, selected: Bool = false) -> NSRect {
    let rect = NSRect(x: 92 + CGFloat(index) * 3, y: y, width: 2, height: 13)
    (selected ? NSColor.black.withAlphaComponent(0.25) : NSColor.labelColor.withAlphaComponent(0.09)).setFill()
    rect.fill()
    return rect
  }

  private func text(_ label: String, y: CGFloat, right: Bool = false) {
    let style = NSMutableParagraphStyle()
    style.alignment = right ? .right : .left
    (label as NSString).draw(in: NSRect(x: 24, y: y, width: bounds.width - 40, height: 17), withAttributes: [
      .paragraphStyle: style,
      .font: NSFont.systemFont(ofSize: 11),
      .foregroundColor: NSColor.secondaryLabelColor,
    ])
  }
}

// Only draw the data. The underlying native item owns the title, checkmark,
// hit testing, keyboard handling and accessibility.
@MainActor
final class MetricReadingView: NSView {
  let metric: Preferences.Metric
  private(set) var value = "Unavailable"
  private(set) var slots: [LoadHistory.Slot] = []
  private(set) var valueColor = NSColor.labelColor
  var highlighted = false { didSet { needsDisplay = true } }

  init(_ metric: Preferences.Metric) {
    self.metric = metric
    super.init(frame: .zero)
    setAccessibilityElement(false)
  }

  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func update(value: String, slots: [LoadHistory.Slot], pressure: MemoryPressure? = nil) {
    self.value = value
    valueColor = metric == .ram ? MemoryPressure.usageColor(pressure) : .labelColor
    self.slots = slots
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    let style = NSMutableParagraphStyle()
    style.alignment = .right
    let rect = NSRect(x: 276, y: floor(bounds.midY - 9), width: max(0, bounds.width - 292), height: 17)
    (value as NSString).draw(in: rect, withAttributes: [
      .paragraphStyle: style, .font: NSFont.systemFont(ofSize: 12),
      .foregroundColor: highlighted ? NSColor.selectedMenuItemTextColor : valueColor,
    ])
    for (index, slot) in slots.enumerated() {
      let bar = LoadHistoryView.segment(index, y: bounds.midY - 6.5, selected: highlighted)
      switch metric {
      case .cpu:
        guard let usage = slot.cpuUsage else { continue }
        let height = max(1, bar.height * usage.total)
        let systemHeight = usage.total > 0 ? height * usage.system / usage.total : 0
        NSColor.systemGreen.setFill()
        NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: height).fill()
        NSColor.systemRed.setFill()
        NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: systemHeight).fill()
      case .gpu:
        guard let gpu = slot.gpu else { continue }
        (highlighted ? NSColor.white : NSColor.systemBlue).setFill()
        NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: max(1, bar.height * gpu)).fill()
      case .ram:
        guard let ram = slot.ram else { continue }
        // Keep usage history independent of the current pressure tint.
        (highlighted ? NSColor.white : NSColor.systemIndigo).setFill()
        NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: max(1, bar.height * ram)).fill()
      }
    }
  }
}
