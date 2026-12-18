import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ZStack {
        NavigationSplitView {
            SidebarView()
                .appLayoutDirection()
                .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 360)
        } detail: {
            VStack(spacing: 0) {
                switch model.status {
                case let .loading(message):
                    ProgressView(tr(message)).frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .failed(message):
                    ContentUnavailableView {
                        Label(tr("Couldn't load the mushaf"), systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button(tr("Try Again")) { Task { await model.bootstrap() } }
                    }
                case .ready:
                    Group {
                        switch model.mode {
                        case .mushaf: MushafReader()
                        case .text: TextModeView().appLayoutDirection()
                        }
                    }
                    // Another device's reading position, just above the dock.
                    .overlay(alignment: .bottom) { SyncedPositionOffer().appLayoutDirection().padding(.bottom, 12) }
                    // Floating MK Glass controls; the page background continues underneath them.
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 10) {
                            PageSlider()
                            AudioBar()
                        }
                        .appLayoutDirection()
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                        .padding(.top, 6)
                    }
                }
            }
            // Keeps the reading area (and its glass dock) from being squeezed below what the dock needs.
            .frame(minWidth: 460)
            .overlay(alignment: .top) {
                if let update = model.updates.available, !model.showDedication {
                    UpdateBanner(update: update).appLayoutDirection().padding(.top, 10)
                }
            }
            .inspector(isPresented: $model.showInspector) {
                AyahInspector()
                    .appLayoutDirection()
                    .inspectorColumnWidth(min: 280, ideal: 360, max: 520)
            }
        }
        .navigationTitle(model.showDedication ? "" : model.status == .ready ? model.pageTitle(model.page) : tr("Mushaf"))
        .navigationSubtitle(model.status == .ready && !model.showDedication
            ? "\(tr("Juz' %d", model.juz(for: model.page))) · \(AppModel.quarterLabel(model.quarterIndex(for: model.page)))" : "")
        // Hiding the window toolbar here changes safe areas mid-layout and can crash AppKit on macOS 26,
        // so the toolbar stays and only its items are left out while the opening page shows.
        .toolbar { if !model.showDedication { toolbar } }
        .onChange(of: model.audio.current) { _, key in
            if let key {
                model.go(to: key, select: false)
                model.remember(key, listening: true)
            }
        }
        .onOpenURL { model.handle($0) }
        .sheet(isPresented: Binding(get: { model.showHelp }, set: { model.showHelp = $0 })) { HelpView().appLayoutDirection() }
        .sheet(isPresented: Binding(get: { model.showPagesChoice }, set: { model.showPagesChoice = $0 })) { PagesChoiceView() }
        .sheet(isPresented: $model.showSync) { SyncSheet().appLayoutDirection() }
        .sheet(isPresented: $model.showMemorise) {
            MemoriseScreen(memo: model.memo, surahName: { model.surahName($0) }, startPage: { model.startPage(sura: $0) },
                           go: { model.go(to: $0) }, close: { model.showMemorise = false })
                .frame(minWidth: 520, minHeight: 600)
                .appLayoutDirection()
        }
        .sheet(isPresented: Binding(get: { model.shareCardKey != nil }, set: { if !$0 { model.shareCardKey = nil } })) {
            if let key = model.shareCardKey { ShareCardSheet(key: key).appLayoutDirection() }
        }
        .onChange(of: model.translationID) { _, id in Task { await model.text.ensure(id) } }
        .onChange(of: model.tafsirID) { _, id in Task { await model.text.ensure(id, sura: model.selected?.sura) } }

            if model.showDedication {
                DedicationView(onContinue: { begin(resume: true) },
                               onListen: { begin(resume: true, listen: true) },
                               onStartOver: { begin(startOver: true) })
                    .appLayoutDirection()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .tint(Color.appAccent)
        // Right-to-left is applied per pane (.appLayoutDirection()), not here: on the NavigationSplitView root it
        // makes AppKit (macOS 26) loop on split-view minimum sizes and abort.
        .environment(\.locale, Locale(identifier: Localizer.shared.language.rawValue))
    }

    /// Leaves the opening page where reading stopped (or at the first page), reciting on if asked.
    private func begin(resume: Bool = false, listen: Bool = false, startOver: Bool = false) {
        withAnimation(.easeInOut(duration: 0.5)) { model.showDedication = false }
        if startOver { model.go(to: 1) }
        if resume { model.resume(listen: listen) }
        // First run: offer to install the pages (they are not shipped in the app).
        if !model.pageStore.isInstalled, !UserDefaults.standard.bool(forKey: "pagesChoiceMade") {
            model.showPagesChoice = true
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            // Arabic books open right-to-left: "next" sits on the left, whatever the UI language.
            HStack(spacing: 4) {
                Button { model.turn(forward: true) } label: { Image(systemName: "chevron.left") }
                    .help(tr("Next page"))
                    .disabled(model.page >= Quran.pageCount - (model.dualPage ? 1 : 0))
                PageField()
                Button { model.turn(forward: false) } label: { Image(systemName: "chevron.right") }
                    .help(tr("Previous page"))
                    .disabled(model.page <= (model.dualPage ? 2 : 1))
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        ToolbarItem(placement: .principal) {
            Picker(tr("Mode"), selection: Binding(get: { model.mode }, set: { model.mode = $0 })) {
                ForEach(ReadingMode.allCases) { Text(tr($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Toggle(isOn: Binding(get: { model.dualPage }, set: { model.dualPage = $0 })) {
                Image(systemName: "book.pages")
            }
            .help(tr("Two-page spread"))
            // As on the iPhone: a palette that colours each subject or story on the page.
            Toggle(isOn: Binding(get: { model.showSubjects }, set: { model.showSubjects = $0 })) {
                Image(systemName: model.showSubjects ? "paintpalette.fill" : "paintpalette")
            }
            .help(tr("Subjects"))
            MemoriseMenu()
            DisplayButton()
            Menu {
                ForEach(AppLanguage.allCases) { lang in
                    Button { model.setLanguage(lang) } label: {
                        if lang == Localizer.shared.language { Label(lang.nativeName, systemImage: "checkmark") } else { Text(lang.nativeName) }
                    }
                }
            } label: { Image(systemName: "globe") }
            .help(tr("Language"))
            Button { model.library.toggleBookmark(model.page) } label: {
                Image(systemName: model.library.isBookmarked(model.page) ? "bookmark.fill" : "bookmark")
            }
            .help(tr("Bookmark this page"))
            Button { model.showInspector.toggle() } label: { Image(systemName: "sidebar.right") }
                .help(tr("Translation, tafsir and notes"))
        }
    }
}

/// Memorisation, in the toolbar: hide the words (numbers kept), hints, dimming, mistakes, record and compare,
/// and the surahs and khatmah screen.
private struct MemoriseMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let memo = model.memo
        Menu {
            MemoriseCommands()
        } label: {
            Image(systemName: memo.hideWords ? "eye.slash.fill" : "brain.head.profile")
        }
        .help(tr("Memorisation"))
        .disabled(model.mode != .mushaf)
    }
}

/// The memorisation items, in the toolbar menu and the Memorise menu of the menu bar.
struct MemoriseCommands: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var memo = model.memo
        let ayahs = model.visiblePages.flatMap { model.db?.ayahs(page: $0) ?? [] }
        Toggle(tr("Hide the words"), isOn: $memo.hideWords)
            .keyboardShortcut("h", modifiers: [.command, .shift])
        Group {
            Button(tr("Reveal the next word")) { if let db = model.db { memo.revealNextInView(ayahs, db: db) } }
                .keyboardShortcut(.return, modifiers: [.command])
            Button(tr("Show the whole page")) { if let db = model.db { memo.revealAll(true, ayahs: ayahs, db: db) } }
            Button(tr("Hide them all again")) { if let db = model.db { memo.revealAll(false, ayahs: ayahs, db: db) } }
            Toggle(tr("First word as a hint"), isOn: $memo.hintFirstWord)
        }
        .disabled(!memo.hideWords)
        Divider()
        Toggle(tr("Dim the other verses while reciting"), isOn: $memo.dimOthers)
        Toggle(tr("Mark mistakes"), isOn: $memo.markMistakes)
        Button(tr("Clear the mistakes on these pages")) { memo.clearMistakes(ayahs: ayahs) }
            .disabled(!ayahs.contains { k in memo.mistakes.contains { $0.key == k } })
        Divider()
        let rec = model.recorder
        Button(rec.recording ? tr("Stop recording") : tr("Record my recitation")) { Task { await rec.toggleRecording() } }
        Button(tr("Compare with the reciter")) {
            let from = model.selected ?? ayahs.first
            rec.play { if let from { model.audio.play(from: from) } }
        }
        .disabled(!rec.hasRecording || rec.recording)
        Divider()
        Button(tr("Surahs Memorised and Khatmah…")) { model.showMemorise = true }
    }
}

private struct PageField: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""

    var body: some View {
        TextField("Page", text: $text)
            .frame(width: 52)
            .multilineTextAlignment(.center)
            .onSubmit { if let p = Int(text) { model.go(to: p) } else { text = "\(model.page)" } }
            .onAppear { text = "\(model.page)" }
            .onChange(of: model.page) { _, p in text = "\(p)" }
            .help(tr("Go to page (1–604)"))
    }
}

/// Context-menu items shared by the page view and the translation list.
struct AyahMenu: View {
    @Environment(AppModel.self) private var model
    let key: AyahKey

    var body: some View {
        Text(tr("%@ — Ayah %d", model.surahTitle(key.sura), key.ayah))
        Button(tr("Play From Here")) { model.selected = key; model.audio.play(from: key) }
        Button(tr("Play This Ayah Only")) { model.selected = key; model.audio.play(from: key, to: key) }
        Menu(tr("Memorisation Range")) {
            Button(tr("Set as Range Start")) { model.audio.rangeStart = key; model.audio.rangeEnd = max(model.audio.rangeEnd ?? key, key) }
            Button(tr("Set as Range End")) { model.audio.rangeEnd = key; if model.audio.rangeStart.map({ $0 > key }) ?? true { model.audio.rangeStart = key } }
            Button(tr("Play Range")) { model.audio.playRange() }.disabled(model.audio.rangeStart == nil)
        }
        Divider()
        Button(tr("Translation")) { model.showText(.translation, for: key) }
        Button(tr("Tafsir")) { model.showText(.tafsir, for: key) }
        Button(model.library.notes[key] == nil ? "Add Note…" : "Edit Note…") { model.showText(.note, for: key) }
        Divider()
        Button(tr("Copy Arabic Text")) { model.copyArabic(key) }
            .disabled(model.text.text(Edition.arabic.id, key) == nil)
        Button(tr("Copy with Translation")) { model.copyWithTranslation(key) }
            .disabled(model.text.text(Edition.arabic.id, key) == nil)
        Button(tr("Share as Image…")) { model.shareCardKey = key }
            .disabled(model.text.text(Edition.arabic.id, key) == nil)
        ShareLink(tr("Share…"), item: model.shareText(key), subject: Text(model.citation(key)))
        if let page = model.db?.page(of: key) {
            Button(model.library.isBookmarked(page) ? tr("Remove Page Bookmark") : tr("Bookmark Page %d", page)) {
                model.library.toggleBookmark(page)
            }
        }
    }
}

/// The original's brightness window plus page theme and swipe settings.
private struct DisplayButton: View {
    @Environment(AppModel.self) private var model
    @State private var shown = false

    var body: some View {
        @Bindable var model = model
        Button { shown.toggle() } label: { Image(systemName: "textformat.size") }
            .help(tr("Page appearance"))
            .popover(isPresented: $shown, arrowEdge: .bottom) {
                Form {
                    Picker(tr("Pages"), selection: $model.theme) {
                        ForEach(PageTheme.allCases) { Text(tr($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    LabeledContent(tr("Brightness")) {
                        HStack {
                            Image(systemName: "sun.min")
                            Slider(value: $model.brightness, in: 0.35...1)
                            Image(systemName: "sun.max")
                        }
                    }
                    Toggle(tr("Swipe to turn pages"), isOn: $model.swipeEnabled)
                    Toggle(tr("Subjects"), isOn: $model.showSubjects)
                    Toggle(tr("The name of Allah in black"), isOn: Bindable(model.memo).allahBlack)
                        .disabled(model.theme != .coloured)
                    LabeledContent(tr("Pages")) {
                        if model.pageStore.isInstalled {
                            HStack {
                                Label(tr("Installed"), systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                                Button(tr("Remove")) { model.pageStore.remove() }
                            }
                        } else {
                            HStack {
                                Label(tr("Online"), systemImage: "icloud").foregroundStyle(.secondary)
                                Button(tr("Download")) { shown = false; model.showPagesChoice = true }
                            }
                        }
                    }
                    Toggle(tr("Two-page spread"), isOn: $model.dualPage)
                    LabeledContent(tr("Sync between devices")) {
                        HStack {
                            Text(syncStatus(model.sync)).foregroundStyle(.secondary).lineLimit(1)
                            Button(model.sync.enabled ? tr("Manage") : tr("Set Up")) { shown = false; model.showSync = true }
                        }
                    }
                    Section(tr("Reminders")) {
                        Toggle(tr("Surat Al-Kahf on Fridays"), isOn: Bindable(model.reminder).enabled)
                        DatePicker(tr("Time"), selection: Bindable(model.reminder).time, displayedComponents: .hourAndMinute)
                            .disabled(!model.reminder.enabled)
                    }
                    #if !APPSTORE
                    Section(tr("Download Mushaf")) {
                        ForEach(Remote.downloads.indices, id: \.self) { i in
                            let d = Remote.downloads[i]
                            Link(destination: d.url) { Label(tr(d.title), systemImage: d.icon) }
                        }
                    }
                    #endif
                }
                .formStyle(.grouped)
                .frame(width: 340)
            }
    }
}

/// Jump bar (the original's page slider): page 1 sits on the right, like the book.
struct PageSlider: View {
    @Environment(AppModel.self) private var model
    @State private var dragValue: Double?

    var body: some View {
        let shown = Int(dragValue ?? Double(model.page))
        // Constant, small minimum width: the label truncates (see AudioBar for why this matters).
        HStack(spacing: 12) {
            Text(label(for: shown))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(minWidth: 0, maxWidth: 300, alignment: .leading)
                .layoutPriority(-1)
            scrubber.frame(minWidth: 80)
        }
        .padding(.horizontal, 18)
        .frame(height: 34)
        .glassEffect(.regular, in: Capsule())
    }

    private var scrubber: some View {
        PageScrubber(value: dragValue ?? Double(model.page),
                     onChange: { dragValue = $0 },
                     onEnd: { if let v = dragValue { model.go(to: Int(v)) }; dragValue = nil })
    }

    private func label(for page: Int) -> String {
        let sura = model.firstAyah(on: page).map { model.surahName($0.sura) } ?? ""
        return "\(tr("Page %d", page)) · \(sura) · \(tr("Juz' %d", model.juz(for: page))) · \(AppModel.quarterLabel(model.quarterIndex(for: page)))"
    }
}

/// SwiftUI page scrubber: page 1 at the right edge, like the book. Drawn by hand rather than with
/// Slider, whose AppKit control loops on layout in this window when linked against macOS 26.
private struct PageScrubber: View {
    let value: Double
    let onChange: (Double) -> Void
    let onEnd: () -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let fraction = (value - 1) / Double(Quran.pageCount - 1)
            let x = w - CGFloat(fraction) * w          // right-to-left
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12)).frame(height: 5)
                Capsule().fill(Color.appAccent.opacity(0.85))
                    .frame(width: max(w - x, 0), height: 5)
                    .offset(x: x)
                Circle()
                    .fill(.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .glassEffect(.regular.interactive(), in: Circle())
                    .offset(x: min(max(x - 8, 0), w - 16))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let f = Double(1 - min(max(g.location.x / w, 0), 1))
                    onChange((1 + f * Double(Quran.pageCount - 1)).rounded())
                }
                .onEnded { _ in onEnd() })
        }
        .frame(height: 20)
        // Positions are computed right-to-left by hand; don't let an Arabic environment mirror them again.
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    private let tips: [(String, String)] = [
        ("hand.tap", "Click an ayah to select it and see its translation, tafsir and note. Double-click to recite from it."),
        ("contextualmenu.and.cursorarrow", "Right-click an ayah for the menu: play, memorisation range, translation, tafsir, note, copy and share."),
        ("bookmark", "Tap the tassel at the top of a page to bookmark it. Tap it again to remove the bookmark."),
        ("arrow.left.arrow.right", "Use the ← → keys, the toolbar arrows, a two-finger swipe, or click and drag the page with the mouse to turn pages. Swiping can be turned off under Page Appearance."),
        ("slider.horizontal.below.rectangle", "Drag the slider below the page to jump anywhere; it shows the surah, juz' and hizb."),
        ("repeat", "In the recitation options, repeat each ayah or the whole selection (up to ∞) and pick a stopping point with Play To."),
        ("note.text", "Notes appear as yellow tabs in the page margin. Export them with your bookmarks from the File menu, as HTML, JSON or by email."),
        ("magnifyingglass", "The Search tab finds words in the Arabic text, with or without diacritics, or in the translation."),
        ("link", "Links like mushaf://ayah/2/255 or mushaf://page/50 open the app at that place."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Using Mushaf")).font(.title2.bold())
            ForEach(tips, id: \.1) { icon, text in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: icon).frame(width: 22).foregroundStyle(.tint)
                    Text(tr(text)).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack { Spacer(); Button(tr("Done")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24)
        .frame(width: 520)
    }
}

/// "Mushaf 1.11 is available": download the new DMG, dismiss for now, or skip that version.
private struct UpdateBanner: View {
    @Environment(AppModel.self) private var model
    let update: UpdateChecker.Update

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.app").font(.title3).foregroundStyle(Color.appAccent)
            Text(tr("Mushaf %@ is available. You have %@.", update.version, UpdateChecker.currentVersion ?? ""))
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(tr("Skip This Version")) { model.updates.skip() }
            Button(tr("Later")) { model.updates.dismiss() }
            Button(tr("Download Update")) { model.updates.download() }
                .buttonStyle(.glassProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: 720)
        .glassEffect(.regular, in: Capsule())
        .padding(.horizontal, 20)
    }
}
