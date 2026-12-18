import Foundation
import Observation
import SwiftUI
#if !os(tvOS)
import AVFoundation
#endif

/// How far along a surah is, in the memorisation tracker.
enum SurahState: Int, CaseIterable, Identifiable {
    case notYet, revising, memorised
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .notYet: "Not yet"
        case .revising: "Revising"
        case .memorised: "Memorised"
        }
    }
}

/// Memorisation, as in the iPhone and Android app (memorise.dart): the words hidden with the verse numbers kept,
/// revealed word by word; the other verses dimmed while one is recited; the name of Allah in black; mistakes;
/// the surahs memorised; a khatmah plan. Shared by the Mac, Apple TV and Vision Pro apps; same settings keys.
@MainActor
@Observable
final class Memorise {
    @ObservationIgnored private let defaults = UserDefaults.standard

    // MARK: On the page

    /// Hide every word, keeping the verse-end numbers (the last glyph of each ayah).
    var hideWords: Bool {
        didSet {
            defaults.set(hideWords, forKey: "memo/hide")
            revealed = [:]
            peek = nil
        }
    }

    /// With `hideWords`: how many words of an ayah are revealed. Not saved.
    var revealed: [AyahKey: Int] = [:]

    /// With `hideWords`: each ayah's first word shown faintly, as a hint.
    var hintFirstWord: Bool { didSet { defaults.set(hintFirstWord, forKey: "memo/hint") } }

    /// With `hideWords`: the ayah shown in full.
    var peek: AyahKey?

    /// Dim every ayah but the one being recited.
    var dimOthers: Bool { didSet { defaults.set(dimOthers, forKey: "memo/dim") } }

    /// The word Allah in the ink's colour instead of red.
    var allahBlack: Bool { didSet { defaults.set(allahBlack, forKey: "allahBlack") } }

    /// Clicks on the page mark or unmark words as mistakes (not on Apple TV).
    var markMistakes = false

    /// Words recited wrongly.
    var mistakes: Set<WordRef> { didSet { saveMistakes() } }

    // MARK: Surahs memorised and khatmah

    var surahStates: [Int: SurahState] { didSet { saveTracker() } }
    var revisedOn: [Int: Date] { didSet { saveTracker() } }

    var khatmahDays: Int? { didSet { saveKhatmah() } }
    var khatmahStart: Date? { didSet { saveKhatmah() } }
    /// Daily portions read so far.
    var khatmahDone: Int { didSet { saveKhatmah() } }

    init() {
        let d = UserDefaults.standard
        hideWords = d.bool(forKey: "memo/hide")
        hintFirstWord = d.bool(forKey: "memo/hint")
        dimOthers = d.bool(forKey: "memo/dim")
        allahBlack = d.bool(forKey: "allahBlack")
        var marked = Set<WordRef>()
        for s in d.stringArray(forKey: "memo/mistakes") ?? [] {
            let p = s.split(separator: ":").compactMap { Int($0) }
            if p.count == 3 { marked.insert(WordRef(key: AyahKey(p[0], p[1]), position: p[2])) }
        }
        mistakes = marked
        var states: [Int: SurahState] = [:]
        for (k, v) in d.dictionary(forKey: "memo/surahStates") as? [String: Int] ?? [:] {
            if let n = Int(k), let s = SurahState(rawValue: v) { states[n] = s }
        }
        surahStates = states
        var revised: [Int: Date] = [:]
        for (k, v) in d.dictionary(forKey: "memo/revisedOn") as? [String: Double] ?? [:] {
            if let n = Int(k) { revised[n] = Date(timeIntervalSince1970: v) }
        }
        revisedOn = revised
        khatmahDays = d.object(forKey: "khatmah/days") as? Int
        khatmahStart = (d.object(forKey: "khatmah/start") as? Double).map { Date(timeIntervalSince1970: $0) }
        khatmahDone = d.integer(forKey: "khatmah/done")
    }

    private func saveMistakes() {
        defaults.set(mistakes.map { "\($0.key.sura):\($0.key.ayah):\($0.position)" }, forKey: "memo/mistakes")
    }

    private func saveTracker() {
        defaults.set(Dictionary(uniqueKeysWithValues: surahStates.map { ("\($0.key)", $0.value.rawValue) }), forKey: "memo/surahStates")
        defaults.set(Dictionary(uniqueKeysWithValues: revisedOn.map { ("\($0.key)", $0.value.timeIntervalSince1970) }), forKey: "memo/revisedOn")
    }

    private func saveKhatmah() {
        defaults.set(khatmahDays, forKey: "khatmah/days")
        defaults.set(khatmahStart?.timeIntervalSince1970, forKey: "khatmah/start")
        defaults.set(khatmahDone, forKey: "khatmah/done")
    }

    // MARK: Revealing

    /// Reveals the next word of `key`; once every word is out, hides the ayah again.
    func revealNext(_ key: AyahKey, db: GlyphDB) {
        let words = db.glyphTotal(key) - 1
        let n = (revealed[key] ?? 0) + 1
        revealed[key] = n > words ? 0 : n
    }

    /// The next hidden word, in reading order, of the ayahs in view (the Return key, a remote's click). Wraps.
    func revealNextInView(_ ayahs: [AyahKey], db: GlyphDB) {
        for k in ayahs where (revealed[k] ?? 0) < db.glyphTotal(k) - 1 {
            revealNext(k, db: db)
            return
        }
        revealed = [:]
    }

    func revealAll(_ on: Bool, ayahs: [AyahKey], db: GlyphDB) {
        revealed = on ? Dictionary(uniqueKeysWithValues: ayahs.map { ($0, db.glyphTotal($0)) }) : [:]
    }

    func toggleMistake(_ word: WordRef) {
        if mistakes.contains(word) { mistakes.remove(word) } else { mistakes.insert(word) }
    }

    func clearMistakes(ayahs: [AyahKey]) {
        let keys = Set(ayahs)
        mistakes = mistakes.filter { !keys.contains($0.key) }
    }

    // MARK: Surahs memorised

    func state(of sura: Int) -> SurahState { surahStates[sura] ?? .notYet }

    func setState(_ state: SurahState, of sura: Int) {
        surahStates[sura] = state == .notYet ? nil : state
    }

    func markRevised(_ sura: Int) { revisedOn[sura] = Date() }

    func revisedToday(_ sura: Int) -> Bool {
        revisedOn[sura].map { Calendar.current.isDateInToday($0) } ?? false
    }

    /// Surahs being revised (not yet today), then memorised ones not revised for a week, oldest first.
    var dueToday: [Int] {
        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        let revising = surahStates.filter { $0.value == .revising }.map(\.key).sorted().filter { !revisedToday($0) }
        let stale = surahStates.filter { $0.value == .memorised && (revisedOn[$0.key] ?? .distantPast) <= weekAgo }
            .map(\.key)
            .sorted { (revisedOn[$0] ?? .distantPast) < (revisedOn[$1] ?? .distantPast) }
        return revising + stale
    }

    // MARK: Khatmah

    static let khatmahChoices = [7, 10, 15, 20, 30, 60]

    var pagesPerDay: Int { Int((Double(Quran.pageCount) / Double(khatmahDays ?? 30)).rounded(.up)) }

    /// The next portion: its first and last page, or nil when the khatmah is finished.
    var nextPortion: ClosedRange<Int>? {
        let first = khatmahDone * pagesPerDay + 1
        guard first <= Quran.pageCount else { return nil }
        return first...min(first + pagesPerDay - 1, Quran.pageCount)
    }

    var khatmahRunning: Bool { khatmahDays != nil && nextPortion != nil }

    /// Day of the plan today, from 1.
    var khatmahDay: Int {
        guard let s = khatmahStart else { return 1 }
        let cal = Calendar.current
        return (cal.dateComponents([.day], from: cal.startOfDay(for: s), to: cal.startOfDay(for: Date())).day ?? 0) + 1
    }

    func startKhatmah(days: Int) {
        khatmahDays = days
        khatmahStart = Date()
        khatmahDone = 0
    }

    func stopKhatmah() {
        khatmahDays = nil
        khatmahStart = nil
        khatmahDone = 0
    }

    func portionDone() { khatmahDone += 1 }

    // MARK: Drawing

    /// Words shown on `page` (all of them unless words are hidden), so the name of Allah among them can stay red.
    func shownWords(db: GlyphDB, page: Int) -> Set<WordRef>? {
        hideWords ? HiddenLayers(db: db, page: page, memo: self).shownWords : nil
    }
}

/// What hiding words draws on a page, in page-image units: paper over each line, then the parts that stay shown.
struct HiddenLayers {
    var masks: [CGRect] = [], bars: [CGRect] = [], shown: [CGRect] = [], hints: [CGRect] = []
    var shownWords = Set<WordRef>()

    @MainActor
    init(db: GlyphDB, page: Int, memo: Memorise) {
        let glyphs = db.glyphs(page: page)
        var lines: [Int: CGRect] = [:]
        for g in glyphs { lines[g.line] = lines[g.line]?.union(g.rect) ?? g.rect }
        // Each line's band reaches halfway to its neighbours, so the marks above and below the words are covered,
        // and spans the text block's full width, so the bands meet in one even sheet of paper.
        let left = (lines.values.map(\.minX).min() ?? 0) - 8
        let right = (lines.values.map(\.maxX).max() ?? 0) + 8
        var bands: [Int: CGRect] = [:]
        for (line, r) in lines {
            let top = lines[line - 1].map { ($0.maxY + r.minY) / 2 } ?? r.minY - 22
            let bottom = lines[line + 1].map { (r.maxY + $0.minY) / 2 } ?? r.maxY + 10
            bands[line] = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        masks = Array(bands.values)
        for g in glyphs {
            guard let band = bands[g.line] else { continue }
            let column = CGRect(x: g.rect.minX - 1, y: band.minY, width: g.rect.width + 2, height: band.height)
            let marker = g.position == db.glyphTotal(g.key)
            if marker || g.key == memo.peek || g.position <= (memo.revealed[g.key] ?? 0) {
                shown.append(column)
                shownWords.insert(WordRef(key: g.key, position: g.position))
            } else if memo.hintFirstWord && g.position == 1 {
                hints.append(column)
            } else {
                bars.append(g.rect)
            }
        }
    }
}

/// Hidden words over a page: paper over the lines, a faint bar where each hidden word was (so a line keeps its
/// shape), then the page's ink again where words are shown, and faintly for the hints. `ink` draws the page's
/// ink as the reader does; `size` is the page's size on screen.
struct HiddenWordsLayer<Ink: View>: View {
    let layers: HiddenLayers
    let paper: Color
    let inkColor: Color
    @ViewBuilder let ink: () -> Ink

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let s = size.width / Quran.pageImageSize.width
                // One path, so neighbouring bands leave no seam between them.
                var sheet = Path()
                for r in layers.masks { sheet.addRect(r.scaled(s)) }
                ctx.fill(sheet, with: .color(paper))
                for r in layers.bars {
                    let v = r.scaled(s)
                    let h = v.height * 0.2
                    ctx.fill(Path(roundedRect: CGRect(x: v.minX + 2, y: v.midY - h / 2, width: max(v.width - 4, 1), height: h),
                                  cornerRadius: h / 2),
                             with: .color(inkColor.opacity(0.10)))
                }
            }
            ink().mask { RectsMask(rects: layers.shown) }
            ink().opacity(0.28).mask { RectsMask(rects: layers.hints) }
        }
        .allowsHitTesting(false)
    }
}

/// Dims every ayah on the page but `focus` (paper at 70% over them), and underlines the words marked as mistakes.
struct MarksLayer: View {
    let db: GlyphDB
    let page: Int
    let focus: AyahKey?
    let mistakes: Set<WordRef>
    let paper: Color

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / Quran.pageImageSize.width
            if let focus {
                for k in db.ayahs(page: page) where k != focus {
                    for r in db.highlightRects(for: k, page: page) {
                        ctx.fill(Path(r.scaled(s).insetBy(dx: -2, dy: -1)), with: .color(paper.opacity(0.7)))
                    }
                }
            }
            for g in db.glyphs(page: page) where mistakes.contains(WordRef(key: g.key, position: g.position)) {
                let v = g.rect.scaled(s)
                ctx.fill(Path(roundedRect: v.insetBy(dx: -2, dy: -2), cornerRadius: 4), with: .color(.red.opacity(0.16)))
                ctx.fill(Path(CGRect(x: v.minX, y: v.maxY + 1, width: v.width, height: max(2, 3 * s))), with: .color(.red.opacity(0.8)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct RectsMask: View {
    let rects: [CGRect]
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / Quran.pageImageSize.width
            for r in rects { ctx.fill(Path(r.scaled(s)), with: .color(.white)) }
        }
    }
}

extension CGRect {
    /// From page-image units to the page on screen.
    func scaled(_ s: CGFloat) -> CGRect { CGRect(x: minX * s, y: minY * s, width: width * s, height: height * s) }
}

extension GlyphDB {
    /// The word under `point` (page-image units), the ayah-end marker excluded.
    func word(at point: CGPoint, page: Int) -> WordRef? {
        for g in glyphs(page: page) where g.rect.insetBy(dx: -2, dy: -2).contains(point) && g.position < glyphTotal(g.key) {
            return WordRef(key: g.key, position: g.position)
        }
        return nil
    }
}

#if !os(tvOS)
/// Record and compare (Mac and Vision Pro; not on Apple TV, which has no microphone): the reader records a
/// recitation, then hears it back before the reciter.
@MainActor
@Observable
final class RecitationRecorder: NSObject, AVAudioPlayerDelegate {
    private(set) var recording = false
    private(set) var playing = false
    private(set) var hasRecording = false
    private(set) var error: String?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    /// Called when the recording has played to its end (to start the reciter, for the comparison).
    @ObservationIgnored var onFinished: (() -> Void)?

    private var file: URL { FileManager.default.temporaryDirectory.appendingPathComponent("my-recitation.m4a") }

    func toggleRecording() async {
        if recording { stop(); return }
        player?.stop()
        playing = false
        error = nil
        #if os(visionOS)
        let allowed = await AVAudioApplication.requestRecordPermission()
        #else
        let allowed = await AVCaptureDevice.requestAccess(for: .audio)
        #endif
        guard allowed else {
            error = "Mushaf can't hear you: allow the microphone in Settings."
            return
        }
        #if os(visionOS)
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
        do {
            recorder = try AVAudioRecorder(url: file, settings: settings)
            recording = recorder?.record() ?? false
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        recorder?.stop()
        recorder = nil
        if recording { hasRecording = true }
        recording = false
    }

    /// Plays the recording; `then` runs when it ends (the reciter, to compare).
    func play(then: (() -> Void)? = nil) {
        stop()
        guard hasRecording, let p = try? AVAudioPlayer(contentsOf: file) else { return }
        onFinished = then
        p.delegate = self
        player = p
        playing = p.play()
    }

    func stopPlaying() {
        player?.stop()
        playing = false
        onFinished = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playing = false
            let next = self.onFinished
            self.onFinished = nil
            next?()
        }
    }
}
#endif

/// The memorisation screen: today's revision, the surahs memorised and the khatmah plan. Shared by the Mac,
/// Apple TV and Vision Pro apps; `go` opens a page, `surahName` names a surah, `close` dismisses the screen.
/// `header` adds sections at the top (the TV's settings for the page).
struct MemoriseScreen<Header: View>: View {
    let memo: Memorise
    let surahName: (Int) -> String
    let startPage: (Int) -> Int
    let go: (Int) -> Void
    let close: () -> Void
    @ViewBuilder var header: () -> Header

    var body: some View {
        NavigationStack {
            List {
                header()
                khatmah
                let due = memo.dueToday
                if !due.isEmpty {
                    Section(tr("To revise today")) {
                        // Ids apart from the surah list's: one List must not repeat an id.
                        ForEach(due.map { "due-\($0)" }, id: \.self) { id in
                            let s = Int(id.dropFirst(4)) ?? 1
                            HStack {
                                Button { go(startPage(s)); close() } label: { Text("\(s). \(surahName(s))") }
                                Spacer()
                                Button(tr("Revised")) { memo.markRevised(s) }
                            }
                        }
                    }
                }
                Section(tr("Surahs memorised")) {
                    ForEach(1...114, id: \.self) { s in
                        Picker(selection: Binding(get: { memo.state(of: s) }, set: { memo.setState($0, of: s) })) {
                            ForEach(SurahState.allCases) { Text(tr($0.label)).tag($0) }
                        } label: {
                            HStack {
                                Circle().fill(colour(memo.state(of: s))).frame(width: 10, height: 10)
                                Text("\(s). \(surahName(s))")
                            }
                        }
                    }
                }
            }
            .navigationTitle(tr("Memorisation"))
            #if os(macOS)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done"), action: close) } }
            #elseif os(visionOS)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Done"), action: close) } }
            #endif
        }
    }

    @ViewBuilder
    private var khatmah: some View {
        Section(tr("Khatmah plan")) {
            if memo.khatmahRunning, let portion = memo.nextPortion {
                LabeledContent(tr("Day %d of %d", memo.khatmahDay, memo.khatmahDays ?? 30),
                               value: tr("%d pages a day", memo.pagesPerDay))
                Button { go(portion.lowerBound); close() } label: {
                    Label(tr("Read pages %d to %d", portion.lowerBound, portion.upperBound), systemImage: "book")
                }
                Button(tr("Today's portion is read")) { memo.portionDone() }
                Button(tr("Stop the plan"), role: .destructive) { memo.stopKhatmah() }
            } else {
                if memo.khatmahDays != nil { Text(tr("Khatmah complete, may Allah accept it.")) }
                ForEach(Memorise.khatmahChoices.map { "days-\($0)" }, id: \.self) { id in
                    let days = Int(id.dropFirst(5)) ?? 30
                    Button(tr("Finish the Quran in %d days", days)) { memo.startKhatmah(days: days) }
                }
            }
        }
    }

    private func colour(_ s: SurahState) -> Color {
        switch s {
        case .notYet: .gray.opacity(0.35)
        case .revising: .orange
        case .memorised: .green
        }
    }
}

extension MemoriseScreen where Header == EmptyView {
    init(memo: Memorise, surahName: @escaping (Int) -> String, startPage: @escaping (Int) -> Int,
         go: @escaping (Int) -> Void, close: @escaping () -> Void) {
        self.init(memo: memo, surahName: surahName, startPage: startPage, go: go, close: close) { EmptyView() }
    }
}
