import Foundation

actor MetricsSampler {
  static let minimumIntervalSeconds: Double = 0.5

  private let cpu: any CPUReading
  private let gpu: any GPUReading
  private let ram: any RAMReading
  private var intervalSeconds: Double
  private let continuation: AsyncStream<Snapshot>.Continuation
  private var sleepTask: Task<Void, Never>?
  private var running = false
  // PROTOTYPE (charts): history kept for the dropdown charts.
  private var history: MetricHistorySet
  private let processReader: (any ProcessCPUReading)?
  private let clock: @Sendable () -> UInt64
  private var processHistory: ProcessHistory
  private var processTrackingEnabled = false

  /// Stream of snapshots. Single-subscriber.
  nonisolated let snapshots: AsyncStream<Snapshot>

  init(
    cpu: any CPUReading,
    gpu: any GPUReading,
    ram: any RAMReading,
    initialInterval: Double,
    processReader: (any ProcessCPUReading)? = nil,
    clock: @escaping @Sendable () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }
  ) {
    self.cpu = cpu
    self.gpu = gpu
    self.ram = ram
    self.intervalSeconds = max(Self.minimumIntervalSeconds, initialInterval)
    let capacity = MetricHistory.capacity(forInterval: self.intervalSeconds)
    self.history = MetricHistorySet(capacity: capacity)
    self.processReader = processReader
    self.clock = clock
    self.processHistory = ProcessHistory(capacity: capacity)
    let (stream, cont) = AsyncStream<Snapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
    self.snapshots = stream
    self.continuation = cont
  }

  func start() async throws {
    running = true
    while running {
      let snap = Snapshot(cpu: cpu.sample(), gpu: gpu.sample(), ram: ram.sample())
      continuation.yield(snap)
      history.record(snap)
      recordProcesses()
      await sleepWithCancellation(seconds: intervalSeconds)
    }
  }

  func setInterval(_ seconds: Double) {
    intervalSeconds = max(Self.minimumIntervalSeconds, seconds)
    let capacity = MetricHistory.capacity(forInterval: intervalSeconds)
    if capacity != history.capacity {
      history = history.resized(to: capacity)
      processHistory.resize(to: capacity)
    }
    sleepTask?.cancel()
  }

  /// Copy of the per-metric history, oldest sample first.
  func historySnapshot() -> MetricHistorySet {
    history
  }

  /// Turns per-process sampling on or off. Off drops the collected histories,
  /// so the sampler costs nothing extra while variant B is not shown.
  func setProcessTracking(_ enabled: Bool) {
    processTrackingEnabled = enabled && processReader != nil
    if !processTrackingEnabled {
      processHistory.reset()
    }
  }

  func topProcesses(limit: Int) -> [ProcessRow] {
    processHistory.top(limit)
  }

  private func recordProcesses() {
    guard processTrackingEnabled, let processReader else { return }
    processHistory.record(processReader.read(), at: clock())
  }

  func stop() {
    running = false
    sleepTask?.cancel()
    continuation.finish()
  }

  private func sleepWithCancellation(seconds: Double) async {
    let nanos = UInt64(max(Self.minimumIntervalSeconds, seconds) * 1_000_000_000)
    let t = Task<Void, Never> {
      try? await Task.sleep(nanoseconds: nanos)
    }
    sleepTask = t
    _ = await t.value
    sleepTask = nil
  }
}
