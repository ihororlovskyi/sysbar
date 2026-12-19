import AppKit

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

  static func credits(dateLine: String?, repositoryURL: URL) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineSpacing = 3
    let style: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 11), .paragraphStyle: paragraph,
    ]
    let credits = NSMutableAttributedString(string: dateLine.map { $0 + "\n" } ?? "", attributes: style)
    var link = style
    link[.link] = repositoryURL
    credits.append(NSAttributedString(string: "GitHub", attributes: link))
    return credits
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
