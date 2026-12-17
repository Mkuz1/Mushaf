import 'dart:convert';

/// One synced thing (a bookmark, a note, a setting, the reading position) as it travels between devices.
///
/// Keys: `bm/<page>` {title?, created}, `note/<sura:ayah>` {text}, `pos` {page, ayah?, listening},
/// `set/<name>` value. Devices keep keys they don't know, so newer apps can add more.
class SyncItem {
  /// When it last changed, in milliseconds since 1970: the newer change wins.
  final int t;

  /// Deleted: kept as a marker so the deletion reaches the other devices.
  final bool deleted;
  final Object? value;
  const SyncItem(this.t, this.value) : deleted = false;
  const SyncItem.deleted(this.t)
      : deleted = true,
        value = null;

  Map<String, Object?> toJson() => {'t': t, if (deleted) 'x': true else 'v': value};
  factory SyncItem.fromJson(Map<String, dynamic> j) =>
      j['x'] == true ? SyncItem.deleted((j['t'] as num).toInt()) : SyncItem((j['t'] as num).toInt(), j['v']);

  @override
  bool operator ==(Object other) =>
      other is SyncItem && other.t == t && other.deleted == deleted && sameValue(other.value, value);

  @override
  int get hashCode => Object.hash(t, deleted, canonicalJson(value));
}

typedef SyncItems = Map<String, SyncItem>;

/// The whole synced state, as stored (encrypted) in the mailbox.
String encodeSyncDoc(SyncItems items) =>
    jsonEncode({'v': 1, 'items': {for (final e in items.entries) e.key: e.value.toJson()}});

SyncItems decodeSyncDoc(String json) {
  final doc = jsonDecode(json) as Map<String, dynamic>;
  final items = (doc['items'] as Map?)?.cast<String, dynamic>() ?? const {};
  return {for (final e in items.entries) e.key: SyncItem.fromJson((e.value as Map).cast<String, dynamic>())};
}

/// JSON with object keys sorted, so equal values always compare equal.
String canonicalJson(Object? v) => jsonEncode(_sorted(v));
Object? _sorted(Object? v) => switch (v) {
      Map<Object?, Object?> m => {for (final k in (m.keys.map((k) => '$k').toList()..sort())) k: _sorted(m[k])},
      List<Object?> l => [for (final x in l) _sorted(x)],
      _ => v,
    };
bool sameValue(Object? a, Object? b) => canonicalJson(a) == canonicalJson(b);

/// Keys whose remote value should win when a device first joins (it has not chosen them; it just had defaults).
bool adoptsRemoteOnJoin(String key) => key == 'pos' || key.startsWith('set/');

/// This device's state as items, stamped against the last sync.
///
/// [now] is what the device holds today; [lastLocal] is what it held right after the last sync; [base] is the
/// merged state of the last sync. Only what changed here since then gets a new time ([stamps] gives a known edit
/// time, as for notes; otherwise [clock]); what was removed here becomes a deletion marker. A device joining
/// ([lastLocal] empty) offers its settings and position with time 0, so those of the devices already in sync win,
/// while its bookmarks and notes are added to theirs.
SyncItems localItems({
  required Map<String, Object?> now,
  required Map<String, Object?> lastLocal,
  required SyncItems base,
  required int clock,
  Map<String, int> stamps = const {},
  bool joining = false,
}) {
  final out = <String, SyncItem>{...base};
  for (final key in {...now.keys, ...lastLocal.keys}) {
    final has = now.containsKey(key), had = lastLocal.containsKey(key);
    if (has == had && (!has || sameValue(now[key], lastLocal[key]))) continue; // unchanged here
    final previous = base[key]?.t ?? -1;
    if (has) {
      final t = joining && adoptsRemoteOnJoin(key) ? 0 : stamps[key] ?? clock;
      // A change here is always newer than what this device last synced, whatever its clock says.
      out[key] = SyncItem(t > previous ? t : previous + 1, now[key]);
    } else {
      out[key] = SyncItem.deleted(clock > previous ? clock : previous + 1);
    }
  }
  return out;
}

/// Both sides' items, the newer of each winning (a tie goes the same way on every device).
SyncItems mergeSync(SyncItems a, SyncItems b) {
  final out = <String, SyncItem>{...a};
  b.forEach((key, theirs) {
    final ours = out[key];
    if (ours == null || theirs.t > ours.t) {
      out[key] = theirs;
    } else if (theirs.t == ours.t && canonicalJson(theirs.toJson()).compareTo(canonicalJson(ours.toJson())) > 0) {
      out[key] = theirs;
    }
  });
  return out;
}

/// Drops deletion markers older than [keep]: by then every device in use has seen them.
SyncItems pruneSync(SyncItems items, int clock, {Duration keep = const Duration(days: 180)}) =>
    {for (final e in items.entries) if (!e.value.deleted || clock - e.value.t < keep.inMilliseconds) e.key: e.value};
