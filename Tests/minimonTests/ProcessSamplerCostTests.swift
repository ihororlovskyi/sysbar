import Darwin
import XCTest
@testable import minimon

/// PROTOTYPE (charts, variant B): measures what one per-process reading costs
/// on this Mac. Opt-in, it reads the live host:
/// `TEST_RUNNER_MINIMON_PROTOTYPE_MEASURE=1 xcodebuild test ...`.
/// Results go to the test log as lines starting with `PROTOTYPE-MEASURE`.
final class ProcessSamplerCostTests: XCTestCase {
  private static let iterations = 50

  override func setUpWithError() throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["MINIMON_PROTOTYPE_MEASURE"] == "1",
      "live-host measurement; set TEST_RUNNER_MINIMON_PROTOTYPE_MEASURE=1"
    )
  }

  func test_libprocReaderCost() {
    let reader = LibprocProcessReader()
    let total = proc_listallpids(nil, 0)
    var readable = 0
    let (wall, cpu) = Self.measure {
      readable = reader.read().count
    }
    Self.report("libproc proc_pid_rusage", wall: wall, cpu: cpu, extra: "pids=\(total) readable=\(readable)")
  }

  func test_psSubprocessCostForComparison() {
    // The approach Vitals takes: spawn /bin/ps every tick and parse its text.
    var lines = 0
    let (wall, cpu) = Self.measure {
      let process = Process()
      let pipe = Pipe()
      process.executableURL = URL(fileURLWithPath: "/bin/ps")
      process.arguments = ["-e", "-c", "-o", "pid,cputime,utime,rss,comm"]
      process.standardOutput = pipe
      try? process.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      lines = String(decoding: data, as: UTF8.self).split(separator: "\n").count - 1
    }
    // Child CPU (ps itself) is not in RUSAGE_SELF; report it separately.
    var children = rusage()
    getrusage(RUSAGE_CHILDREN, &children)
    let childCPU = Self.seconds(children.ru_utime) + Self.seconds(children.ru_stime)
    Self.report(
      "/bin/ps subprocess", wall: wall, cpu: cpu,
      extra: "rows=\(lines) child_cpu_ms_per_call=\(String(format: "%.2f", childCPU * 1000 / Double(Self.iterations + 1)))"
    )
  }

  private static func measure(_ body: () -> Void) -> (wall: Double, cpu: Double) {
    body() // warm-up
    let cpuStart = selfCPU()
    let wallStart = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<iterations { body() }
    let wall = Double(DispatchTime.now().uptimeNanoseconds - wallStart) / 1e9
    return (wall / Double(iterations), (selfCPU() - cpuStart) / Double(iterations))
  }

  private static func selfCPU() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return seconds(usage.ru_utime) + seconds(usage.ru_stime)
  }

  private static func seconds(_ time: timeval) -> Double {
    Double(time.tv_sec) + Double(time.tv_usec) / 1e6
  }

  private static func report(_ name: String, wall: Double, cpu: Double, extra: String) {
    print(String(
      format: "PROTOTYPE-MEASURE %@: wall_ms_per_call=%.2f self_cpu_ms_per_call=%.2f %@",
      name, wall * 1000, cpu * 1000, extra
    ))
  }
}
