import Foundation

/// PROTOTYPE (charts): which chart layout the dropdown shows.
///
/// Kept in memory only. For a measured run the starting value can be passed
/// as a launch argument (`-minimon.prototype.chartVariant processes`), which
/// lands in the volatile argument domain of UserDefaults and is never saved.
enum ChartPrototypeVariant: String, CaseIterable, Sendable {
  case off
  case metrics
  case processes

  static let launchArgumentKey = "minimon.prototype.chartVariant"

  static func fromLaunchArguments(_ defaults: UserDefaults = .standard) -> ChartPrototypeVariant {
    defaults.string(forKey: launchArgumentKey).flatMap(ChartPrototypeVariant.init(rawValue:)) ?? .metrics
  }

  var menuTitle: String {
    switch self {
    case .off: "Off"
    case .metrics: "A: Metric History Charts"
    case .processes: "B: Top Processes"
    }
  }
}
