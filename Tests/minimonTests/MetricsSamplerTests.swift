import XCTest
@testable import minimon

final class MetricsSamplerTests: XCTestCase {
  func test_emitsSnapshotsAtConfiguredInterval() async throws {
    let cpu = ScriptedReader(values: [0.10, 0.20, 0.30])
    let gpu = MockGPUReader(samples: { 0.50 })
    let ram = ScriptedReader(values: [0.60, 0.60, 0.60])
    let sampler = MetricsSampler(cpu: cpu, gpu: gpu, ram: ram, initialInterval: 1)

    let task = Task { try await sampler.start() }

    var received: [Snapshot] = []
    for await snap in sampler.snapshots.prefix(2) {
      received.append(snap)
    }
    task.cancel()

    XCTAssertEqual(received.count, 2)
    XCTAssertEqual(received[0].cpu, 0.10, accuracy: 0.0001)
    XCTAssertEqual(received[0].gpu, 0.50, accuracy: 0.0001)
    XCTAssertEqual(received[0].ram, 0.60, accuracy: 0.0001)
  }

  func test_setIntervalReschedulesQuickly() async throws {
    let cpu = MockReader(value: 0.0)
    let gpu = MockGPUReader(samples: { 0.0 })
    let ram = MockReader(value: 0.0)
    let sampler = MetricsSampler(cpu: cpu, gpu: gpu, ram: ram, initialInterval: 2)
    let task = Task { try await sampler.start() }

    var iter = sampler.snapshots.makeAsyncIterator()
    _ = await iter.next() // first snapshot fires immediately on start; consume it.

    // Sampler is now sleeping for 2 s. Reduce to 1 s; next snapshot must arrive within ~1.5 s.
    let start = Date()
    await sampler.setInterval(1)
    _ = await iter.next()
    let elapsed = Date().timeIntervalSince(start)

    task.cancel()
    XCTAssertLessThan(elapsed, 1.5)
  }

  func test_recordsHistoryOfPublishedSnapshots() async throws {
    let cpu = ScriptedReader(values: [0.10, 0.20, 0.30])
    let gpu = MockGPUReader(samples: { 0.50 })
    let ram = ScriptedReader(values: [0.60, 0.70, 0.80])
    let sampler = MetricsSampler(cpu: cpu, gpu: gpu, ram: ram, initialInterval: 0.5)
    let task = Task { try await sampler.start() }

    for await _ in sampler.snapshots.prefix(3) {}
    task.cancel()
    await sampler.stop()

    let history = await sampler.historySnapshot()
    XCTAssertEqual(history.capacity, 120)
    XCTAssertEqual(Array(history.cpu.snapshot().suffix(3)), [0.10, 0.20, 0.30])
    XCTAssertEqual(Array(history.ram.snapshot().suffix(3)), [0.60, 0.70, 0.80])
    XCTAssertEqual(history.gpu.valueCount, 3)
  }

  func test_setIntervalResizesHistoryToKeepAMinute() async {
    let sampler = MetricsSampler(
      cpu: MockReader(value: 0), gpu: MockGPUReader(samples: { 0 }), ram: MockReader(value: 0),
      initialInterval: 1
    )
    var capacity = await sampler.historySnapshot().capacity
    XCTAssertEqual(capacity, 60)
    await sampler.setInterval(5)
    capacity = await sampler.historySnapshot().capacity
    XCTAssertEqual(capacity, 12)
  }

  func test_processTrackingIsOffUntilEnabled() async throws {
    let reader = CountingProcessReader()
    let sampler = MetricsSampler(
      cpu: MockReader(value: 0), gpu: MockGPUReader(samples: { 0 }), ram: MockReader(value: 0),
      initialInterval: 0.5, processReader: reader
    )
    let task = Task { try await sampler.start() }
    var iterator = sampler.snapshots.makeAsyncIterator()
    _ = await iterator.next()
    XCTAssertEqual(reader.reads, 0)

    await sampler.setProcessTracking(true)
    // Two reads are needed for a delta; the third snapshot is yielded only
    // after the reads that follow the first two.
    _ = await iterator.next()
    _ = await iterator.next()
    _ = await iterator.next()
    task.cancel()
    await sampler.stop()

    XCTAssertGreaterThanOrEqual(reader.reads, 2)
    let rows = await sampler.topProcesses(limit: 5)
    XCTAssertEqual(rows.first?.name, "busy")
  }
}

/// Reports one process that burns 0.5 s of CPU per read.
final class CountingProcessReader: ProcessCPUReading, @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0
  var reads: Int { lock.withLock { count } }
  func read() -> [ProcessCPUTime] {
    let n = lock.withLock { () -> Int in
      count += 1
      return count
    }
    return [ProcessCPUTime(pid: 42, name: "busy", cpuNanoseconds: UInt64(n) * 500_000_000)]
  }
}

// Test doubles.

final class ScriptedReader: CPUReading, RAMReading {
  private var values: [Double]
  init(values: [Double]) { self.values = values }
  func sample() -> Double {
    guard !values.isEmpty else { return 0.0 }
    return values.removeFirst()
  }
}

final class MockReader: CPUReading, RAMReading {
  let value: Double
  init(value: Double) { self.value = value }
  func sample() -> Double { value }
}
