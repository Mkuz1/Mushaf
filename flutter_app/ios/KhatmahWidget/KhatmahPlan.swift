import Foundation

/// The khatmah plan as the app hands it over (lib/core/khatmah_widget.dart), its texts already in the reader's
/// language. Built into both the app and the widget.
struct KhatmahPlan: Codable {
  static let group = "group.com.kousa.mushaf"
  static let key = "khatmahPlan"
  static let url = URL(string: "com.kousa.mushaf://khatmah")!

  var lang = "en"
  var title = "Khatmah"
  /// No plan, or a finished one: this is all there is to say.
  var message: String?
  var start: String?
  var days: Int?
  var done: Int?
  var progress: Double?
  var pages: String?
  var range: String?
  var from: String?
  var day: String?
  var behind: String?
  var read: String?

  static func load() -> KhatmahPlan? {
    guard let text = UserDefaults(suiteName: group)?.string(forKey: key) else { return nil }
    return try? JSONDecoder().decode(KhatmahPlan.self, from: Data(text.utf8))
  }

  /// Day of the plan on `date`, 1 on the day it started.
  func dayNumber(on date: Date) -> Int {
    let parts = (start ?? "").split(separator: "-").compactMap { Int($0) }
    let calendar = Calendar(identifier: .gregorian)
    guard parts.count == 3,
      let first = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    else { return 1 }
    return (calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: date)).day ?? 0) + 1
  }

  private func digits(_ n: Int) -> String {
    guard lang == "ar" else { return String(n) }
    return String(String(n).map { c in c.wholeNumberValue.map { Array("٠١٢٣٤٥٦٧٨٩")[$0] } ?? c })
  }

  func dayText(on date: Date) -> String? {
    day?.replacingOccurrences(of: "{day}", with: digits(min(max(dayNumber(on: date), 1), days ?? 1)))
  }

  func readToday(on date: Date) -> Bool { (done ?? 0) >= dayNumber(on: date) }

  /// Nil when the reader keeps up with the plan.
  func behindText(on date: Date) -> String? {
    let n = dayNumber(on: date) - 1 - (done ?? 0)
    return n > 0 ? behind?.replacingOccurrences(of: "{behind}", with: digits(n)) : nil
  }
}
