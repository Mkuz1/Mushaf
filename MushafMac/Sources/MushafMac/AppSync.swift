import AppKit
import SwiftUI

/// A reading position from another device that is newer than this one's: offered, never forced on the reader.
struct SyncedPosition: Equatable {
    let page: Int
    let ayah: AyahKey?
}

/// Connects sync to the app: what it holds, and how changes from other devices come in. Settings that follow the
/// reader to every device: language, translation, tafsir, reciter, theme, study display, swipe and subject colours.
/// Screen-specific ones (two pages, brightness) and reminders stay on each device.
@MainActor
final class AppSyncTarget: SyncTarget {
    unowned let model: AppModel
    init(model: AppModel) { self.model = model }

    private static let iso = ISO8601DateFormatter()

    func snapshot() -> [String: JSONValue] {
        let library = model.library
        var s: [String: JSONValue] = [:]
        for b in library.bookmarks {
            var v: [String: JSONValue] = ["created": .string(Self.iso.string(from: b.created))]
            if let title = b.title { v["title"] = .string(title) }
            s["bm/\(b.page)"] = .object(v)
        }
        for (key, note) in library.notes { s["note/\(key)"] = .object(["text": .string(note.text)]) }
        var pos: [String: JSONValue] = ["page": .int(Int64(library.lastPage)), "listening": .bool(model.lastListening)]
        if let ayah = model.lastAyah { pos["ayah"] = .string(ayah.description) }
        s["pos"] = .object(pos)
        s["set/language"] = .string(Localizer.shared.language.rawValue)
        s["set/translation"] = .string(model.translationID)
        s["set/tafsir"] = .string(model.tafsirID)
        s["set/reciter"] = .string(model.audio.reciter)
        s["set/theme"] = .string(model.theme.rawValue.lowercased())
        s["set/study"] = .string(model.studyDisplay.rawValue.lowercased())
        s["set/swipe"] = .bool(model.swipeEnabled)
        s["set/subjects"] = .bool(model.showSubjects)
        return s
    }

    func stamps() -> [String: Int64] {
        Dictionary(uniqueKeysWithValues: model.library.notes.map {
            ("note/\($0.key)", Int64($0.value.updated.timeIntervalSince1970 * 1000))
        })
    }

    func apply(_ changed: SyncItems) {
        let library = model.library
        var libraryChanged = false
        var settings: [String: JSONValue] = [:]
        for (key, item) in changed {
            let v = item.value
            if key.hasPrefix("bm/") {
                guard let page = Int(key.dropFirst(3)), (1...Quran.pageCount).contains(page) else { continue }
                library.syncBookmark(page, present: !item.deleted, title: v?["title"]?.stringValue,
                                     created: v?["created"]?.stringValue.flatMap(Self.iso.date(from:)))
                libraryChanged = true
            } else if key.hasPrefix("note/") {
                guard let ayah = AyahKey(string: String(key.dropFirst(5))) else { continue }
                let text = v?["text"]?.stringValue
                if !item.deleted && text == nil { continue }
                library.syncNote(ayah, text: item.deleted ? nil : text,
                                 updated: Date(timeIntervalSince1970: Double(item.t) / 1000))
                libraryChanged = true
            } else if key == "pos", !item.deleted {
                if let page = v?["page"]?.intValue, (1...Quran.pageCount).contains(page) {
                    model.offerPosition(SyncedPosition(page: page, ayah: v?["ayah"]?.stringValue.flatMap(AyahKey.init(string:))))
                }
            } else if key.hasPrefix("set/"), !item.deleted, let v {
                settings[String(key.dropFirst(4))] = v
            }
        }
        if libraryChanged { library.saveSynced() }
        applySettings(settings)
    }

    private func applySettings(_ s: [String: JSONValue]) {
        guard !s.isEmpty else { return }
        // The language first: changing it also picks that language's default translation and tafsir.
        if let code = s["language"]?.stringValue, let language = AppLanguage(rawValue: code) { model.setLanguage(language) }
        if let r = s["reciter"]?.stringValue, AudioController.reciters.contains(where: { $0.id == r }) { model.audio.reciter = r }
        if let t = s["translation"]?.stringValue, Edition.translations.contains(where: { $0.id == t }) { model.translationID = t }
        if let t = s["tafsir"]?.stringValue, Edition.tafsirs.contains(where: { $0.id == t }) { model.tafsirID = t }
        if let t = s["theme"]?.stringValue, let theme = PageTheme.allCases.first(where: { $0.rawValue.lowercased() == t }) {
            model.theme = theme
        }
        if let t = s["study"]?.stringValue, let study = StudyDisplay.allCases.first(where: { $0.rawValue.lowercased() == t }) {
            model.studyDisplay = study
        }
        if let swipe = s["swipe"]?.boolValue { model.swipeEnabled = swipe }
        if let subjects = s["subjects"]?.boolValue { model.showSubjects = subjects }
    }
}

/// "On · Synced 3 min ago", or why the last round failed.
@MainActor
func syncStatus(_ sync: SyncService) -> String {
    guard sync.enabled else { return tr("Off") }
    if let error = sync.error { return "\(tr("On")) · \(tr(error))" }
    guard let last = sync.lastSynced else { return "\(tr("On")) · \(tr("Syncing…"))" }
    let minutes = Int(Date().timeIntervalSince(last) / 60)
    return "\(tr("On")) · \(minutes < 1 ? tr("Synced just now") : tr("Synced %d min ago", minutes))"
}

/// Turning sync on (with a new code, or one from another device), showing the code, and turning it off.
struct SyncSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var entering = false
    @State private var typed = ""
    @State private var problem: String?
    @State private var confirmOff = false
    @State private var copied = false

    private var sync: SyncService { model.sync }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(tr("Sync between devices"), systemImage: "arrow.triangle.2.circlepath").font(.title3.bold())
                Spacer()
                if sync.enabled {
                    Text(syncStatus(sync)).font(.callout).foregroundStyle(sync.error == nil ? Color.secondary : Color.red)
                        .lineLimit(2)
                }
            }
            if let code = sync.code { onView(code) }
            else if entering { enterView }
            else { offView }
        }
        .padding(24)
        .frame(width: 480)
        .confirmationDialog(tr("Turn off sync?"), isPresented: $confirmOff) {
            Button(tr("Turn Off")) { turnOff(erase: false) }
            Button(tr("Turn Off and Erase"), role: .destructive) { turnOff(erase: true) }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("This device keeps its bookmarks, notes and settings. To also remove the synced copy from the server, choose Turn Off and Erase: other devices using this code then stop syncing too."))
        }
    }

    private var offView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Keep your bookmarks, notes, reading position and settings the same on your phone, tablet and computer."))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                ForEach([("person.crop.circle.badge.xmark", "No account: a private six-word code links your devices."),
                         ("lock", "Encrypted on your device: the server cannot read your notes."),
                         ("power", "Off until you turn it on, and you can turn it off at any time.")], id: \.1) { item in
                    Label(tr(item.1), systemImage: item.0).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Button(tr("Done")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(tr("I Have a Code")) { entering = true }
                Button(tr("Start Sync")) { Task { await sync.turnOn(SyncCode.new()) } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
    }

    private var enterView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Enter the sync code shown on your other device."))
            TextField(tr("six words"), text: $typed, axis: .vertical)
                .lineLimit(2...3)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .onSubmit(join)
            if let problem { Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button(tr("Back")) { entering = false; problem = nil }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(tr("Sync"), action: join)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(sync.busy)
            }
        }
    }

    private func onView(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Your sync code")).font(.headline)
            HStack(alignment: .center) {
                Text(code).font(.title3.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.borderless)
                    .help(tr("Copy"))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.1)))
            Text(tr("To sync another device, choose Sync between devices there (in Settings on a phone, tablet or Apple TV, in the File menu on a Mac), then I Have a Code, and enter these six words."))
                .fixedSize(horizontal: false, vertical: true)
            Text(tr("Keep the code private: anyone who has it can see your synced notes and bookmarks."))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(tr("Done")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(tr("Turn Off")) { confirmOff = true }
                Button(tr("Sync Now")) { Task { await sync.syncNow() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(sync.busy)
            }
            .padding(.top, 4)
        }
    }

    private func join() {
        Task {
            let ok = await sync.turnOn(typed)
            problem = ok ? nil : tr("Enter the six words exactly as your other device shows them")
            if ok { entering = false; typed = "" }
        }
    }

    private func turnOff(erase: Bool) {
        Task {
            do { try await sync.turnOff(erase: erase) }
            catch {
                // The copy on the server stays; sync stays on so the reader can try again.
                let alert = NSAlert()
                alert.messageText = tr("Could not reach the sync server")
                alert.runModal()
            }
        }
    }
}

/// "Your other device is on page 42": opens it, or goes away.
struct SyncedPositionOffer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let p = model.offeredPosition {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Color.appAccent)
                Text(tr("Your other device is on page %d", p.page)).lineLimit(2)
                Spacer(minLength: 8)
                Button(tr("Dismiss")) { model.takeOfferedPosition(open: false) }
                Button(tr("Go")) { model.takeOfferedPosition() }
                    .buttonStyle(.glassProminent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 460)
            .glassEffect(.regular, in: Capsule())
            .padding(.horizontal, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
