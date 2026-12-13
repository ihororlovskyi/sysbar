import Darwin
import Foundation

// PROTOTYPE (charts, variant B): per-process CPU history for the dropdown.

/// Cumulative CPU time of one process at one moment.
struct ProcessCPUTime: Equatable, Sendable {
  let pid: Int32
  let name: String
  /// User + system CPU time since the process started, in nanoseconds.
  let cpuNanoseconds: UInt64
}

protocol ProcessCPUReading: Sendable {
  func read() -> [ProcessCPUTime]
}

/// One dropdown row: a process and its recent CPU load.
struct ProcessRow: Equatable, Sendable {
  let pid: Int32
  let name: String
  /// Oldest first; 1.0 means one fully busy core, so values can exceed 1.
  let values: [Float?]
  var latest: Float? { values.last ?? nil }
}

/// Per-process CPU load histories built from cumulative CPU-time readings.
///
/// Load for a tick is `cpuDelta / wallDelta`, i.e. the share of one core, the
/// same unit Activity Monitor's "% CPU" column uses. A process seen for the
/// first time has no delta yet, so its history starts on the next tick.
struct ProcessHistory: Sendable {
  private struct Entry: Sendable {
    let name: String
    var lastCPU: UInt64
    var history: MetricHistory
  }

  private(set) var capacity: Int
  private var entries: [Int32: Entry] = [:]
  private var lastTimestamp: UInt64?

  init(capacity: Int) {
    self.capacity = capacity
  }

  var trackedCount: Int { entries.count }

  /// Records one reading of all processes taken at `timestamp` (nanoseconds
  /// on any monotonic clock). Processes missing from `samples` are dropped;
  /// a pid reused under a different name starts a fresh history.
  mutating func record(_ samples: [ProcessCPUTime], at timestamp: UInt64) {
    let elapsed = lastTimestamp.map { timestamp &- $0 } ?? 0
    var next: [Int32: Entry] = [:]
    next.reserveCapacity(samples.count)
    for sample in samples {
      if var entry = entries[sample.pid], entry.name == sample.name, elapsed > 0 {
        let delta = sample.cpuNanoseconds >= entry.lastCPU ? sample.cpuNanoseconds - entry.lastCPU : 0
        entry.history.add(Float(Double(delta) / Double(elapsed)))
        entry.lastCPU = sample.cpuNanoseconds
        next[sample.pid] = entry
      } else {
        next[sample.pid] = Entry(
          name: sample.name,
          lastCPU: sample.cpuNanoseconds,
          history: MetricHistory(capacity: capacity)
        )
      }
    }
    entries = next
    lastTimestamp = timestamp
  }

  /// Up to `limit` processes with the most CPU time over the window, busiest
  /// first; ties go to the lower pid so the order is stable.
  func top(_ limit: Int) -> [ProcessRow] {
    entries
      .filter { $0.value.history.valueCount > 0 }
      .sorted { lhs, rhs in
        let l = lhs.value.history.total
        let r = rhs.value.history.total
        return l != r ? l > r : lhs.key < rhs.key
      }
      .prefix(limit)
      .map { ProcessRow(pid: $0.key, name: $0.value.name, values: $0.value.history.snapshot()) }
  }

  mutating func resize(to newCapacity: Int) {
    capacity = newCapacity
    for (pid, entry) in entries {
      var resized = entry
      resized.history = entry.history.resized(to: newCapacity)
      entries[pid] = resized
    }
  }

  mutating func reset() {
    entries = [:]
    lastTimestamp = nil
  }
}

/// Reads every process the current user may inspect through libproc:
/// `proc_listallpids` + `proc_pid_rusage` + `proc_name`, no subprocess.
/// Processes of other users (root daemons) fail `proc_pid_rusage` with EPERM
/// and are skipped.
struct LibprocProcessReader: ProcessCPUReading {
  /// `ri_user_time` / `ri_system_time` are Mach absolute time units on Apple
  /// Silicon, so they need the timebase to become nanoseconds.
  private let numer: UInt64
  private let denom: UInt64

  init() {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    numer = UInt64(max(info.numer, 1))
    denom = UInt64(max(info.denom, 1))
  }

  func read() -> [ProcessCPUTime] {
    let estimate = proc_listallpids(nil, 0)
    guard estimate > 0 else { return [] }
    var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
    let count = pids.withUnsafeMutableBytes { buffer in
      proc_listallpids(buffer.baseAddress, Int32(buffer.count))
    }
    guard count > 0 else { return [] }

    var result: [ProcessCPUTime] = []
    result.reserveCapacity(Int(count))
    var nameBuffer = [CChar](repeating: 0, count: 64)
    for pid in pids.prefix(Int(count)) where pid > 0 {
      var usage = rusage_info_v2()
      let status = withUnsafeMutablePointer(to: &usage) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
          proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
        }
      }
      guard status == 0 else { continue }
      let nameLength = proc_name(pid, &nameBuffer, UInt32(nameBuffer.count))
      let name = nameLength > 0 ? String(cString: nameBuffer) : "pid \(pid)"
      let ticks = usage.ri_user_time &+ usage.ri_system_time
      result.append(ProcessCPUTime(pid: pid, name: name, cpuNanoseconds: ticks &* numer / denom))
    }
    return result
  }
}
