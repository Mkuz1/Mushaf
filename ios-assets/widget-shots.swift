import SwiftUI
import UIKit
import WidgetKit

// Draws the khatmah widget at its real sizes in every language, to look at without placing it on a Home Screen.
// Built with the widget's own sources for the simulator and run with `simctl spawn` (widget-shots.sh).
@main
@MainActor
struct WidgetShots {
  static func main() {
    let out = CommandLine.arguments[1]
    let texts: [(String, String, String, String, String, String, String)] = [
      ("en", "Khatmah", "Pages 106–126", "From Al-Ma'idah 1", "Day {day} of 30", "{behind} portions behind", "Today's portion is read"),
      ("fr", "Khatma", "Pages 106–126", "Dès Al-Ma'idah 1", "Jour {day} sur 30", "{behind} portions de retard", "Portion du jour lue"),
      ("ar", "الختمة", "الصفحات ١٠٦–١٢٦", "من المائدة ١", "اليوم {day} من ٣٠", "متأخر {behind} أوراد", "قرأت ورد اليوم"),
    ]
    let today = Calendar.current.startOfDay(for: .now)
    func started(_ daysAgo: Int) -> String {
      let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: today.addingTimeInterval(-86400 * Double(daysAgo) + 43200))
      return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
    for t in texts {
      var p = KhatmahPlan()
      (p.lang, p.title, p.pages, p.from, p.day, p.behind, p.read) = (t.0, t.1, t.2, t.3, t.4, t.5, t.6)
      (p.days, p.done, p.progress) = (30, 5, 5.0 / 30)
      var states: [(String, KhatmahPlan)] = []
      p.start = started(5); states.append(("today", p))
      p.start = started(4); states.append(("read", p))
      p.start = started(8); states.append(("behind", p))
      var none = KhatmahPlan()
      (none.lang, none.title) = (p.lang, p.title)
      none.message = p.lang == "ar" ? "افتح المصحف لبدء خطة ختمة." : p.lang == "fr" ? "Ouvrez Mushaf pour commencer un plan de khatma." : "Open Mushaf to start a khatmah plan."
      states.append(("none", none))
      for scheme in [ColorScheme.light, .dark] {
        let sheet = VStack(spacing: 14) {
          ForEach(states, id: \.0) { state in
            let entry = KhatmahEntry(date: .now, plan: state.1)
            HStack(spacing: 14) {
              tile(.systemSmall, entry, CGSize(width: 158, height: 158), scheme)
              tile(.systemMedium, entry, CGSize(width: 338, height: 158), scheme)
              tile(.accessoryRectangular, entry, CGSize(width: 160, height: 72), .dark)
            }
          }
        }
        .padding(20).background(Color.gray).environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        let name = "\(out)/widget-\(t.0)-\(scheme == .dark ? "dark" : "light").png"
        guard let png = renderer.uiImage?.pngData() else { print("no image: \(name)"); exit(1) }
        try! png.write(to: URL(fileURLWithPath: name))
        print(name)
      }
    }
  }

  static func tile(_ family: WidgetFamily, _ entry: KhatmahEntry, _ size: CGSize, _ scheme: ColorScheme) -> some View {
    let accessory = family == .accessoryRectangular
    return KhatmahView(family: family, entry: entry)
      .padding(accessory ? 0 : 16).frame(width: size.width, height: size.height)
      .background(accessory ? Color.black : scheme == .dark ? Color(red: 0.03, green: 0.13, blue: 0.10) : Color(red: 0.96, green: 0.91, blue: 0.79))
      .clipShape(RoundedRectangle(cornerRadius: accessory ? 8 : 22)).environment(\.colorScheme, scheme)
  }
}
