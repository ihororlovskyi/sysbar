import XCTest
@testable import minimon

final class ProcessHistoryTests: XCTestCase {
  private let second: UInt64 = 1_000_000_000

  private func sample(_ pid: Int32, _ name: String, cpuSeconds: Double) -> ProcessCPUTime {
    ProcessCPUTime(pid: pid, name: name, cpuNanoseconds: UInt64(cpuSeconds * 1e9))
  }

  func test_firstReadingHasNoDeltaSoNoRows() {
    var history = ProcessHistory(capacity: 4)
    history.record([sample(1, "a", cpuSeconds: 10)], at: 0)
    XCTAssertEqual(history.trackedCount, 1)
    XCTAssertEqual(history.top(5), [])
  }

  func test_loadIsCPUTimeDeltaOverWallTime() throws {
    var history = ProcessHistory(capacity: 4)
    history.record([sample(1, "a", cpuSeconds: 10)], at: 0)
    history.record([sample(1, "a", cpuSeconds: 10.5)], at: second)
    history.record([sample(1, "a", cpuSeconds: 13.5)], at: 3 * second)

    let row = try XCTUnwrap(history.top(1).first)
    XCTAssertEqual(row.name, "a")
    XCTAssertEqual(row.values.count, 4)
    XCTAssertNil(row.values[0])
    XCTAssertNil(row.values[1])
    XCTAssertEqual(try XCTUnwrap(row.values[2]), 0.5, accuracy: 1e-6)
    // 3 s of CPU in 2 s of wall time: 1.5 cores.
    XCTAssertEqual(try XCTUnwrap(row.latest), 1.5, accuracy: 1e-6)
  }

  func test_topSortsByLoadOverWindowThenPid() {
    var history = ProcessHistory(capacity: 4)
    history.record([
      sample(3, "low", cpuSeconds: 0),
      sample(2, "high", cpuSeconds: 0),
      sample(5, "tieA", cpuSeconds: 0),
      sample(4, "tieB", cpuSeconds: 0),
    ], at: 0)
    history.record([
      sample(3, "low", cpuSeconds: 0.1),
      sample(2, "high", cpuSeconds: 0.9),
      sample(5, "tieA", cpuSeconds: 0.3),
      sample(4, "tieB", cpuSeconds: 0.3),
    ], at: second)

    XCTAssertEqual(history.top(3).map(\.name), ["high", "tieB", "tieA"])
    XCTAssertEqual(history.top(10).count, 4)
  }

  func test_vanishedProcessIsDropped() {
    var history = ProcessHistory(capacity: 4)
    history.record([sample(1, "a", cpuSeconds: 0), sample(2, "b", cpuSeconds: 0)], at: 0)
    history.record([sample(1, "a", cpuSeconds: 1), sample(2, "b", cpuSeconds: 1)], at: second)
    history.record([sample(1, "a", cpuSeconds: 2)], at: 2 * second)
    XCTAssertEqual(history.top(5).map(\.pid), [1])
    XCTAssertEqual(history.trackedCount, 1)
  }

  func test_pidReusedByAnotherProcessStartsFresh() {
    var history = ProcessHistory(capacity: 4)
    history.record([sample(7, "old", cpuSeconds: 50)], at: 0)
    history.record([sample(7, "old", cpuSeconds: 51)], at: second)
    // Same pid, new name, lower CPU time: must not produce a bogus delta.
    history.record([sample(7, "new", cpuSeconds: 0.2)], at: 2 * second)
    XCTAssertEqual(history.top(5), [])
    history.record([sample(7, "new", cpuSeconds: 0.4)], at: 3 * second)
    XCTAssertEqual(history.top(5).first?.name, "new")
    XCTAssertEqual(history.top(5).first?.values.compactMap { $0 }.count, 1)
  }

  func test_resetForgetsEverything() {
    var history = ProcessHistory(capacity: 4)
    history.record([sample(1, "a", cpuSeconds: 0)], at: 0)
    history.record([sample(1, "a", cpuSeconds: 1)], at: second)
    history.reset()
    XCTAssertEqual(history.trackedCount, 0)
    history.record([sample(1, "a", cpuSeconds: 5)], at: 10 * second)
    XCTAssertEqual(history.top(5), [])
  }

  func test_sharedPeakScaleIsAtLeastOneCoreAndRoundsUpToWholeCores() {
    let quiet = ProcessRow(pid: 1, name: "a", values: [0.1, 0.4])
    let busy = ProcessRow(pid: 2, name: "b", values: [nil, 2.3])
    XCTAssertEqual(ProcessChartScale.sharedPeak.maxValue(for: []), 1)
    XCTAssertEqual(ProcessChartScale.sharedPeak.maxValue(for: [quiet]), 1)
    XCTAssertEqual(ProcessChartScale.sharedPeak.maxValue(for: [quiet, busy]), 3)
    XCTAssertEqual(ProcessChartScale.oneCore.maxValue(for: [quiet, busy]), 1)
  }
}
