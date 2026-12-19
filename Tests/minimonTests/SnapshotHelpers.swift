import AppKit
import XCTest
@testable import minimon

enum SnapshotHelpers {
  static let scale: CGFloat = 2
  static let height: CGFloat = 22

  @MainActor
  static func render(visibility: MetricVisibility, snapshot: Snapshot) -> NSBitmapImageRep {
    let width = StatusBarView.width(for: visibility)
    let view = StatusBarView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    // Manual offscreen drawing must resolve dynamic colors in the reference appearance.
    let appearance = NSAppearance(named: .darkAqua)!
    view.appearance = appearance
    view.update(visibility: visibility)
    view.update(with: snapshot)

    let pixelsWide = Int((width * scale).rounded())
    let pixelsHigh = Int((height * scale).rounded())
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: pixelsWide,
      pixelsHigh: pixelsHigh,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    )!
    bitmap.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    appearance.performAsCurrentDrawingAppearance {
      view.draw(view.bounds)
    }
    NSGraphicsContext.restoreGraphicsState()

    return bitmap
  }

  static func snapshotsDir(for file: StaticString) -> URL {
    URL(fileURLWithPath: String(describing: file))
      .deletingLastPathComponent()
      .appendingPathComponent("__Snapshots__")
  }

  // Compare every decoded sample, ignoring PNG compression and row padding.
  private static func samePixels(_ actual: Data, _ reference: Data) -> Bool {
    guard let lhs = NSBitmapImageRep(data: actual), let rhs = NSBitmapImageRep(data: reference),
          lhs.pixelsWide == rhs.pixelsWide, lhs.pixelsHigh == rhs.pixelsHigh,
          lhs.colorSpace == rhs.colorSpace, lhs.bitmapFormat == rhs.bitmapFormat,
          lhs.bitsPerSample == rhs.bitsPerSample, lhs.samplesPerPixel == rhs.samplesPerPixel,
          lhs.hasAlpha == rhs.hasAlpha else { return false }

    var a = [Int](repeating: 0, count: lhs.samplesPerPixel)
    var b = a
    for y in 0..<lhs.pixelsHigh {
      for x in 0..<lhs.pixelsWide {
        lhs.getPixel(&a, atX: x, y: y)
        rhs.getPixel(&b, atX: x, y: y)
        if a != b { return false }
      }
    }
    return true
  }

  @MainActor
  static func assertSnapshot(
    visibility: MetricVisibility,
    snapshot: Snapshot,
    named name: String,
    file: StaticString = #file,
    line: UInt = #line
  ) throws {
    let bitmap = render(visibility: visibility, snapshot: snapshot)
    guard let actualData = bitmap.representation(using: .png, properties: [:]) else {
      XCTFail("failed to encode actual PNG for \(name)", file: file, line: line)
      return
    }

    // macOS 15.8.3 differs at 3–9 glyph-edge pixels in these fractional-width
    // renders (GitHub Actions run 50511609666). Keep a single exact reference per case.
    var dir = snapshotsDir(for: file)
    if ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 15,
       ["cpu-only-50", "gpu-only-25", "cpu-gpu-5-25"].contains(name) {
      dir.appendPathComponent("macos15")
    }
    let referenceURL = dir.appendingPathComponent("\(name).png")
    let recordMode = ProcessInfo.processInfo.environment["MINIMON_SNAPSHOT_RECORD"] == "1"
    let referenceExists = FileManager.default.fileExists(atPath: referenceURL.path)

    if recordMode || !referenceExists {
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      do {
        try actualData.write(to: referenceURL)
      } catch {
        XCTFail("failed to write reference \(referenceURL.path): \(error)", file: file, line: line)
        return
      }
      XCTFail(
        "recorded reference \(name).png at \(referenceURL.path); re-run without MINIMON_SNAPSHOT_RECORD to verify",
        file: file,
        line: line
      )
      return
    }

    guard let referenceData = try? Data(contentsOf: referenceURL) else {
      XCTFail("failed to read reference at \(referenceURL.path)", file: file, line: line)
      return
    }

    if !samePixels(actualData, referenceData) {
      let actualURL = dir.appendingPathComponent("\(name)-actual.png")
      try actualData.write(to: actualURL)
      XCTFail(
        "snapshot mismatch for \(name); actual saved at \(actualURL.path). Re-record with MINIMON_SNAPSHOT_RECORD=1 if change is intended.",
        file: file,
        line: line
      )
    }
  }
}
