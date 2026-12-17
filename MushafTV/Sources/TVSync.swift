import SwiftUI

/// A reading position from another device that is newer than this one's: offered, never forced on the reader.
struct SyncedPosition: Equatable {
    let page: Int
    let ayah: AyahKey?
}

/// Sync on Apple TV and Apple Vision Pro, in the format the other apps use (SyncCore.swift, shared with the Mac).
/// Synced here: bookmarks, the reading position (offered), language, translation, tafsir, reciter, page style and
/// text display, subject colours. Notes and swipe, which these apps don't have, pass through untouched.
@MainActor
final class TVSyncTarget: SyncTarget {
    unowned let model: TVModel
    init(model: TVModel) { self.model = model }

    func snapshot() -> [String: JSONValue] {
        var s: [String: JSONValue] = [:]
        // No creation date or title here: the other devices keep theirs.
        for page in model.bookmarks { s["bm/\(page)"] = .object([:]) }
        var pos: [String: JSONValue] = ["page": .int(Int64(model.page)), "listening": .bool(model.lastListening)]
        if let ayah = model.lastAyah { pos["ayah"] = .string(ayah.description) }
        s["pos"] = .object(pos)
        s["set/language"] = .string(Localizer.shared.language.rawValue)
        s["set/translation"] = .string(model.translationID)
        s["set/tafsir"] = .string(model.tafsirID)
        s["set/reciter"] = .string(model.audio.reciter)
        s["set/theme"] = .string(model.style.rawValue.lowercased())
        s["set/study"] = .string(model.display.rawValue.lowercased())
        s["set/subjects"] = .bool(model.showSubjects)
        return s
    }

    func stamps() -> [String: Int64] { [:] }

    func apply(_ changed: SyncItems) {
        var settings: [String: JSONValue] = [:]
        for (key, item) in changed {
            if key.hasPrefix("bm/") {
                guard let page = Int(key.dropFirst(3)), (1...Quran.pageCount).contains(page) else { continue }
                model.syncBookmark(page, present: !item.deleted)
            } else if key == "pos", !item.deleted {
                if let page = item.value?["page"]?.intValue, (1...Quran.pageCount).contains(page) {
                    model.offerPosition(SyncedPosition(page: page,
                                                       ayah: item.value?["ayah"]?.stringValue.flatMap(AyahKey.init(string:))))
                }
            } else if key.hasPrefix("set/"), !item.deleted, let v = item.value {
                settings[String(key.dropFirst(4))] = v
            }
        }
        guard !settings.isEmpty else { return }
        // The language first: changing it also picks that language's default translation and tafsir.
        if let code = settings["language"]?.stringValue, let language = AppLanguage(rawValue: code) { model.setLanguage(language) }
        if let r = settings["reciter"]?.stringValue, AudioController.reciters.contains(where: { $0.id == r }) { model.audio.reciter = r }
        if let id = settings["translation"]?.stringValue, Edition.translations.contains(where: { $0.id == id }) { model.translationID = id }
        if let id = settings["tafsir"]?.stringValue, Edition.tafsirs.contains(where: { $0.id == id }) { model.tafsirID = id }
        if let s = settings["theme"]?.stringValue, let style = PageStyle.allCases.first(where: { $0.rawValue.lowercased() == s }) {
            model.style = style
        }
        if let s = settings["study"]?.stringValue, let d = TextDisplay.allCases.first(where: { $0.rawValue.lowercased() == s }) {
            model.display = d
        }
        if let on = settings["subjects"]?.boolValue { model.showSubjects = on }
    }
}

/// "On · Synced 3 min ago", or why the last round failed.
@MainActor
func syncStatus(_ sync: SyncService) -> String {
    guard sync.enabled else { return t("Off") }
    if let error = sync.error { return "\(t("On")) · \(t(error))" }
    guard let last = sync.lastSynced else { return "\(t("On")) · \(t("Syncing…"))" }
    let minutes = Int(Date().timeIntervalSince(last) / 60)
    return "\(t("On")) · \(minutes < 1 ? t("Synced just now") : t("Synced %d min ago", minutes))"
}

/// Settings ▸ Sync between devices: start with a new code or one from another device, show the code, turn it off.
struct SyncSettingsView: View {
    @Environment(TVModel.self) private var model
    @State private var typed = ""
    @State private var problem: String?
    @State private var confirmOff = false
    @State private var offFailed = false

    private var sync: SyncService { model.sync }

    var body: some View {
        List {
            if let code = sync.code {
                Section {
                    Text(code)
                        .font(.system(size: 44, weight: .semibold, design: .monospaced))
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.vertical, 12)
                } header: {
                    Text(t("Your sync code"))
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(t("To sync another device, choose Sync between devices there (in Settings on a phone, tablet or Apple TV, in the File menu on a Mac), then I Have a Code, and enter these six words."))
                        Text(t("Keep the code private: anyone who has it can see your synced notes and bookmarks."))
                    }
                }
                Section {
                    LabeledContent(t("Sync"), value: syncStatus(sync))
                    Button(t("Sync Now")) { Task { await sync.syncNow() } }.disabled(sync.busy)
                    Button(t("Turn Off")) { confirmOff = true }
                }
            } else {
                Section {
                    Button(t("Start Sync")) { Task { await sync.turnOn(SyncCode.new()) } }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(t("Keep your bookmarks, notes, reading position and settings the same on your phone, tablet and computer."))
                        Text(t("No account: a private six-word code links your devices."))
                        Text(t("Encrypted on your device: the server cannot read your notes."))
                        Text(t("Off until you turn it on, and you can turn it off at any time."))
                    }
                }
                Section {
                    TextField(t("six words"), text: $typed)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit(join)
                    Button(t("Sync"), action: join).disabled(sync.busy || typed.isEmpty)
                } header: {
                    Text(t("I Have a Code"))
                } footer: {
                    Text(problem ?? t("Enter the sync code shown on your other device."))
                        .foregroundStyle(problem == nil ? TV.muted : .red)
                }
            }
        }
        .navigationTitle(t("Sync between devices"))
        .confirmationDialog(t("Turn off sync?"), isPresented: $confirmOff, titleVisibility: .visible) {
            Button(t("Turn Off")) { turnOff(erase: false) }
            Button(t("Turn Off and Erase"), role: .destructive) { turnOff(erase: true) }
            Button(t("Cancel"), role: .cancel) {}
        } message: {
            Text(t("This device keeps its bookmarks, notes and settings. To also remove the synced copy from the server, choose Turn Off and Erase: other devices using this code then stop syncing too."))
        }
        .alert(t("Could not reach the sync server"), isPresented: $offFailed) { Button(t("OK")) {} }
    }

    private func join() {
        Task {
            let ok = await sync.turnOn(typed)
            problem = ok ? nil : t("Enter the six words exactly as your other device shows them")
            if ok { typed = "" }
        }
    }

    private func turnOff(erase: Bool) {
        Task {
            do { try await sync.turnOff(erase: erase) } catch { offFailed = true }
        }
    }
}

extension View {
    /// "Your other device is on page 42": Go opens it, Dismiss leaves the reader where it is.
    func syncedPositionOffer(_ model: TVModel) -> some View {
        alert(model.offeredPosition.map { t("Your other device is on page %d", $0.page) } ?? "",
              isPresented: Binding(get: { model.offeredPosition != nil }, set: { if !$0 { model.takeOfferedPosition(open: false) } })) {
            Button(t("Go")) { model.takeOfferedPosition() }
            Button(t("Dismiss"), role: .cancel) { model.takeOfferedPosition(open: false) }
        }
    }
}
