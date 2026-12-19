import XCTest
@testable import minimon

final class CPUReaderTests: XCTestCase {
  func test_firstSampleReturnsNil() {
    var ticks: [CPUTicks] = [CPUTicks(user: 100, system: 50, idle: 850, nice: 0)]
    let reader = CPUReader(provider: { ticks.removeFirst() })
    XCTAssertNil(reader.sample())
  }

  func test_allBusyTicksMeansFullLoad() throws {
    var queue: [CPUTicks] = [
      CPUTicks(user: 0, system: 0, idle: 0, nice: 0),
      CPUTicks(user: 100, system: 0, idle: 0, nice: 0),
    ]
    let reader = CPUReader(provider: { queue.removeFirst() })
    _ = reader.sample() // primes baseline
    XCTAssertEqual(try XCTUnwrap(reader.sample()).total, 1.0, accuracy: 0.0001)
  }

  func test_allIdleTicksMeansZeroLoad() throws {
    var queue: [CPUTicks] = [
      CPUTicks(user: 0, system: 0, idle: 0, nice: 0),
      CPUTicks(user: 0, system: 0, idle: 100, nice: 0),
    ]
    let reader = CPUReader(provider: { queue.removeFirst() })
    _ = reader.sample()
    XCTAssertEqual(try XCTUnwrap(reader.sample()).total, 0.0, accuracy: 0.0001)
  }

  func test_mixedTicksProducesExpectedRatio() throws {
    var queue: [CPUTicks] = [
      CPUTicks(user: 0, system: 0, idle: 0, nice: 0),
      CPUTicks(user: 30, system: 10, idle: 60, nice: 0),
    ]
    let reader = CPUReader(provider: { queue.removeFirst() })
    _ = reader.sample()
    XCTAssertEqual(try XCTUnwrap(reader.sample()).total, 0.40, accuracy: 0.0001)
  }

  func testUserIncludesNiceAndSystemIsCountedOnce() throws {
    var ticks = [
      CPUTicks(user: 80, system: 15, idle: 36, nice: 5),
      CPUTicks(user: 105, system: 25, idle: 96, nice: 10),
    ]
    let reader = CPUReader { ticks.removeFirst() }
    XCTAssertNil(reader.sample())
    let usage = try XCTUnwrap(reader.sample())
    XCTAssertEqual(usage.total, 0.40, accuracy: 0.0001)
    XCTAssertEqual(usage.system, 0.10, accuracy: 0.0001)
    XCTAssertEqual(usage.user, 0.30, accuracy: 0.0001)
    XCTAssertEqual(usage.breakdown, "User 30%, System 10%")
  }

  func testFailureAndCounterResetRequireNewBaseline() {
    let low = CPUTicks(user: 2, system: 0, idle: 2, nice: 0)
    let high = CPUTicks(user: 3, system: 0, idle: 5, nice: 0)
    var queue: [CPUTicks?] = [high, low, high, nil, low, high]
    let reader = CPUReader { queue.removeFirst() }
    XCTAssertNil(reader.sample())
    XCTAssertNil(reader.sample())
    XCTAssertEqual(reader.sample()?.total, 0.25)
    XCTAssertNil(reader.sample())
    XCTAssertNil(reader.sample())
    XCTAssertEqual(reader.sample()?.total, 0.25)
  }

  func test_zeroDeltaReturnsNil() {
    let same = CPUTicks(user: 5, system: 5, idle: 5, nice: 5)
    var queue = [same, same]
    let reader = CPUReader(provider: { queue.removeFirst() })
    _ = reader.sample()
    XCTAssertNil(reader.sample())
  }
}
