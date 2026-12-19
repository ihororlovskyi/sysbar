import AppKit
import Combine

@MainActor
final class StatusBarController: NSObject {
  static let repositoryURL = URL(string: "https://github.com/ihororlovskyi/minimon")!

  private let statusItem: NSStatusItem
  private let view: StatusBarView
  let menu: NSMenu
  private let cpuItem = NSMenuItem(title: "CPU", action: nil, keyEquivalent: "")
  private let gpuItem = NSMenuItem(title: "GPU", action: nil, keyEquivalent: "")
  private let ramItem = NSMenuItem(title: "RAM", action: nil, keyEquivalent: "")
  private let halfSecondItem = NSMenuItem(title: "0.5 sec", action: nil, keyEquivalent: "")
  private let oneSecondItem = NSMenuItem(title: "1 sec", action: nil, keyEquivalent: "")
  private let twoSecondsItem = NSMenuItem(title: "2 sec", action: nil, keyEquivalent: "")
  private let fiveSecondsItem = NSMenuItem(title: "5 sec", action: nil, keyEquivalent: "")
  private let loginItemMenuItem = NSMenuItem(title: "Launch at Login", action: nil, keyEquivalent: "")
  private let loginItem = LoginItem()
  private let about = NSMenuItem(title: "About Minimon", action: #selector(showAbout), keyEquivalent: "")
  let versionLabel = AboutVersionLabel(labelWithString: "")
  let cpuReading = MetricReadingView(.cpu)
  let gpuReading = MetricReadingView(.gpu)
  let ramReading = MetricReadingView(.ram)
  private var metricRows: [(NSMenuItem, MetricReadingView)] {
    [(cpuItem, cpuReading), (gpuItem, gpuReading), (ramItem, ramReading)]
  }
  private let historyView = LoadHistoryView()
  private let preferences: Preferences

  private let dockMenu = NSMenu(title: "Dock Icon")
  private let showInDock = NSMenuItem(title: "Show in Dock", action: #selector(toggleDock), keyEquivalent: "")
  private let displayDock: @MainActor (DockReading?) -> Void
  private var latestSnapshot: Snapshot?
  private var selectedDockMetric: Preferences.Metric?

  init(preferences: Preferences, displayDock: @escaping @MainActor (DockReading?) -> Void = { DockMetricView.display($0) }) {
    self.displayDock = displayDock
    self.preferences = preferences
    let initialWidth = StatusBarView.width(for: preferences.metricVisibility)
    self.statusItem = NSStatusBar.system.statusItem(withLength: initialWidth)
    self.view = StatusBarView(frame: NSRect(x: 0, y: 0, width: initialWidth, height: NSStatusBar.system.thickness))
    self.menu = NSMenu(title: "Minimon")
    super.init()

    statusItem.button?.addSubview(view)
    view.frame = statusItem.button?.bounds ?? view.frame
    view.autoresizingMask = [.width, .height]
    view.update(visibility: preferences.metricVisibility)

    buildMenu()
    refreshDock()
    statusItem.menu = menu
    menu.delegate = self
    refreshIntervalChecks()
    refreshVisibilityChecks()
    refreshLoginItemState()
  }

  func update(with snapshot: Snapshot) {
    historyView.update(snapshot)
    latestSnapshot = snapshot
    if let metric = selectedDockMetric {
      displayDock(DockReading(metric: metric, snapshot: snapshot, slots: historyView.history.slots))
    }
    view.update(with: snapshot)
    updateStatusAccessibility()
    let slots = historyView.history.slots
    cpuReading.update(value: snapshot.cpu.map(percent) ?? "Unavailable", slots: slots)
    gpuReading.update(value: snapshot.gpu.map(percent) ?? "Unavailable", slots: slots)
    ramReading.update(value: snapshot.ram.map(percent) ?? "Unavailable", slots: slots, pressure: snapshot.memory.pressure)
    for (item, reading) in metricRows {
      let split = reading === cpuReading ? snapshot.cpuUsage.map { " (\($0.breakdown))" } ?? "" : ""
      let pressure = reading === ramReading ? " used, memory pressure \(snapshot.memory.pressure?.label ?? "Unavailable")" : ""
      item.setAccessibilityLabel("\(item.title): \(reading.value)\(split)\(pressure), show in menu bar")
    }
  }

  private func updateStatusAccessibility() {
    guard let snapshot = latestSnapshot else { return }
    let visible = preferences.metricVisibility
    var labels = ["Minimon"]
    if visible.cpu { labels.append("CPU \(snapshot.cpu.map(percent) ?? "Unavailable")") }
    if visible.gpu { labels.append("GPU \(snapshot.gpu.map(percent) ?? "Unavailable")") }
    if visible.ram {
      labels.append("RAM \(snapshot.ram.map(percent) ?? "Unavailable") used, memory pressure \(snapshot.memory.pressure?.label ?? "Unavailable")")
    }
    statusItem.button?.setAccessibilityLabel(labels.joined(separator: ", "))
  }

  func refreshIntervalChecks() {
    let current = preferences.refreshIntervalSeconds
    halfSecondItem.state = current == 0.5 ? .on : .off
    oneSecondItem.state = current == 1 ? .on : .off
    twoSecondsItem.state = current == 2 ? .on : .off
    fiveSecondsItem.state = current == 5 ? .on : .off
  }

  func refreshVisibilityChecks() {
    let visibility = preferences.metricVisibility
    cpuItem.state = visibility.cpu ? .on : .off
    gpuItem.state = visibility.gpu ? .on : .off
    ramItem.state = visibility.ram ? .on : .off
    view.update(visibility: visibility)
    updateStatusAccessibility()
    let width = StatusBarView.width(for: visibility)
    statusItem.length = width
    view.frame = statusItem.button?.bounds ?? NSRect(x: 0, y: 0, width: width, height: NSStatusBar.system.thickness)
  }

  func refreshLoginItemState() {
    switch loginItem.state {
    case .enabled:
      loginItemMenuItem.title = "Launch at Login"
      loginItemMenuItem.state = .on
      loginItemMenuItem.isEnabled = true
    case .disabled:
      loginItemMenuItem.title = "Launch at Login"
      loginItemMenuItem.state = .off
      loginItemMenuItem.isEnabled = true
    case .requiresApproval:
      loginItemMenuItem.title = "Launch at Login — Approval Required"
      loginItemMenuItem.state = .mixed
      loginItemMenuItem.isEnabled = true
    case .unavailable:
      loginItemMenuItem.title = "Launch at Login"
      loginItemMenuItem.state = .off
      loginItemMenuItem.isEnabled = false
    }
  }

  private func buildMenu() {
    cpuItem.target = self
    cpuItem.action = #selector(toggleCPU)
    gpuItem.target = self
    gpuItem.action = #selector(toggleGPU)
    ramItem.target = self
    ramItem.action = #selector(toggleRAM)

    for (item, _) in metricRows {
      item.toolTip = "Show \(item.title) in the menu bar"
      item.setAccessibilityLabel("\(item.title): Unavailable, show in menu bar")
      menu.addItem(item)
    }
    let history = NSMenuItem()
    history.view = historyView
    menu.addItem(history)
    menu.addItem(.separator())

    let intervalParent = NSMenuItem(title: "Interval", action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: "Interval")
    halfSecondItem.target = self
    halfSecondItem.action = #selector(selectHalfSecond)
    oneSecondItem.target = self
    oneSecondItem.action = #selector(selectOneSecond)
    twoSecondsItem.target = self
    twoSecondsItem.action = #selector(selectTwoSeconds)
    fiveSecondsItem.target = self
    fiveSecondsItem.action = #selector(selectFiveSeconds)
    submenu.addItem(halfSecondItem)
    submenu.addItem(oneSecondItem)
    submenu.addItem(twoSecondsItem)
    submenu.addItem(fiveSecondsItem)
    intervalParent.submenu = submenu
    menu.addItem(intervalParent)

    let dockItem = NSMenuItem(title: dockMenu.title, action: nil, keyEquivalent: "")
    dockItem.submenu = dockMenu
    showInDock.target = self
    dockMenu.addItem(showInDock)
    dockMenu.addItem(.separator())
    for metric in Preferences.Metric.allCases {
      let item = NSMenuItem(title: metric.rawValue.uppercased(), action: #selector(selectDockMetric), keyEquivalent: "")
      item.target = self
      item.representedObject = metric
      dockMenu.addItem(item)
    }
    menu.addItem(dockItem)

    loginItemMenuItem.target = self
    loginItemMenuItem.action = #selector(toggleLaunchAtLogin)
    menu.addItem(loginItemMenuItem)

    if let version = Self.appVersion(in: .main) {
      versionLabel.stringValue = Self.displayVersion(version)
      versionLabel.font = menu.font ?? .menuFont(ofSize: 0)
      versionLabel.textColor = .tertiaryLabelColor
      versionLabel.setAccessibilityElement(false)
      versionLabel.sizeToFit()
      about.setAccessibilityLabel("About Minimon, version \(version)")
    }
    about.target = self
    menu.addItem(about)

    menu.addItem(.separator())
    let quit = NSMenuItem(title: "Quit Minimon", action: #selector(quitApp), keyEquivalent: "q")
    quit.target = self
    menu.addItem(quit)
  }

  @objc private func showAbout() {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: Self.aboutOptions())
  }

  static func aboutOptions(bundle: Bundle = .main, locale: Locale = .current) -> [NSApplication.AboutPanelOptionKey: Any] {
    let info = bundle.infoDictionary ?? [:]
    let line = AboutInfo.dateLine(info: info, locale: locale)
    return [
      .applicationName: "Minimon",
      .applicationVersion: appVersion(in: bundle).map(displayVersion) ?? "",
      // Omitting this key lets AppKit append CFBundleVersion in parentheses.
      .version: "",
      .credits: AboutInfo.credits(dateLine: line, repositoryURL: repositoryURL),
    ]
  }

  static func displayVersion(_ version: String) -> String {
    "v" + version.drop(while: { $0 == "v" || $0 == "V" })
  }

  private static func appVersion(in bundle: Bundle) -> String? {
    let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    guard let text = version?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
    return text
  }

  @objc private func toggleCPU() { toggle(.cpu, item: cpuItem) }
  @objc private func toggleGPU() { toggle(.gpu, item: gpuItem) }
  @objc private func toggleRAM() { toggle(.ram, item: ramItem) }

  private func toggle(_ metric: Preferences.Metric, item: NSMenuItem) {
    let nextVisible = item.state != .on
    if preferences.setMetricVisible(metric, nextVisible) {
      refreshVisibilityChecks()
    } else {
      NSSound.beep()
    }
  }

  @objc private func selectHalfSecond() {
    preferences.refreshIntervalSeconds = 0.5
    refreshIntervalChecks()
  }

  @objc private func selectOneSecond() {
    preferences.refreshIntervalSeconds = 1
    refreshIntervalChecks()
  }

  @objc private func selectTwoSeconds() {
    preferences.refreshIntervalSeconds = 2
    refreshIntervalChecks()
  }

  @objc private func selectFiveSeconds() {
    preferences.refreshIntervalSeconds = 5
    refreshIntervalChecks()
  }

  private func refreshDock() {
    let metric = preferences.dockMetric
    selectedDockMetric = preferences.showInDock ? metric : nil
    showInDock.state = preferences.showInDock ? .on : .off
    for item in dockMenu.items {
      guard let choice = item.representedObject as? Preferences.Metric else { continue }
      item.state = choice == metric ? .on : .off
    }
    displayDock(selectedDockMetric.map { DockReading(metric: $0, snapshot: latestSnapshot, slots: historyView.history.slots) })
  }

  @objc private func toggleDock() {
    preferences.showInDock.toggle()
    refreshDock()
  }

  @objc private func selectDockMetric(_ sender: NSMenuItem) {
    guard let metric = sender.representedObject as? Preferences.Metric else { return }
    preferences.dockMetric = metric
    refreshDock()
  }

  @objc private func toggleLaunchAtLogin() {
    // Already registered but unapproved: re-registering does nothing useful,
    // the user has to approve it in System Settings.
    if loginItem.state == .requiresApproval {
      loginItem.openSystemSettings()
      return
    }

    do {
      try loginItem.setEnabled(loginItem.state != .enabled)
    } catch {
      presentLoginItemError(error)
    }
    refreshLoginItemState()
  }

  private func presentLoginItemError(_ error: Error) {
    let alert = NSAlert()
    alert.messageText = "Could not change the login item"
    alert.informativeText = """
      \(error.localizedDescription)

      Registration usually fails when the app runs from outside /Applications. \
      Move minimon.app to /Applications and try again.
      """
    alert.alertStyle = .warning
    alert.runModal()
  }

  @objc private func quitApp() {
    NSApp.terminate(nil)
  }

  private func percent(_ value: Double) -> String {
    "\(Int((value * 100).rounded()))%"
  }
}

extension StatusBarController: NSMenuDelegate {
  func menuWillOpen(_ menu: NSMenu) {
    refreshLoginItemState()
    // AppKit lays out the popup after menuWillOpen. Use the native item's
    // public screen frame once tracking starts, leaving its event handling intact.
    RunLoop.main.perform(inModes: [.eventTracking]) { [weak self] in
      MainActor.assumeIsolated { self?.positionMenuReadings() }
    }
  }

  private func positionMenuReadings() {
    guard let window = historyView.window,
          let content = window.contentView else { return }
    // Use the footer's horizontal bounds so all three time axes share the
    // same origin even when AppKit insets custom views between native rows.
    let footer = historyView.convert(historyView.bounds, to: content)
    for (item, reading) in metricRows {
      let frame = content.convert(window.convertFromScreen(item.accessibilityFrame()), from: nil)
      guard frame.intersects(content.bounds) else { continue }
      reading.frame = NSRect(x: footer.minX, y: frame.minY, width: footer.width, height: frame.height)
      reading.highlighted = item.isHighlighted
      content.addSubview(reading)
    }
    guard !versionLabel.stringValue.isEmpty else { return }
    let row = content.convert(window.convertFromScreen(about.accessibilityFrame()), from: nil)
    guard row.intersects(content.bounds) else { return }
    // Match the trailing shortcut inset, including the label's text padding.
    versionLabel.setFrameOrigin(NSPoint(x: row.maxX - 11 - versionLabel.frame.width,
                                        y: floor(row.midY - versionLabel.frame.height / 2)))
    versionLabel.textColor = about.isHighlighted ? .selectedMenuItemTextColor : .tertiaryLabelColor
    content.addSubview(versionLabel)
  }

  func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
    for (row, reading) in metricRows { reading.highlighted = row === item }
    versionLabel.textColor = item === about ? .selectedMenuItemTextColor : .tertiaryLabelColor
  }

  func menuDidClose(_ menu: NSMenu) {
    for (_, reading) in metricRows { reading.removeFromSuperview() }
    versionLabel.removeFromSuperview()
  }
}

// The native About item owns the entire hit area and announces the version.
final class AboutVersionLabel: NSTextField {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
