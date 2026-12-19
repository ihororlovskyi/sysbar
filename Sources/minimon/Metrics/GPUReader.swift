import Foundation
import IOKit

protocol GPUReading {
  /// Returns GPU utilisation in the range 0.0...1.0.
  func sample() -> Double?
}

final class MockGPUReader: GPUReading {
  private let samples: () -> Double?
  init(samples: @escaping () -> Double?) { self.samples = samples }
  func sample() -> Double? { samples() }
}

/// Reads GPU utilisation from the public IOKit registry. Same approach iStat Menus,
/// Stats.app, asitop, etc. use: enumerate `IOAccelerator` services and pull
/// `Device Utilization %` out of each one's `PerformanceStatistics` dictionary.
/// The driver-specific key may be absent. A reported zero is valid.
final class GPUReader: GPUReading {
  func sample() -> Double? {
    var iter: io_iterator_t = 0
    let matching = IOServiceMatching("IOAccelerator")
    guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else {
      return nil
    }
    defer { IOObjectRelease(iter) }

    var maxUtilization: Double?
    while true {
      let service = IOIteratorNext(iter)
      if service == 0 { break }
      defer { IOObjectRelease(service) }

      let property = IORegistryEntryCreateCFProperty(
        service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
      )
      if let stats = property?.takeRetainedValue() as? [String: Any],
         let utilization = Self.utilization(in: stats) {
        maxUtilization = max(maxUtilization ?? 0, utilization)
      }
    }
    return maxUtilization
  }

  static func utilization(in stats: [String: Any]) -> Double? {
    guard let number = stats["Device Utilization %"] as? NSNumber,
          CFGetTypeID(number) != CFBooleanGetTypeID(),
          (0...100).contains(number.doubleValue) else { return nil }
    return number.doubleValue / 100
  }
}
