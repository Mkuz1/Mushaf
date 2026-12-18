import SwiftUI

/// The tablet's Recitation dialog: reciter, how far to play, and the repeats, for memorising.
struct RecitationSheet: View {
    @Environment(TVModel.self) private var model
    let close: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        ReciterList()
                    } label: {
                        LabeledContent(t("Reciter"), value: model.reciterName)
                    }
                    Picker(t("Play"), selection: Binding(get: { model.audio.scope }, set: { model.setScope($0) })) {
                        ForEach(AudioController.Scope.allCases) { Text(t($0.rawValue)).tag($0) }
                    }
                    Picker(t("Repeat each ayah"), selection: Binding(get: { model.audio.verseRepeat },
                                                                     set: { model.audio.verseRepeat = $0 })) {
                        ForEach(AudioController.repeatChoices, id: \.self) { Text(AudioController.repeatLabel($0)).tag($0) }
                    }
                    Picker(t("Repeat selection"), selection: Binding(get: { model.audio.rangeRepeat },
                                                                     set: { model.audio.rangeRepeat = $0 })) {
                        ForEach(AudioController.repeatChoices, id: \.self) { Text(AudioController.repeatLabel($0)).tag($0) }
                    }
                }
                Section {
                    if model.audio.isActive {
                        Button(t("Stop recitation")) { model.audio.stop(); close() }
                    } else {
                        Button(t("Recite from this page")) { model.reciteFromPage(); close() }
                    }
                }
            }
            .navigationTitle(t("Recitation"))
            .visionCloseButton(close)
        }
    }
}

struct ReciterList: View {
    @Environment(TVModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(AudioController.reciters) { r in
            Button {
                let playing = model.audio.current
                model.audio.reciter = r.id
                if let playing { model.audio.play(from: playing) }
                dismiss()
            } label: {
                HStack {
                    Text(r.localizedName)
                    Spacer()
                    if r.id == model.audio.reciter { Image(systemName: "checkmark") }
                }
            }
        }
        .navigationTitle(t("Reciter"))
    }
}

/// Language, page style, two pages, the translation and tafsir, the remote guide and the opening page.
struct SettingsSheet: View {
    @Environment(TVModel.self) private var model
    let showHelp: () -> Void
    let close: () -> Void

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Section {
                    Picker(t("Language"), selection: Binding(get: { Localizer.shared.language },
                                                             set: { model.setLanguage($0) })) {
                        ForEach(AppLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }
                    Picker(t("Page style"), selection: $model.style) {
                        ForEach(PageStyle.allCases) { Text(t($0.rawValue)).tag($0) }
                    }
                    Toggle(t("Two pages side by side"), isOn: $model.dualPage)
                    Toggle(t("Colour each subject"), isOn: $model.showSubjects)
                    Toggle(tr("The name of Allah in black"), isOn: Bindable(model.memo).allahBlack)
                }
                Section {
                    Picker(t("Translation"), selection: $model.translationID) {
                        ForEach(Edition.translations) { Text($0.title).tag($0.id) }
                    }
                    Picker(t("Tafsir"), selection: $model.tafsirID) {
                        ForEach(Edition.tafsirs) { Text($0.title).tag($0.id) }
                    }
                }
                Section {
                    NavigationLink {
                        SyncSettingsView()
                    } label: {
                        LabeledContent(t("Sync between devices"), value: syncStatus(model.sync))
                    }
                }
                Section {
                    Button(t(Device.isVision ? "Help" : "How to use the remote")) { showHelp() }
                    Button(t("Opening page")) {
                        model.showDedication = true
                        close()
                    }
                } footer: {
                    Text(t("Version %@", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                }
            }
            .navigationTitle(t("Settings"))
            .visionCloseButton(close)
        }
    }
}

/// How to use the Siri Remote: shown once after the opening page, and from the title bar and the settings.
struct HelpView: View {
    let close: () -> Void
    @FocusState private var buttonFocused: Bool

    private struct Item: Identifiable {
        let icon: String, title: String, text: String
        var id: String { title }
        init(_ icon: String, _ title: String, _ text: String) { self.icon = icon; self.title = title; self.text = text }
    }

    private let items: [Item] = Device.isVision ? HelpView.visionItems : HelpView.remoteItems

    private static let remoteItems: [Item] = [
        Item("arrow.left.arrow.right", "Turn the pages",
         "On the pages, swipe or press left and right. Left goes forward, as in a printed mushaf."),
        Item("hand.tap", "Choose a verse",
         "Click the pages to select a verse, then swipe left and right to move from verse to verse. Click again for its options: recite from it, translation, tafsir. Back stops selecting."),
        Item("playpause", "Listen",
         "Play/Pause recites from the page, or from the selected verse, and pauses. The verse being recited is highlighted and the pages turn with it."),
        Item("arrow.up", "The top bar and the side menu",
         "Swipe up for the top bar: pages, translation and tafsir, bookmark, two pages, full screen, settings and this help. From its first button, swipe down into the side menu: surahs, juz and bookmarks."),
        Item("arrow.down", "The player",
         "Swipe down from the pages for the player: previous and next verse, play, and the recitation options (reciter, range and repeats)."),
        Item("arrow.uturn.backward", "Back",
         "Back closes a panel or a menu, and leaves full screen. On the pages, it returns to the Apple TV Home screen."),
    ]

    /// Apple Vision Pro: look at something and pinch your fingers together to tap it.
    private static let visionItems: [Item] = [
        Item("hand.draw", "Turn the pages",
         "Look at the pages, pinch and swipe right to go forward, as in a printed mushaf, or left to go back. The arrows in the top bar turn the pages too."),
        Item("hand.tap", "Choose a verse",
         "Look at a verse and pinch: it is highlighted, with its options: recite from it, translation, tafsir and bookmark. Pinch beside the text to stop selecting."),
        Item("play.circle", "Listen",
         "Play in the player recites from the page, or from the selected verse. The verse being recited is highlighted and the pages turn with it."),
        Item("sidebar.leading", "The top bar and the side menu",
         "The top bar has the pages, translation and tafsir, bookmark, two pages, full screen, settings and this help. The side menu lists the surahs, the juz and your bookmarks."),
        Item("slider.horizontal.3", "Recitation options",
         "In the player: previous and next verse, and the recitation options (reciter, range and repeats)."),
        Item("arrow.up.left.and.arrow.down.right", "The window",
         "Drag the bar below the window to move it, and its corner to make it bigger. In full screen, the button at the top right brings the menus back."),
    ]

    var body: some View {
        ZStack {
            LinearGradient(colors: [TV.emerald, TV.emeraldDeep], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 30) {
                HStack(spacing: 18) {
                    Image(systemName: Device.isVision ? "eye" : "appletvremote.gen4").font(.system(size: 54)).foregroundStyle(TV.gold)
                    Text(t(Device.isVision ? "Using Apple Vision Pro" : "Using the Siri Remote")).font(.system(size: 52, weight: .bold)).foregroundStyle(TV.gold)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 40), GridItem(.flexible(), spacing: 40)],
                          alignment: .leading, spacing: 34) {
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: 22) {
                            Image(systemName: item.icon)
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(TV.emeraldDeep)
                                .frame(width: 72, height: 72)
                                .background(Circle().fill(TV.primary))
                            VStack(alignment: .leading, spacing: 8) {
                                Text(t(item.title)).font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                                Text(t(item.text)).font(.system(size: 23)).foregroundStyle(.white.opacity(0.8))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Button(action: close) {
                    Text(t("Got it")).font(.system(size: 28, weight: .bold)).padding(.horizontal, 40)
                }
                .buttonStyle(GoldButtonStyle())
                .focused($buttonFocused)
            }
            .padding(.horizontal, 90)
        }
        .onAppear { buttonFocused = true }
    }
}

/// The opening page's gold button.
struct GoldButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { GoldBody(configuration: configuration) }

    struct GoldBody: View {
        let configuration: ButtonStyle.Configuration
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .foregroundStyle(TV.emeraldDeep)
                .padding(.vertical, 18)
                .padding(.horizontal, 30)
                .background(Capsule().fill(LinearGradient(colors: [TV.gold, Color(red: 0.98, green: 0.88, blue: 0.62), TV.gold],
                                                          startPoint: .leading, endPoint: .trailing)))
                .overlay(Capsule().strokeBorder(.white, lineWidth: focused ? 4 : 0))
                .scaleEffect(focused ? 1.08 : 1)
                .shadow(color: .black.opacity(focused ? 0.5 : 0.2), radius: focused ? 16 : 6, y: 6)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

/// Memorisation: hide the words (the remote's click reveals the next one), hints, dimming, and on Vision Pro
/// mistakes and record and compare; then the surahs memorised and the khatmah plan (MemoriseScreen).
struct MemoriseSheet: View {
    @Environment(TVModel.self) private var model
    let close: () -> Void

    var body: some View {
        @Bindable var memo = model.memo
        let ayahs = model.visiblePages.flatMap { model.db?.ayahs(page: $0) ?? [] }
        MemoriseScreen(memo: memo, surahName: { model.surahName($0) }, startPage: { model.startPage(sura: $0) },
                       go: { model.mode = .mushaf; model.go(to: $0) }, close: close) {
            Section {
                Toggle(tr("Hide the words"), isOn: $memo.hideWords)
                if memo.hideWords {
                    Toggle(tr("First word as a hint"), isOn: $memo.hintFirstWord)
                    Button(tr("Show the whole page")) {
                        if let db = model.db { memo.revealAll(true, ayahs: ayahs, db: db) }
                        close()
                    }
                    Button(tr("Hide them all again")) {
                        if let db = model.db { memo.revealAll(false, ayahs: ayahs, db: db) }
                        close()
                    }
                }
                Toggle(tr("Dim the other verses while reciting"), isOn: $memo.dimOthers)
                Toggle(tr("The name of Allah in black"), isOn: $memo.allahBlack)
            }
            #if !os(tvOS)
            Section {
                Toggle(tr("Mark mistakes"), isOn: $memo.markMistakes)
                if ayahs.contains(where: { k in memo.mistakes.contains { $0.key == k } }) {
                    Button(tr("Clear the mistakes on these pages")) { memo.clearMistakes(ayahs: ayahs) }
                }
                let rec = model.recorder
                Button(rec.recording ? tr("Stop recording") : tr("Record my recitation")) {
                    Task { await rec.toggleRecording() }
                }
                Button(tr("Compare with the reciter")) {
                    let from = model.selected ?? ayahs.first
                    rec.play { if let from { model.audio.play(from: from) } }
                    close()
                }
                .disabled(!rec.hasRecording || rec.recording)
            }
            #endif
        }
    }
}
