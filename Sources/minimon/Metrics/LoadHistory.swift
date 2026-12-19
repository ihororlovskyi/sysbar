import Foundation

enum MemoryPressure: UInt32, Sendable {
  // kern.memorystatus_vm_pressure_level returns Dispatch pressure flags.
  case normal = 1, warning = 2, critical = 4

  var label: String {
    switch self {
    case .normal: return "Normal"
    case .warning: return "Warning"
    case .critical: return "Critical"
    }
  }
}

struct MemorySample: Equatable, Sendable {
  var pressure: MemoryPressure?
  var swapBytes: UInt64?

  static func read() -> Self {
    var level: UInt32 = 0
    var swap = xsw_usage()
    var levelSize = MemoryLayout.size(ofValue: level)
    var swapSize = MemoryLayout.size(ofValue: swap)
    let hasLevel = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0
    let hasSwap = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0
    return Self(
      pressure: hasLevel && levelSize == MemoryLayout<UInt32>.size ? MemoryPressure(rawValue: level) : nil,
      swapBytes: hasSwap && swapSize == MemoryLayout<xsw_usage>.size ? swap.xsu_used : nil
    )
  }
}

/// Five-second peaks keep brief warnings visible across refresh rates.
/// Empty slots stay empty after sleep or when a driver omits its counters.
struct LoadHistory {
  struct Slot {
    var pressure: MemoryPressure?
    var cpuUsage: CPUUsage?
    var cpu: Double? { cpuUsage?.total }
    var gpu: Double?
    var ram: Double?
  }

  static let count = 60
  private(set) var slots = Array(repeating: Slot(), count: count)
  private var lastBucket: Int?

  mutating func record(_ sample: Snapshot, at time: TimeInterval) {
    let bucket = Int(time / 5)
    if let previous = lastBucket, previous != bucket {
      let shift = bucket < previous ? Self.count : min(Self.count, bucket - previous)
      slots.removeFirst(shift)
      slots.append(contentsOf: repeatElement(Slot(), count: shift))
    }
    lastBucket = bucket
    let i = Self.count - 1
    if let pressure = sample.memory.pressure, pressure.rawValue > (slots[i].pressure?.rawValue ?? 0) {
      slots[i].pressure = pressure
    }
    // Keep the entire winning sample. Independent maxima can exceed the actual peak.
    if let usage = sample.cpuUsage, usage.total > (slots[i].cpu ?? -1) {
      slots[i].cpuUsage = usage
    }
    if let ram = sample.ram {
      slots[i].ram = max(ram, slots[i].ram ?? ram)
    }
    if let gpu = sample.gpu {
      slots[i].gpu = max(gpu, slots[i].gpu ?? gpu)
    }
  }
}
