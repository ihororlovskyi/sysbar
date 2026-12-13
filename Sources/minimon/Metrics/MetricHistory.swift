import Foundation

/// Fixed-capacity ring buffer of recent samples for one metric.
///
/// PROTOTYPE (charts): added to answer "how should history charts look";
/// see the draft PR description before building on it.
///
/// `add(_:)` is O(1): it overwrites the oldest slot and keeps a running sum
/// of the non-nil samples, so `average` never rescans the buffer.
struct MetricHistory: Equatable, Sendable {
  /// History window the charts aim to cover, in seconds.
  static let windowSeconds: Double = 60

  let capacity: Int
  private var storage: [Float?]
  /// Slot of the newest sample; `capacity - 1` before the first insert so the
  /// first sample lands in slot 0.
  private var newestIndex: Int
  private(set) var valueCount = 0
  private var sum: Double = 0

  init(capacity: Int) {
    precondition(capacity > 0, "MetricHistory capacity must be positive")
    self.capacity = capacity
    self.storage = Array(repeating: nil, count: capacity)
    self.newestIndex = capacity - 1
  }

  /// Slots needed to keep about `windowSeconds` of samples at `interval`.
  static func capacity(forInterval interval: Double, window: Double = windowSeconds) -> Int {
    guard interval > 0 else { return Int(window) }
    return max(2, Int((window / interval).rounded(.up)))
  }

  mutating func add(_ value: Float?) {
    newestIndex = (newestIndex + 1) % capacity
    if let evicted = storage[newestIndex] {
      sum -= Double(evicted)
      valueCount -= 1
    }
    if let value {
      sum += Double(value)
      valueCount += 1
    }
    storage[newestIndex] = value
  }

  /// All slots, oldest first, newest last. Always `capacity` long; slots not
  /// filled yet are `nil` at the front.
  func snapshot() -> [Float?] {
    let start = (newestIndex + 1) % capacity
    return Array(storage[start...]) + Array(storage[..<start])
  }

  var latest: Float? { storage[newestIndex] }

  /// Sum of the non-nil samples in the window.
  var total: Float { Float(sum) }

  /// Mean of the non-nil samples in the window, `nil` when there are none.
  var average: Float? {
    valueCount == 0 ? nil : Float(sum / Double(valueCount))
  }

  /// A copy with a new capacity that keeps the newest samples.
  func resized(to newCapacity: Int) -> MetricHistory {
    var copy = MetricHistory(capacity: newCapacity)
    for value in snapshot().suffix(newCapacity) {
      copy.add(value)
    }
    return copy
  }
}

/// One `MetricHistory` per metric shown in the menu bar.
struct MetricHistorySet: Equatable, Sendable {
  var cpu: MetricHistory
  var gpu: MetricHistory
  var ram: MetricHistory

  init(capacity: Int) {
    cpu = MetricHistory(capacity: capacity)
    gpu = MetricHistory(capacity: capacity)
    ram = MetricHistory(capacity: capacity)
  }

  var capacity: Int { cpu.capacity }

  mutating func record(_ snapshot: Snapshot) {
    cpu.add(Float(snapshot.cpu))
    gpu.add(Float(snapshot.gpu))
    ram.add(Float(snapshot.ram))
  }

  func resized(to capacity: Int) -> MetricHistorySet {
    var copy = self
    copy.cpu = cpu.resized(to: capacity)
    copy.gpu = gpu.resized(to: capacity)
    copy.ram = ram.resized(to: capacity)
    return copy
  }
}
