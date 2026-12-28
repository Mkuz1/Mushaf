import SwiftUI
import WidgetKit

/// Today's portion of the khatmah plan, on the Home Screen and the Lock Screen. A tap opens its first page.
struct KhatmahEntry: TimelineEntry {
  let date: Date
  let plan: KhatmahPlan
}

struct KhatmahProvider: TimelineProvider {
  /// Shown in the widget gallery before a plan was started.
  static var sample: KhatmahPlan {
    let ar = Locale.current.language.languageCode?.identifier == "ar"
    let fr = Locale.current.language.languageCode?.identifier == "fr"
    var p = KhatmahPlan()
    p.lang = ar ? "ar" : fr ? "fr" : "en"
    p.title = ar ? "الختمة" : fr ? "Khatma" : "Khatmah"
    p.days = 30
    p.done = 5
    p.progress = 5.0 / 30
    p.pages = ar ? "الصفحات ١٠٦–١٢٦" : "Pages 106–126"
    p.range = ar ? "١٠٦–١٢٦" : "106–126"
    p.day = ar ? "اليوم ٦ من ٣٠" : fr ? "Jour 6 sur 30" : "Day 6 of 30"
    return p
  }

  static var empty: KhatmahPlan {
    var p = sample
    p.message =
      p.lang == "ar" ? "افتح المصحف لبدء خطة ختمة." : p.lang == "fr" ? "Ouvrez Mushaf pour commencer un plan de khatma." : "Open Mushaf to start a khatmah plan."
    p.progress = nil
    return p
  }

  func placeholder(in context: Context) -> KhatmahEntry { KhatmahEntry(date: .now, plan: Self.sample) }

  func getSnapshot(in context: Context, completion: @escaping (KhatmahEntry) -> Void) {
    let plan = KhatmahPlan.load()
    let useful = plan?.message == nil ? plan : nil
    completion(KhatmahEntry(date: .now, plan: context.isPreview ? useful ?? Self.sample : plan ?? Self.empty))
  }

  /// Now, and each midnight of the next week: the day of the plan moves on by itself.
  func getTimeline(in context: Context, completion: @escaping (Timeline<KhatmahEntry>) -> Void) {
    let plan = KhatmahPlan.load() ?? Self.empty
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: .now)
    let nights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    completion(Timeline(entries: ([.now] + nights).map { KhatmahEntry(date: $0, plan: plan) }, policy: .atEnd))
  }
}

private enum Ink {
  static let emerald = Color(red: 0.05, green: 0.47, blue: 0.36)
  static let light = Color(red: 0.42, green: 0.82, blue: 0.68)
  static let gold = Color(red: 0.69, green: 0.54, blue: 0.24)
  static let parchment = Color(red: 0.96, green: 0.91, blue: 0.79)
  static let night = Color(red: 0.03, green: 0.13, blue: 0.10)
}

struct KhatmahWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: KhatmahEntry

  var body: some View { KhatmahView(family: family, entry: entry) }
}

struct KhatmahView: View {
  let family: WidgetFamily
  @Environment(\.colorScheme) private var scheme
  let entry: KhatmahEntry
  private var plan: KhatmahPlan { entry.plan }
  private var accent: Color { scheme == .dark ? Ink.light : Ink.emerald }
  private var readToday: Bool { plan.message == nil && plan.readToday(on: entry.date) }

  var body: some View {
    content
      .environment(\.layoutDirection, plan.lang == "ar" ? .rightToLeft : .leftToRight)
      .widgetURL(KhatmahPlan.url)
      .containerBackground(for: .widget) { scheme == .dark ? Ink.night : Ink.parchment }
  }

  @ViewBuilder private var content: some View {
    switch family {
    case .accessoryCircular:
      Gauge(value: plan.progress ?? 0) {
        Image(systemName: "book")
      } currentValueLabel: {
        Image(systemName: readToday ? "checkmark" : "book.fill")
      }
      .gaugeStyle(.accessoryCircularCapacity)
      .accessibilityLabel(plan.title)
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 2) {
        Label(plan.title, systemImage: "book.fill").font(.caption.bold())
        if let message = plan.message {
          Text(message).font(.caption)
        } else {
          Text(readToday ? plan.read ?? "" : plan.pages ?? "").font(.headline).minimumScaleFactor(0.7).lineLimit(1)
          ProgressView(value: plan.progress ?? 0)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    case .systemMedium:
      HStack(spacing: 18) {
        ring.frame(width: 92, height: 92)
        words(large: true)
      }
    default:
      words(large: false)
    }
  }

  private var ring: some View {
    ZStack {
      Circle().stroke(accent.opacity(0.18), lineWidth: 9)
      Circle().trim(from: 0, to: plan.progress ?? 0)
        .stroke(accent, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
      Image(systemName: readToday ? "checkmark" : "book.fill").font(.title2).foregroundStyle(accent)
    }
    .accessibilityHidden(true)
  }

  private func words(large: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(plan.title).font(.caption.bold()).foregroundStyle(Ink.gold)
        Spacer(minLength: 0)
        if !large { Image(systemName: readToday ? "checkmark.circle.fill" : "book.fill").foregroundStyle(accent) }
      }
      Spacer(minLength: 0)
      if let message = plan.message {
        Text(message).font(large ? .headline : .subheadline.bold()).minimumScaleFactor(0.7)
      } else {
        // Read already: say so first, and show what comes next below it.
        if readToday { Text(plan.read ?? "").font(.caption).foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7) }
        Text(plan.pages ?? "").font(large ? .title2.bold() : .headline).lineLimit(large ? 1 : 2).minimumScaleFactor(0.6)
        if let from = plan.from { Text(from).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
        Text(plan.behindText(on: entry.date) ?? plan.dayText(on: entry.date) ?? "").font(.caption2)
          .foregroundStyle(plan.behindText(on: entry.date) == nil ? Color.secondary : Ink.gold).lineLimit(1).minimumScaleFactor(0.7)
      }
      Spacer(minLength: 0)
      if !large {
        ProgressView(value: plan.progress ?? 0).tint(accent)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

#if !WIDGET_SHOTS
@main
#endif
struct KhatmahWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "khatmah", provider: KhatmahProvider()) { KhatmahWidgetView(entry: $0) }
      .configurationDisplayName("Khatmah")
      .description("Today's portion of your khatmah plan.")
      .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
  }
}
