import XCTest
@testable import minimon

final class MetricHistoryTests: XCTestCase {
  func test_emptyHistoryIsAllNil() {
    let history = MetricHistory(capacity: 4)
    XCTAssertEqual(history.snapshot(), [nil, nil, nil, nil])
    XCTAssertNil(history.latest)
    XCTAssertNil(history.average)
    XCTAssertEqual(history.valueCount, 0)
  }

  func test_partialFillKeepsArrivalOrderWithNilPadding() {
    var history = MetricHistory(capacity: 4)
    history.add(0.1)
    history.add(0.2)
    XCTAssertEqual(history.snapshot(), [nil, nil, 0.1, 0.2])
    XCTAssertEqual(history.latest, 0.2)
  }

  func test_insertPastCapacityEvictsOldestAndKeepsOrder() {
    var history = MetricHistory(capacity: 3)
    for value: Float in [0.1, 0.2, 0.3, 0.4, 0.5] {
      history.add(value)
    }
    XCTAssertEqual(history.snapshot(), [0.3, 0.4, 0.5])
    XCTAssertEqual(history.latest, 0.5)
  }

  func test_aggregateIsCorrectAfterEviction() throws {
    var history = MetricHistory(capacity: 3)
    for value: Float in [1.0, 0.0, 0.5, 0.25] {
      history.add(value)
    }
    // Window is [0.0, 0.5, 0.25]; the evicted 1.0 must leave the sum.
    XCTAssertEqual(history.total, 0.75, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(history.average), 0.25, accuracy: 1e-6)
  }

  func test_nilSamplesAreGapsNotZeros() throws {
    var history = MetricHistory(capacity: 3)
    history.add(0.6)
    history.add(nil)
    history.add(0.2)
    XCTAssertEqual(history.snapshot(), [0.6, nil, 0.2])
    XCTAssertEqual(history.valueCount, 2)
    XCTAssertEqual(try XCTUnwrap(history.average), 0.4, accuracy: 1e-6)

    history.add(nil)
    history.add(nil)
    history.add(nil)
    XCTAssertEqual(history.valueCount, 0)
    XCTAssertNil(history.average)
    XCTAssertEqual(history.total, 0, accuracy: 1e-6)
  }

  func test_resizeKeepsNewestSamples() {
    var history = MetricHistory(capacity: 4)
    for value: Float in [0.1, 0.2, 0.3, 0.4] {
      history.add(value)
    }
    XCTAssertEqual(history.resized(to: 2).snapshot(), [0.3, 0.4])
    XCTAssertEqual(history.resized(to: 6).snapshot(), [nil, nil, 0.1, 0.2, 0.3, 0.4])
  }

  func test_capacityCoversAboutOneMinutePerInterval() {
    XCTAssertEqual(MetricHistory.capacity(forInterval: 0.5), 120)
    XCTAssertEqual(MetricHistory.capacity(forInterval: 1), 60)
    XCTAssertEqual(MetricHistory.capacity(forInterval: 2), 30)
    XCTAssertEqual(MetricHistory.capacity(forInterval: 5), 12)
  }

  func test_historySetRecordsEachMetric() {
    var set = MetricHistorySet(capacity: 2)
    set.record(Snapshot(cpu: 0.25, gpu: 0.5, ram: 0.75))
    set.record(Snapshot(cpu: 1, gpu: 0, ram: 0.5))
    XCTAssertEqual(set.cpu.snapshot(), [0.25, 1])
    XCTAssertEqual(set.gpu.snapshot(), [0.5, 0])
    XCTAssertEqual(set.ram.snapshot(), [0.75, 0.5])
  }
}
