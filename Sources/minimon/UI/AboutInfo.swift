import Foundation

enum AboutInfo {
  static let buildDateKey = "MinimonBuildDate"
  // Only set by a distributor with a confirmed publication date. The legacy
  // MinimonReleaseDate was stamped at build time and is deliberately ignored.
  static let distributionDateKey = "MinimonDistributionDate"

  static func dateLine(info: [String: Any], locale: Locale) -> String? {
    let ukrainian = locale.language.languageCode?.identifier == "uk"
    let label: String
    let date: Date
    if let released = parse(info[distributionDateKey]) {
      label = ukrainian ? "Випущено" : "Released"
      date = released
    } else if let built = parse(info[buildDateKey]) {
      label = ukrainian ? "Зібрано" : "Built"
      date = built
    } else {
      return nil
    }

    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateStyle = .long
    return "\(label) \(formatter.string(from: date))"
  }

  // Match the two supported languages independently of the app's English development region.
  static func menuLocale(preferences: [String] = Locale.preferredLanguages) -> Locale {
    let language = Bundle.preferredLocalizations(from: ["en", "uk"], forPreferences: preferences).first
    return Locale(identifier: language == "uk" ? "uk_UA" : "en_US")
  }

  static func title(locale: Locale) -> String {
    locale.language.languageCode?.identifier == "uk" ? "Про Minimon" : "About Minimon"
  }

  static func lines(info: [String: Any], locale: Locale, name: String = "Minimon") -> [String] {
    let version = (info["CFBundleShortVersionString"] as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .drop(while: { $0 == "v" || $0 == "V" })
    let heading = version.isEmpty ? name : "\(name) v\(version)"
    return [heading, dateLine(info: info, locale: locale)].compactMap { $0 }
  }

  private static func parse(_ value: Any?) -> Date? {
    guard let text = value as? String, let date = parser.date(from: text),
          parser.string(from: date) == text else { return nil }
    return date
  }

  private static let parser: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.isLenient = false
    return formatter
  }()
}
