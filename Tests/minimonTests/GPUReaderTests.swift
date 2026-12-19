import XCTest
@testable import minimon

final class GPUReaderTests: XCTestCase {
  func testAbsentAndInvalidCountersAreNotIdle() {
    let key = "Device Utilization %"
    XCTAssertNil(GPUReader.utilization(in: [:]))
    for invalid: Any in [true, "50", -1, 101, Double.nan] {
      XCTAssertNil(GPUReader.utilization(in: [key: invalid]))
    }
    XCTAssertEqual(GPUReader.utilization(in: [key: 0]), 0)
    XCTAssertEqual(GPUReader.utilization(in: [key: 70]), 0.7)
  }

  func test_mockReturnsScriptedValues() {
    var queue: [Double] = [0.0, 0.25, 0.75]
    let mock = MockGPUReader(samples: { queue.removeFirst() })
    XCTAssertEqual(mock.sample(), 0.0)
    XCTAssertEqual(mock.sample(), 0.25)
    XCTAssertEqual(mock.sample(), 0.75)
  }
}
