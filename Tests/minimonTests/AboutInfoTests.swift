import AppKit
import XCTest
@testable import minimon

final class AboutInfoTests: XCTestCase {
  @MainActor
  func testNativeAboutSubmenuWiringAndAccessibility() throws {
    let suite = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = StatusBarController(preferences: Preferences(defaults: defaults)) { _ in }
    let menu = controller.menu
    let about = try XCTUnwrap(menu.item(withTitle: AboutInfo.title(locale: AboutInfo.menuLocale())))
    let version = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    XCTAssertTrue(about.accessibilityLabel()?.hasPrefix(about.title + " v" + version) == true)
    XCTAssertNil(about.view)
    XCTAssertTrue(about.hasSubmenu)
    XCTAssertTrue(about.isEnabled)
    let submenu = try XCTUnwrap(about.submenu)
    submenu.update()
    XCTAssertEqual(submenu.items.first?.title, "Minimon v" + version)
    XCTAssertTrue(submenu.items.dropLast().allSatisfy { !$0.isEnabled && $0.action == nil })
    let github = try XCTUnwrap(submenu.items.last)
    XCTAssertEqual(github.title, "GitHub")
    XCTAssertTrue(github.isEnabled)
    XCTAssertTrue(github.target === controller)
    XCTAssertEqual(github.action, NSSelectorFromString("openRepository"))
    XCTAssertTrue(controller.responds(to: github.action))
    XCTAssertEqual(StatusBarController.repositoryURL.absoluteString, "https://github.com/ihororlovskyi/minimon")
    XCTAssertEqual(menu.item(withTitle: "Quit Minimon")?.keyEquivalent, "q")

    let info = ["CFBundleShortVersionString": version, AboutInfo.buildDateKey: "2026-07-26"]
    let stamped = controller.makeAboutItem(info: info, locale: english)
    XCTAssertEqual(stamped.submenu?.items.map(\.title), ["Minimon v" + version, "Built July 26, 2026", "GitHub"])
    XCTAssertEqual(stamped.accessibilityLabel(), "About Minimon v" + version + ", Built July 26, 2026")

    let localized = controller.makeAboutItem(info: info, locale: ukrainian)
    let date = try XCTUnwrap(AboutInfo.dateLine(info: info, locale: ukrainian))
    XCTAssertEqual(localized.title, "Про Minimon")
    XCTAssertEqual(localized.submenu?.items.map(\.title), ["Minimon v" + version, date, "GitHub"])
    XCTAssertEqual(localized.accessibilityLabel(), "Про Minimon v" + version + ", " + date)
  }

  func testPreferredLanguageChoosesSupportedMenuLocale() {
    XCTAssertEqual(AboutInfo.menuLocale(preferences: ["uk-UA", "en"]), ukrainian)
    XCTAssertEqual(AboutInfo.menuLocale(preferences: ["de", "uk"]), ukrainian)
    XCTAssertEqual(AboutInfo.menuLocale(preferences: ["en-GB", "uk"]), english)
    XCTAssertEqual(AboutInfo.menuLocale(preferences: ["de"]), english)
  }

  func testLocalizedAboutWithoutInventedDatesOrDuplicateVersions() {
    XCTAssertEqual(AboutInfo.title(locale: english), "About Minimon")
    XCTAssertEqual(AboutInfo.title(locale: ukrainian), "Про Minimon")
    XCTAssertEqual(AboutInfo.lines(info: [:], locale: english), ["Minimon"])
    let info = ["CFBundleShortVersionString": " v0.0.7 ", AboutInfo.buildDateKey: "2026-07-26"]
    XCTAssertEqual(AboutInfo.lines(info: info, locale: english), ["Minimon v0.0.7", "Built July 26, 2026"])
    XCTAssertTrue(AboutInfo.lines(info: info, locale: ukrainian).last?.hasPrefix("Зібрано") == true)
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
}
