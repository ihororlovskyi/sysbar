import AppKit
import XCTest
@testable import minimon

final class AboutInfoTests: XCTestCase {
  @MainActor
  func testNativeAboutItemShowsBundleVersionAndKeepsKeyboardAction() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = StatusBarController(preferences: Preferences(defaults: defaults)) { _ in }
    let menu = controller.menu
    let about = try XCTUnwrap(menu.items.first { $0.action == NSSelectorFromString("showAbout") })
    let version = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    XCTAssertFalse(version.hasPrefix("v"))
    XCTAssertEqual(StatusBarController.displayVersion("v" + version), "v" + version)
    XCTAssertNil(about.badge)
    XCTAssertEqual(about.title, "About Minimon")
    let label = controller.versionLabel
    XCTAssertEqual(label.stringValue, "v" + version)
    XCTAssertFalse(label.drawsBackground)
    XCTAssertFalse(label.isAccessibilityElement())
    XCTAssertNil(label.hitTest(NSPoint(x: label.bounds.midX, y: label.bounds.midY)))
    XCTAssertEqual(label.textColor, .tertiaryLabelColor)
    controller.menu(menu, willHighlight: about)
    XCTAssertEqual(label.textColor, .selectedMenuItemTextColor)
    controller.menu(menu, willHighlight: nil)
    XCTAssertEqual(label.textColor, .tertiaryLabelColor)
    XCTAssertTrue(about.isAccessibilityElement())
    XCTAssertEqual(about.accessibilityLabel(), "About Minimon, version \(version)")
    XCTAssertNil(about.view)
    XCTAssertTrue(about.isEnabled)
    XCTAssertTrue(about.target === controller)
    XCTAssertEqual(about.action, NSSelectorFromString("showAbout"))
    XCTAssertEqual(about.keyEquivalent, "")
    XCTAssertEqual(menu.item(withTitle: "Quit Minimon")?.keyEquivalent, "q")
  }

  private let english = Locale(identifier: "en_US")
  private let ukrainian = Locale(identifier: "uk_UA")

  func testBuildStampIsNotAPublicationDate() {
    let info = [AboutInfo.buildDateKey: "2026-07-26"]
    XCTAssertEqual(AboutInfo.dateLine(info: info, locale: english), "Built July 26, 2026")
    XCTAssertTrue(AboutInfo.dateLine(info: info, locale: ukrainian)?.hasPrefix("Зібрано 26 липня 2026") == true)
  }

  func testExplicitDistributionDateTakesPrecedence() {
    let info = [AboutInfo.buildDateKey: "2026-07-26", AboutInfo.distributionDateKey: "2026-08-01"]
    XCTAssertEqual(AboutInfo.dateLine(info: info, locale: english), "Released August 1, 2026")
    XCTAssertTrue(AboutInfo.dateLine(info: info, locale: ukrainian)?.hasPrefix("Випущено 1 серпня 2026") == true)
  }

  func testNoFallbackToLegacyStampOrFileTime() {
    XCTAssertNil(AboutInfo.dateLine(info: [:], locale: english))
    XCTAssertNil(AboutInfo.dateLine(info: ["MinimonReleaseDate": "2026-07-26"], locale: english))
    for value in ["", "invalid", "2026-02-30", "2026-7-2", "2026-07-26T00:00:00Z"] {
      XCTAssertNil(AboutInfo.dateLine(info: [AboutInfo.buildDateKey: value], locale: english))
    }
  }

  func testInvalidDistributionDateStillAllowsVerifiedBuild() {
    let info = [AboutInfo.buildDateKey: "2024-02-29", AboutInfo.distributionDateKey: "2026-02-29"]
    XCTAssertEqual(AboutInfo.dateLine(info: info, locale: english), "Built February 29, 2024")
  }

  func testMissingDateLeavesOnlyGitHub() {
    let url = URL(string: "https://github.com/ihororlovskyi/minimon")!
    XCTAssertEqual(AboutInfo.credits(dateLine: nil, repositoryURL: url).string, "GitHub")
  }

  func testOnlyGitHubIsClickable() {
    let url = URL(string: "https://github.com/ihororlovskyi/minimon")!
    let credits = AboutInfo.credits(dateLine: "Built July 26, 2026", repositoryURL: url)
    XCTAssertEqual(credits.string, "Built July 26, 2026\nGitHub")
    XCTAssertNil(credits.attribute(.link, at: 0, effectiveRange: nil))
    XCTAssertEqual(credits.attribute(.link, at: credits.length - 1, effectiveRange: nil) as? URL, url)
  }

  @MainActor
  func testNativePanelSuppressesDuplicateBuildNumber() throws {
    let options = StatusBarController.aboutOptions()
    let version = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
    XCTAssertEqual(options[.applicationVersion] as? String, "v" + version)
    XCTAssertEqual(options[.version] as? String, "")
    XCTAssertEqual(options[.applicationName] as? String, "Minimon")
    XCTAssertNotNil(Bundle.main.infoDictionary?["NSHumanReadableCopyright"])
  }
}
