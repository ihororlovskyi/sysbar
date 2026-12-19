import XCTest
@testable import minimon

// Scalar fixtures for tests that do not exercise category accounting.
extension Snapshot {
  init(cpu: Double?, gpu: Double?, ram: Double, memory: MemorySample = MemorySample()) {
    let usage = cpu.flatMap { $0.isFinite ? CPUUsage(total: $0, system: 0) : nil }
    self.init(cpuUsage: usage, gpu: gpu, ram: ram, memory: memory)
  }
}

final class SnapshotTests: XCTestCase {
  func test_zeroSnapshotHasAllZeroValues() {
    let s = Snapshot.zero
    XCTAssertEqual(s.cpu, 0.0)
    XCTAssertEqual(s.gpu, 0.0)
    XCTAssertEqual(s.ram, 0.0)
  }

  func test_snapshotClampsValuesToZeroOneRange() {
    let s = Snapshot(cpu: -0.1, gpu: 1.5, ram: 0.5)
    XCTAssertEqual(s.cpu, 0.0)
    XCTAssertEqual(s.gpu, 1.0)
    XCTAssertEqual(s.ram, 0.5)
  }
}
