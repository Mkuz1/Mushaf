import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

// Sync between devices, the same format as the Flutter app's (flutter_app/lib/sync/): a code of six words opens a
// mailbox on the server; its address and its encryption key both come from the code, on the device, so the server
// never sees the code or the data. Keep the two in step: a Mac and a phone with the same code share one mailbox.

// MARK: JSON values

/// A JSON value, kept exactly (whole numbers stay whole) so values compare the same way as on the other apps.
enum JSONValue: Equatable, Codable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int64.self) { self = .int(i) }
        else if let d = try? c.decode(Double.self) { self = .double(d) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case let .bool(b): try c.encode(b)
        case let .int(i): try c.encode(i)
        case let .double(d): try c.encode(d)
        case let .string(s): try c.encode(s)
        case let .array(a): try c.encode(a)
        case let .object(o): try c.encode(o)
        }
    }

    static func parse(_ data: Data) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: data) }

    /// JSON with object keys sorted, written as Dart's jsonEncode writes it, so equal values always compare equal
    /// and a tie between two devices' changes is broken the same way on every device.
    var canonical: String {
        var out = ""
        write(to: &out)
        return out
    }

    private func write(to out: inout String) {
        switch self {
        case .null: out += "null"
        case let .bool(b): out += b ? "true" : "false"
        case let .int(i): out += String(i)
        case let .double(d):
            if d.isFinite, d == d.rounded(), abs(d) < 1e21 { out += String(format: "%.1f", d) } else { out += "\(d)" }
        case let .string(s): JSONValue.quote(s, into: &out)
        case let .array(a):
            out += "["
            for (i, v) in a.enumerated() {
                if i > 0 { out += "," }
                v.write(to: &out)
            }
            out += "]"
        case let .object(o):
            out += "{"
            for (i, k) in o.keys.sorted(by: utf16Less).enumerated() {
                if i > 0 { out += "," }
                JSONValue.quote(k, into: &out)
                out += ":"
                o[k]!.write(to: &out)
            }
            out += "}"
        }
    }

    private static func quote(_ s: String, into out: inout String) {
        out += "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{8}": out += "\\b"
            case "\t": out += "\\t"
            case "\n": out += "\\n"
            case "\u{c}": out += "\\f"
            case "\r": out += "\\r"
            default:
                if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
            }
        }
        out += "\""
    }

    var stringValue: String? { if case let .string(s) = self { s } else { nil } }
    var boolValue: Bool? { if case let .bool(b) = self { b } else { nil } }
    var intValue: Int? {
        switch self {
        case let .int(i): Int(i)
        case let .double(d) where d == d.rounded(): Int(d)
        default: nil
        }
    }
    subscript(key: String) -> JSONValue? { if case let .object(o) = self { o[key] } else { nil } }
}

/// String order by UTF-16 code units, as Dart compares strings.
func utf16Less(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

// MARK: Items

/// One synced thing (a bookmark, a note, a setting, the reading position) as it travels between devices.
///
/// Keys: `bm/<page>` {title?, created}, `note/<sura:ayah>` {text}, `pos` {page, ayah?, listening}, `set/<name>` value.
/// Devices keep keys they don't know (the Apple TV app has no swipe setting, for one), so newer apps can add more.
struct SyncItem: Equatable, Sendable {
    /// When it last changed, in milliseconds since 1970: the newer change wins.
    var t: Int64
    /// Deleted: kept as a marker so the deletion reaches the other devices.
    var deleted: Bool
    var value: JSONValue?

    static func value(_ t: Int64, _ v: JSONValue?) -> SyncItem { SyncItem(t: t, deleted: false, value: v) }
    static func deletion(_ t: Int64) -> SyncItem { SyncItem(t: t, deleted: true, value: nil) }

    var json: JSONValue {
        deleted ? .object(["t": .int(t), "x": .bool(true)]) : .object(["t": .int(t), "v": value ?? .null])
    }

    init(t: Int64, deleted: Bool, value: JSONValue?) {
        self.t = t
        self.deleted = deleted
        self.value = value
    }

    init?(json: JSONValue) {
        guard case let .object(o) = json else { return nil }
        let t: Int64
        switch o["t"] {
        case let .int(i)?: t = i
        case let .double(d)?: t = Int64(d)
        default: return nil
        }
        if o["x"] == .bool(true) { self = .deletion(t) } else { self = .value(t, o["v"] ?? .null) }
    }

    static func == (a: SyncItem, b: SyncItem) -> Bool {
        a.t == b.t && a.deleted == b.deleted && sameValue(a.value, b.value)
    }
}

typealias SyncItems = [String: SyncItem]

func sameValue(_ a: JSONValue?, _ b: JSONValue?) -> Bool { (a ?? .null).canonical == (b ?? .null).canonical }

/// The whole synced state, as stored (encrypted) in the mailbox.
func encodeSyncDoc(_ items: SyncItems) -> Data {
    Data(JSONValue.object(["v": .int(1), "items": .object(items.mapValues(\.json))]).canonical.utf8)
}

func decodeSyncDoc(_ data: Data) throws -> SyncItems {
    guard case let .object(items)? = try JSONValue.parse(data)["items"] else { return [:] }
    return items.compactMapValues(SyncItem.init(json:))
}

/// Keys whose remote value should win when a device first joins (it has not chosen them; it just had defaults).
func adoptsRemoteOnJoin(_ key: String) -> Bool { key == "pos" || key.hasPrefix("set/") }

/// This device's state as items, stamped against the last sync.
///
/// `now` is what the device holds today; `lastLocal` is what it held right after the last sync; `base` is the merged
/// state of the last sync. Only what changed here since then gets a new time (`stamps` gives a known edit time, as for
/// notes; otherwise `clock`); what was removed here becomes a deletion marker. A device joining offers its settings
/// and position with time 0, so those of the devices already in sync win, while its bookmarks and notes are added.
func localItems(now: [String: JSONValue], lastLocal: [String: JSONValue], base: SyncItems, clock: Int64,
                stamps: [String: Int64] = [:], joining: Bool = false) -> SyncItems {
    var out = base
    for key in Set(now.keys).union(lastLocal.keys) {
        let has = now[key] != nil, had = lastLocal[key] != nil
        if has == had && (!has || sameValue(now[key], lastLocal[key])) { continue }   // unchanged here
        let previous = base[key]?.t ?? -1
        if has {
            let t = joining && adoptsRemoteOnJoin(key) ? 0 : stamps[key] ?? clock
            // A change here is always newer than what this device last synced, whatever its clock says.
            out[key] = .value(t > previous ? t : previous + 1, now[key])
        } else {
            out[key] = .deletion(clock > previous ? clock : previous + 1)
        }
    }
    return out
}

/// Both sides' items, the newer of each winning (a tie goes the same way on every device).
func mergeSync(_ a: SyncItems, _ b: SyncItems) -> SyncItems {
    var out = a
    for (key, theirs) in b {
        guard let ours = out[key] else { out[key] = theirs; continue }
        if theirs.t > ours.t || (theirs.t == ours.t && utf16Less(ours.json.canonical, theirs.json.canonical)) {
            out[key] = theirs
        }
    }
    return out
}

/// Drops deletion markers older than 180 days: by then every device in use has seen them.
func pruneSync(_ items: SyncItems, clock: Int64, keepDays: Int64 = 180) -> SyncItems {
    items.filter { !$0.value.deleted || clock - $0.value.t < keepDays * 86_400_000 }
}

// MARK: Codes and keys

enum SyncCode {
    static let length = 6
    private static let known = Set(syncWords)

    /// A new code: six words picked with the system's secure random source (about 62 bits).
    static func new() -> String {
        var rng = SystemRandomNumberGenerator()
        return (0..<length).map { _ in syncWords.randomElement(using: &rng)! }.joined(separator: " ")
    }

    /// The code as typed (any case, spaces, dashes or new lines between words) in its one canonical form, or nil
    /// when it is not six words from the list.
    static func normalize(_ typed: String) -> String? {
        let words = typed.lowercased().split { !("a"..."z").contains($0) }.map(String.init)
        guard words.count == length, words.allSatisfy(known.contains) else { return nil }
        return words.joined(separator: " ")
    }
}

/// The mailbox address and the key that a code opens.
struct SyncKeys {
    /// 64 hex characters: the only thing the server learns, and nothing can be worked back from it.
    let mailbox: String
    private let key: SymmetricKey

    /// Derives both from a normalized code (HKDF-SHA256, one output for the address and one for the key).
    init(code: String) {
        let secret = SymmetricKey(data: Data(code.utf8))
        func derive(_ info: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: Data("mushaf-sync-v1".utf8),
                                   info: Data(info.utf8), outputByteCount: 32)
        }
        mailbox = derive("mailbox").withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        key = derive("key")
    }

    /// Encrypts with AES-256-GCM: format byte 1, then the 12-byte nonce, the ciphertext and the 16-byte tag.
    func seal(_ plain: Data) throws -> Data {
        let box = try AES.GCM.seal(plain, using: key, authenticating: Data(mailbox.utf8))
        return Data([1]) + Data(box.nonce) + box.ciphertext + box.tag
    }

    /// Decrypts what `seal` made with the same code; throws when the data was changed or the code differs.
    func open(_ sealed: Data) throws -> Data {
        let b = [UInt8](sealed)
        guard b.count >= 1 + 12 + 16, b[0] == 1 else { throw SyncError("The synced data could not be read") }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: b[1..<13]),
                                        ciphertext: b[13..<(b.count - 16)], tag: b[(b.count - 16)...])
        return try AES.GCM.open(box, using: key, authenticating: Data(mailbox.utf8))
    }
}

/// A failed round, with its reason in English (translated where shown).
struct SyncError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}
