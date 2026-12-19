import Foundation
import Darwin

protocol CPUReading {
  /// Returns CPU utilisation in the range 0.0...1.0, or nil without a valid delta.
  func sample() -> CPUUsage?
}

/// Fractions of the same elapsed host ticks. Keep the original total for rounding.
struct CPUUsage: Equatable, Sendable {
  let total: Double
  let system: Double
  var user: Double { total - system }

  init(total: Double, system: Double) {
    self.total = min(1, max(0, total))
    self.system = min(self.total, max(0, system))
  }

  var breakdown: String {
    let totalPercent = Int((total * 100).rounded())
    let systemPercent = Int((system * 100).rounded())
    return "User \(totalPercent - systemPercent)%, System \(systemPercent)%"
  }
}

struct CPUTicks: Equatable {
  let user: UInt64
  let system: UInt64
  let idle: UInt64
  let nice: UInt64

  var busy: UInt64 { user &+ system &+ nice }
  var total: UInt64 { busy &+ idle }
}

final class CPUReader: CPUReading {
  private let provider: () -> CPUTicks?
  private var previous: CPUTicks?

  init(provider: @escaping () -> CPUTicks? = CPUReader.readHostTicks) {
    self.provider = provider
  }

  func sample() -> CPUUsage? {
    let current = provider()
    defer { previous = current }
    guard let current, let prev = previous,
          current.user >= prev.user, current.system >= prev.system,
          current.nice >= prev.nice, current.idle >= prev.idle else { return nil }

    let busyDelta = current.busy - prev.busy
    let totalDelta = current.total - prev.total
    guard totalDelta > 0 else { return nil }

    // Mach counts nice separately. It belongs to User and is already in busyDelta.
    return CPUUsage(
      total: Double(busyDelta) / Double(totalDelta),
      system: Double(current.system - prev.system) / Double(totalDelta)
    )
  }

  static func readHostTicks() -> CPUTicks? {
    var info = host_cpu_load_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
    let host = mach_host_self()

    let kr = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { reboundPtr in
        host_statistics(host, HOST_CPU_LOAD_INFO, reboundPtr, &count)
      }
    }

    guard kr == KERN_SUCCESS else { return nil }

    return CPUTicks(
      user: UInt64(info.cpu_ticks.0),
      system: UInt64(info.cpu_ticks.1),
      idle: UInt64(info.cpu_ticks.2),
      nice: UInt64(info.cpu_ticks.3)
    )
  }
}
