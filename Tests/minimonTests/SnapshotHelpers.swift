import AppKit
import CryptoKit
import XCTest
@testable import minimon

enum SnapshotHelpers {
  static let scale: CGFloat = 2
  static let height: CGFloat = 22

  // macOS 15 rasterizes a handful of glyph-edge pixels differently on fractional
  // cell widths. Pin the entire reviewed PNG for each variant, with no tolerance.
  // Review the saved -actual.png before updating its SHA-256 with shasum -a 256.
  private static let macOS15References = [
    "cpu-gpu-5-25": "78b7bc0ad8ea72c5cccc098c71dafafdba250e4252e203285645976c4671b51a",
    "cpu-only-50": "6e3c3f3e34ed9543cf0ce628e9a774bd03f01fecbc585c4fb7b7d2445220d0e7",
    "gpu-only-25": "2fc1a6b3b2f9e9cd0b90df1c9bfa49b8f519464121f8b9c3bad71a07b9002051",
  ]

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

    let dir = snapshotsDir(for: file)
    let referenceURL = dir.appendingPathComponent("\(name).png")
    let recordMode = ProcessInfo.processInfo.environment["MINIMON_SNAPSHOT_RECORD"] == "1"
    let referenceExists = FileManager.default.fileExists(atPath: referenceURL.path)

    let actualURL = dir.appendingPathComponent("\(name)-actual.png")

    if ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 15,
       let expected = macOS15References[name] {
      let digest = SHA256.hash(data: actualData).map { String(format: "%02x", $0) }.joined()
      if recordMode || digest != expected {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try actualData.write(to: actualURL)
        XCTFail(
          "Review macOS 15 snapshot at \(actualURL.path) before updating macOS15References. SHA-256 \(digest), expected \(expected)",
          file: file,
          line: line
        )
      }
      return
    }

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

    if actualData != referenceData {
      try? actualData.write(to: actualURL)
      XCTFail(
        "snapshot mismatch for \(name); actual saved at \(actualURL.path). Re-record with MINIMON_SNAPSHOT_RECORD=1 if change is intended.",
        file: file,
        line: line
      )
    }
  }
}
