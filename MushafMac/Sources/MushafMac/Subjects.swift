import SwiftUI

/// A passage on one subject or story: one of the Quran's 556 ruku' sections (the classical thematic divisions
/// printed in many mushafs), coloured on the page when subjects are shown. The same sections, colours and titles
/// as the iPhone, Android and Windows app (flutter_app/lib/data/subjects.dart); the data is SubjectData.swift.
struct Subject: Hashable {
    /// 0 to 555, in the order of the Quran.
    let index: Int
    let from: AyahKey
    let to: AyahKey
    fileprivate let titles: (en: String, ar: String, fr: String)?

    static func == (a: Subject, b: Subject) -> Bool { a.index == b.index }
    func hash(into h: inout Hasher) { h.combine(index) }

    /// Neighbouring sections never share a colour (nor do any six in a row).
    var color: Color { Subject.colors[index % Subject.colors.count] }

    /// What the passage is about, in the interface language; nil where no title is written yet.
    var title: String? {
        guard let titles else { return nil }
        switch Localizer.shared.language {
        case .english: return titles.en
        case .arabic: return titles.ar
        case .french: return titles.fr
        }
    }

    /// The title, or without one the surah and its verses.
    func label(surahName: (Int) -> String) -> String {
        if let title { return title }
        let ayahs = from.ayah == to.ayah ? "\(from.ayah)" : "\(from.ayah)–\(to.ayah)"
        return "\(surahName(from.sura)) \(ayahs)"
    }

    /// Soft colours that stay readable under black ink, distinct from one another and from the selection green.
    static let colors: [Color] = [
        Color(red: 0xE9 / 255, green: 0xA2 / 255, blue: 0x3B / 255), // amber
        Color(red: 0x4F / 255, green: 0x9B / 255, blue: 0xD9 / 255), // blue
        Color(red: 0xD9 / 255, green: 0x60 / 255, blue: 0x7A / 255), // rose
        Color(red: 0x8E / 255, green: 0x6C / 255, blue: 0xC9 / 255), // violet
        Color(red: 0xC7 / 255, green: 0x7D / 255, blue: 0x4A / 255), // terracotta
        Color(red: 0xB5 / 255, green: 0x57 / 255, blue: 0x9E / 255), // magenta (no green: the selected and recited ayah)
    ]

    /// Every section, parsed once from SubjectData.swift.
    static let all: [Subject] = subjectPassagesData.split(separator: "\n").enumerated().compactMap { i, line in
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 5, let from = AyahKey(string: f[0]), let to = AyahKey(string: f[1]) else { return nil }
        let titled = !f[2].isEmpty && !f[3].isEmpty && !f[4].isEmpty
        return Subject(index: i, from: from, to: to, titles: titled ? (f[2], f[3], f[4]) : nil)
    }

    /// The section an ayah belongs to.
    static func of(_ key: AyahKey) -> Subject? {
        // The last section starting at or before the ayah.
        var lo = 0, hi = all.count - 1
        guard hi >= 0, all[0].from <= key else { return nil }
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if all[mid].from <= key { lo = mid } else { hi = mid - 1 }
        }
        return all[lo]
    }

    /// The sections on the given pages, in order, each once.
    static func on(pages: [Int], ayahs: (Int) -> [AyahKey]) -> [Subject] {
        var shown: [Subject] = []
        for p in pages.sorted() {
            for k in ayahs(p) {
                if let s = of(k), !shown.contains(s) { shown.append(s) }
            }
        }
        return shown
    }
}

/// The key to the colours on the pages shown: each passage's title, with its colour, in one row above the pages.
struct SubjectKeyBar: View {
    let subjects: [Subject]
    let surahName: (Int) -> String
    var fontSize: CGFloat = 12
    /// The chips' fill: the window's background by default; the TV app passes its own dark surface.
    var fill: Color? = nil

    var body: some View {
        // One row, centred when it fits, else scrolled sideways.
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(subjects, id: \.index) { s in
                HStack(spacing: 6) {
                    Circle().fill(s.color).frame(width: fontSize * 0.85, height: fontSize * 0.85)
                    Text(s.label(surahName: surahName)).font(.system(size: fontSize)).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, fontSize * 0.85)
                .padding(.vertical, fontSize / 3)
                .background {
                    if let fill { Capsule().fill(fill) } else { Capsule().fill(.background.opacity(0.88)) }
                }
                .overlay(Capsule().strokeBorder(s.color, lineWidth: 1.5))
            }
        }
        .padding(.horizontal, 8)
    }
}
