import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// What sync reads from and writes into: the app's bookmarks, notes, settings and reading position.
@MainActor
protocol SyncTarget: AnyObject {
    /// Everything this device would sync, keyed as in `SyncItem`.
    func snapshot() -> [String: JSONValue]
    /// Known edit times (milliseconds) for some keys, such as notes.
    func stamps() -> [String: Int64]
    /// Brings in what changed on other devices: each item replaces (or, when deleted, removes) the local one.
    func apply(_ changed: SyncItems)
}

/// One HTTP exchange with the mailbox server: the response body, status and ETag.
typealias SyncTransport = @Sendable (URLRequest) async throws -> (body: Data, status: Int, etag: String?)

/// Keeps this device in step with the others that share its sync code. Off until a code is set.
///
/// Each round reads the mailbox, merges it with what changed here (the newer change of each item wins, deletions
/// included), writes the result back only if it differs, and then applies it here. Writes carry the version they
/// read, so two devices writing at once never overwrite each other: the second one merges again.
@MainActor
@Observable
final class SyncService {
    nonisolated static let defaultServer = URL(string: "https://www.mushafapp.com/api/sync/")!

    /// How often to look for changes made elsewhere while the app is open.
    static let pollEvery: Duration = .seconds(300)
    /// Reading position alone syncs at most this often (it changes with every page turned).
    static let positionEvery: TimeInterval = 120

    @ObservationIgnored weak var target: SyncTarget?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let server: URL
    @ObservationIgnored private let transport: SyncTransport

    /// The sync code, or nil when sync is off (the default).
    private(set) var code: String?
    var enabled: Bool { code != nil }
    /// When this device last finished a round.
    private(set) var lastSynced: Date?
    /// Why the last round failed, in English (translated where shown), or nil.
    private(set) var error: String?
    private(set) var busy = false

    @ObservationIgnored private var keys: SyncKeys?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var check: Task<Void, Never>?
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var periodic: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard, server: URL = SyncService.defaultServer, transport: SyncTransport? = nil) {
        self.defaults = defaults
        self.server = server
        self.transport = transport ?? { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            return (data, http?.statusCode ?? 0, http?.value(forHTTPHeaderField: "ETag"))
        }
        code = defaults.string(forKey: "syncCode")
        let ms = defaults.object(forKey: "syncLast") as? Int64
        lastSynced = ms.map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }

    /// Starts sync with a code typed in from another device, or a new one; returns false for a code that is not six
    /// words from the list.
    @discardableResult
    func turnOn(_ typed: String) async -> Bool {
        guard let normalized = SyncCode.normalize(typed) else { return false }
        forget()
        defaults.set(normalized, forKey: "syncCode")
        code = normalized
        error = nil
        start()
        await syncNow()
        return true
    }

    /// Stops syncing on this device; with `erase`, also deletes the synced copy from the server (for every device
    /// using this code). Nothing on this device is removed.
    func turnOff(erase: Bool = false) async throws {
        if erase, let keys = currentKeys() {
            var request = URLRequest(url: server.appendingPathComponent(keys.mailbox))
            request.httpMethod = "DELETE"
            let res = try await transport(request)
            if res.status >= 300 && res.status != 404 { throw SyncError("The server did not answer") }
        }
        stop()
        defaults.removeObject(forKey: "syncCode")
        code = nil
        forget()
        error = nil
    }

    private func forget() {
        for k in ["syncBase", "syncLocal", "syncLast"] { defaults.removeObject(forKey: k) }
        lastSynced = nil
        keys = nil
    }

    /// Begins the regular checks (call once the app is ready); does nothing while sync is off.
    func start() {
        periodic?.cancel()
        guard enabled else { return }
        periodic = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: SyncService.pollEvery)
                guard !Task.isCancelled else { return }
                await self?.syncNow()
            }
        }
        #if canImport(AppKit) || canImport(UIKit)
        // Back in the app: fetch what changed elsewhere. Leaving it: send what changed here.
        if observers.isEmpty {
            #if canImport(AppKit)
            let names = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification]
            #else
            let names = [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification]
            #endif
            for name in names {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in await self?.syncNow() }
                })
            }
        }
        #endif
    }

    private func stop() {
        periodic?.cancel()
        check?.cancel()
        later?.cancel()
        periodic = nil
        check = nil
        later = nil
    }

    /// Something changed here: syncs a few seconds later, once changes settle (position alone, less often).
    func localChanged() {
        guard enabled, check == nil else { return }
        // At most one check every few seconds, however often things change (recitation changes them constantly).
        check = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled else { return }
            self.check = nil
            guard let now = self.target?.snapshot() else { return }
            let last = self.lastLocal
            let changed = Set(now.keys).union(last.keys).filter { !sameValue(now[$0], last[$0]) }
            if changed.isEmpty { return }
            if changed.contains(where: { $0 != "pos" }) {
                await self.syncNow()
                return
            }
            let since = Date().timeIntervalSince(self.lastSynced ?? .distantPast)
            self.later?.cancel()
            if since >= SyncService.positionEvery {
                self.later = nil
                await self.syncNow()
            } else {
                self.later = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(SyncService.positionEvery - since))
                    guard !Task.isCancelled else { return }
                    await self?.syncNow()
                }
            }
        }
    }

    private var lastLocal: [String: JSONValue] {
        guard let s = defaults.string(forKey: "syncLocal"), case let .object(o)? = try? JSONValue.parse(Data(s.utf8))
        else { return [:] }
        return o
    }

    private var base: SyncItems {
        guard let s = defaults.string(forKey: "syncBase") else { return [:] }
        return (try? decodeSyncDoc(Data(s.utf8))) ?? [:]
    }

    private func currentKeys() -> SyncKeys? {
        guard let code else { return nil }
        if keys == nil { keys = SyncKeys(code: code) }
        return keys
    }

    /// One round now (or right after the one running).
    func syncNow() async {
        guard enabled else { return }
        if busy {
            again = true
            return
        }
        busy = true
        do {
            try await round()
            error = nil
        } catch let e as SyncError {
            error = e.message
        } catch {
            self.error = "Could not reach the sync server"
        }
        busy = false
        if again {
            again = false
            await syncNow()
        }
    }

    private func round() async throws {
        guard let keys = currentKeys(), let target else { return }
        let url = server.appendingPathComponent(keys.mailbox)
        for _ in 0..<4 {
            // What the other devices have.
            let got = try await transport(URLRequest(url: url))
            var remote: SyncItems = [:]
            var etag: String?
            // A web page instead of sync data: the address answers, but the sync service isn't there.
            if got.status == 200, got.body.first == UInt8(ascii: "<") { throw SyncError("Sync is not available yet") }
            if got.status == 200 {
                etag = got.etag
                do { remote = try decodeSyncDoc(keys.open(got.body)) }
                catch { throw SyncError("The synced data could not be read") }
            } else if got.status != 404 {
                throw SyncError(got.status == 503 ? "Sync is not available yet" : "The server did not answer")
            }
            // Sync was turned off (or the code changed) while the request was out.
            guard code != nil, keys.mailbox == currentKeys()?.mailbox else { return }

            // What changed here, merged with theirs.
            let clock = Int64(Date().timeIntervalSince1970 * 1000)
            let now = target.snapshot()
            // A device joining others adopts their settings; the first device of a code keeps its own.
            let joining = defaults.object(forKey: "syncLocal") == nil && !remote.isEmpty
            let mine = localItems(now: now, lastLocal: lastLocal, base: base, clock: clock,
                                  stamps: target.stamps(), joining: joining)
            let merged = pruneSync(mergeSync(mine, remote), clock: clock)

            // Their copy, if it is missing anything.
            if merged != remote {
                var put = URLRequest(url: url)
                put.httpMethod = "PUT"
                put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                if let etag { put.setValue(etag, forHTTPHeaderField: "If-Match") }
                else { put.setValue("*", forHTTPHeaderField: "If-None-Match") }
                put.httpBody = try keys.seal(encodeSyncDoc(merged))
                let res = try await transport(put)
                if res.status == 412 { continue }   // another device wrote first: merge with that
                if res.status >= 300 { throw SyncError("The server did not answer") }
            }
            guard code != nil, keys.mailbox == currentKeys()?.mailbox else { return }

            // Ours, then remember where both stand.
            let changed = merged.filter { key, item in
                item.deleted ? now[key] != nil : !(now[key] != nil && sameValue(now[key], item.value))
            }
            if !changed.isEmpty { target.apply(changed) }
            defaults.set(String(decoding: encodeSyncDoc(merged), as: UTF8.self), forKey: "syncBase")
            defaults.set(JSONValue.object(target.snapshot()).canonical, forKey: "syncLocal")
            let done = Int64(Date().timeIntervalSince1970 * 1000)
            defaults.set(done, forKey: "syncLast")
            lastSynced = Date(timeIntervalSince1970: Double(done) / 1000)
            return
        }
        throw SyncError("Other devices kept changing the data; will try again")
    }
}
