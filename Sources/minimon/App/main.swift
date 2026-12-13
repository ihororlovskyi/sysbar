import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let preferences = Preferences(
    legacyDefaults: UserDefaults(suiteName: Preferences.legacyDomain)
  )
  private var sampler: MetricsSampler!
  private var controller: StatusBarController!
  private var samplerTask: Task<Void, Error>?
  private var snapshotTask: Task<Void, Never>?
  private var cancellables: Set<AnyCancellable> = []

  func applicationDidFinishLaunching(_ notification: Notification) {
    sampler = MetricsSampler(
      cpu: CPUReader(),
      gpu: GPUReader(),
      ram: RAMReader(),
      initialInterval: preferences.refreshIntervalSeconds,
      processReader: LibprocProcessReader()
    )
    let chartVariant = ChartPrototypeVariant.fromLaunchArguments()
    controller = StatusBarController(preferences: preferences, chartVariant: chartVariant)
    controller.onChartVariantChange = { [weak self] variant in
      guard let self else { return }
      Task { await self.sampler.setProcessTracking(variant == .processes) }
    }
    let sampler = self.sampler!
    Task { await sampler.setProcessTracking(chartVariant == .processes) }

    samplerTask = Task { try await sampler.start() }
    snapshotTask = Task { [weak self] in
      guard let self else { return }
      for await snap in sampler.snapshots {
        await MainActor.run { self.controller.update(with: snap) }
        await self.refreshCharts()
      }
    }

    preferences.refreshIntervalSecondsPublisher
      .removeDuplicates()
      .sink { [weak self] interval in
        guard let self else { return }
        Task { await self.sampler.setInterval(interval) }
        self.controller.refreshIntervalChecks()
      }
      .store(in: &cancellables)
  }

  // PROTOTYPE (charts): pull histories after each snapshot. Cheap for
  // variant A (three 60-slot copies); variant B sorts the tracked processes.
  private func refreshCharts() async {
    switch controller.chartVariant {
    case .off:
      return
    case .metrics:
      let history = await sampler.historySnapshot()
      let window = Int((Double(history.capacity) * preferences.refreshIntervalSeconds).rounded())
      controller.update(history: history, windowSeconds: window)
    case .processes:
      let rows = await sampler.topProcesses(limit: StatusBarController.processRowCount)
      controller.update(processes: rows)
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    snapshotTask?.cancel()
    samplerTask?.cancel()
  }
}

MainActor.assumeIsolated {
  let app = NSApplication.shared
  let delegate = AppDelegate()
  app.delegate = delegate
  app.setActivationPolicy(.accessory)
  app.run()
}
