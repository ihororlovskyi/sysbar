import AppKit

// PROTOTYPE (charts): dropdown chart views. Pure AppKit, drawn in draw(_:)
// with semantic colours so light and dark menus resolve them on their own.

enum ChartStyle {
  /// One hue for every chart: they all encode "how busy", so colour carries no
  /// identity and the labels name the metric.
  static var tint: NSColor { .systemBlue }
  static var areaAlpha: CGFloat { 0.22 }
  static var trackColor: NSColor { NSColor.labelColor.withAlphaComponent(0.06) }
  static var gridColor: NSColor { NSColor.labelColor.withAlphaComponent(0.10) }
  static let horizontalInset: CGFloat = 14
  static let menuWidth: CGFloat = 280
}

/// Turns a history (oldest first, `nil` for missing samples) into polyline
/// segments; a `nil` breaks the line instead of dropping it to zero.
enum SparklineGeometry {
  static func segments(_ values: [Float?], in rect: NSRect, maxValue: Float) -> [[NSPoint]] {
    guard values.count > 1, maxValue > 0 else { return [] }
    let step = rect.width / CGFloat(values.count - 1)
    var result: [[NSPoint]] = []
    var current: [NSPoint] = []
    for (index, value) in values.enumerated() {
      guard let value else {
        if !current.isEmpty { result.append(current) }
        current = []
        continue
      }
      let fraction = CGFloat(min(1, max(0, value / maxValue)))
      current.append(NSPoint(x: rect.minX + CGFloat(index) * step, y: rect.minY + fraction * rect.height))
    }
    if !current.isEmpty { result.append(current) }
    return result
  }

  /// Draws the filled area and the line on top of it.
  static func draw(_ values: [Float?], in rect: NSRect, maxValue: Float, lineWidth: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: rect).addClip()
    for segment in segments(values, in: rect, maxValue: maxValue) {
      guard let first = segment.first, let last = segment.last else { continue }
      if segment.count == 1 {
        ChartStyle.tint.setFill()
        NSBezierPath(ovalIn: NSRect(x: first.x - 1.5, y: first.y - 1.5, width: 3, height: 3)).fill()
        continue
      }
      let area = NSBezierPath()
      area.move(to: NSPoint(x: first.x, y: rect.minY))
      segment.forEach { area.line(to: $0) }
      area.line(to: NSPoint(x: last.x, y: rect.minY))
      area.close()
      ChartStyle.tint.withAlphaComponent(ChartStyle.areaAlpha).setFill()
      area.fill()

      let line = NSBezierPath()
      line.move(to: first)
      segment.dropFirst().forEach { line.line(to: $0) }
      line.lineWidth = lineWidth
      line.lineJoinStyle = .round
      line.lineCapStyle = .round
      ChartStyle.tint.setStroke()
      line.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
  }
}

func formatPercent(_ value: Float?) -> String {
  guard let value else { return "-" }
  return "\(Int((value * 100).rounded()))%"
}

/// Variant A: one history chart for one system metric (CPU, GPU or RAM).
@MainActor
final class MetricChartView: NSView {
  static let height: CGFloat = 60

  private let title: String
  private var values: [Float?] = []
  private var windowSeconds: Int = 60

  init(title: String, width: CGFloat = ChartStyle.menuWidth) {
    self.title = title
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
    autoresizingMask = [.width]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  func update(values: [Float?], windowSeconds: Int) {
    self.values = values
    self.windowSeconds = windowSeconds
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    let inset = ChartStyle.horizontalInset
    let content = bounds.insetBy(dx: inset, dy: 0)

    // Header: metric name and window on the left, current value on the right.
    let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    let captionFont = NSFont.systemFont(ofSize: 11)
    let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    let header = NSMutableAttributedString(
      string: title,
      attributes: [.font: titleFont, .foregroundColor: NSColor.labelColor]
    )
    header.append(NSAttributedString(
      string: "  last \(windowSeconds) s",
      attributes: [.font: captionFont, .foregroundColor: NSColor.secondaryLabelColor]
    ))
    let headerY = bounds.maxY - 6 - header.size().height
    header.draw(at: NSPoint(x: content.minX, y: headerY))

    let latest = values.last ?? nil
    var right = NSMutableAttributedString(
      string: formatPercent(latest),
      attributes: [.font: valueFont, .foregroundColor: NSColor.labelColor]
    )
    if let average = average {
      let line = NSMutableAttributedString(
        string: "avg \(formatPercent(average))   ",
        attributes: [.font: captionFont, .foregroundColor: NSColor.secondaryLabelColor]
      )
      line.append(right)
      right = line
    }
    right.draw(at: NSPoint(x: content.maxX - right.size().width, y: headerY))

    // Plot: rounded track, 50 % guide, area + line, dot on the newest sample.
    let plot = NSRect(x: content.minX, y: 6, width: content.width, height: headerY - 6 - 4)
    ChartStyle.trackColor.setFill()
    NSBezierPath(roundedRect: plot, xRadius: 4, yRadius: 4).fill()

    ChartStyle.gridColor.setStroke()
    let guide = NSBezierPath()
    let guideY = (plot.midY).rounded(.down) + 0.5
    guide.move(to: NSPoint(x: plot.minX + 4, y: guideY))
    guide.line(to: NSPoint(x: plot.maxX - 4, y: guideY))
    guide.lineWidth = 1
    guide.setLineDash([2, 3], count: 2, phase: 0)
    guide.stroke()

    let inner = plot.insetBy(dx: 1, dy: 1)
    SparklineGeometry.draw(values, in: inner, maxValue: 1, lineWidth: 1.5)

    if let last = SparklineGeometry.segments(values, in: inner, maxValue: 1).last?.last, latest != nil {
      ChartStyle.tint.setFill()
      NSBezierPath(ovalIn: NSRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)).fill()
    }
  }

  private var average: Float? {
    let present = values.compactMap { $0 }
    guard !present.isEmpty else { return nil }
    return present.reduce(0, +) / Float(present.count)
  }
}

/// Variant B header: what the rows show and in which unit.
@MainActor
final class ProcessHeaderView: NSView {
  static let height: CGFloat = 24

  init(width: CGFloat = ChartStyle.menuWidth) {
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
    autoresizingMask = [.width]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func draw(_ dirtyRect: NSRect) {
    let content = bounds.insetBy(dx: ChartStyle.horizontalInset, dy: 0)
    let title = NSAttributedString(
      string: "Top processes - CPU",
      attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor]
    )
    let caption = NSAttributedString(
      string: "100% = one core",
      attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
    )
    let y = (bounds.height - title.size().height) / 2
    title.draw(at: NSPoint(x: content.minX, y: y))
    caption.draw(at: NSPoint(x: content.maxX - caption.size().width, y: y))
  }
}

/// Variant B row: process name, sparkline, current CPU load.
@MainActor
final class ProcessRowView: NSView {
  static let height: CGFloat = 22
  static let valueWidth: CGFloat = 44
  static let sparklineWidth: CGFloat = 110

  private var row: ProcessRow?
  private var scaleMax: Float = 1

  init(width: CGFloat = ChartStyle.menuWidth) {
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
    autoresizingMask = [.width]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// `scaleMax` is shared by all rows so the curves compare with each other.
  func update(row: ProcessRow?, scaleMax: Float) {
    self.row = row
    self.scaleMax = scaleMax
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let row else { return }
    let content = bounds.insetBy(dx: ChartStyle.horizontalInset, dy: 0)

    let valueText = NSAttributedString(
      string: formatPercent(row.latest),
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        .foregroundColor: NSColor.labelColor,
      ]
    )
    let valueSize = valueText.size()
    valueText.draw(at: NSPoint(x: content.maxX - valueSize.width, y: (bounds.height - valueSize.height) / 2))

    let sparkRect = NSRect(
      x: content.maxX - Self.valueWidth - Self.sparklineWidth,
      y: 4,
      width: Self.sparklineWidth,
      height: bounds.height - 8
    )
    ChartStyle.trackColor.setFill()
    NSBezierPath(roundedRect: sparkRect, xRadius: 2, yRadius: 2).fill()
    SparklineGeometry.draw(row.values, in: sparkRect.insetBy(dx: 1, dy: 1), maxValue: scaleMax, lineWidth: 1)

    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    let name = NSAttributedString(
      string: row.name,
      attributes: [
        .font: NSFont.systemFont(ofSize: 12),
        .foregroundColor: NSColor.labelColor,
        .paragraphStyle: paragraph,
      ]
    )
    let nameHeight = name.size().height
    let nameRect = NSRect(
      x: content.minX,
      y: (bounds.height - nameHeight) / 2,
      width: sparkRect.minX - 8 - content.minX,
      height: nameHeight
    )
    name.draw(with: nameRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
  }
}

/// Y-scale of the process sparklines; both are rendered by the harness so
/// the owner can compare them.
enum ProcessChartScale: CaseIterable {
  /// Full height = one busy core; heavier processes clip at the top and only
  /// the number shows how far above 100 % they are (Vitals draws extra
  /// layers for that). Light processes stay readable.
  case oneCore
  /// Full height = the busiest sample on screen rounded up to whole cores, the
  /// same for every row, so curves compare honestly but small ones go flat.
  case sharedPeak

  func maxValue(for rows: [ProcessRow]) -> Float {
    switch self {
    case .oneCore:
      return 1
    case .sharedPeak:
      let peak = rows.flatMap { $0.values.compactMap { $0 } }.max() ?? 0
      return max(1, peak.rounded(.up))
    }
  }
}
