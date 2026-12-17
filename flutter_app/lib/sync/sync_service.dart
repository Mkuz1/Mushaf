import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'sync_crypto.dart';
import 'sync_doc.dart';

/// What sync reads from and writes into: the app's bookmarks, notes, settings and reading position.
abstract class SyncTarget {
  /// Everything this device would sync, keyed as in [SyncItem].
  Map<String, Object?> snapshot();

  /// Known edit times (milliseconds) for some keys, such as notes.
  Map<String, int> stamps();

  /// Brings in what changed on other devices: each item replaces (or, when deleted, removes) the local one.
  void apply(SyncItems changed);
}

/// Keeps this device in step with the others that share its sync code. Off until a code is set.
///
/// Each round reads the mailbox, merges it with what changed here (the newer change of each item wins, deletions
/// included), writes the result back only if it differs, and then applies it here. Writes carry the version they
/// read, so two devices writing at once never overwrite each other: the second one merges again.
class SyncService extends ChangeNotifier {
  SyncService(this._prefs, this.target, {http.Client? client, Uri? server})
      : _client = client ?? http.Client(),
        server = server ?? defaultServer;

  static final defaultServer = Uri.parse('https://www.mushafapp.com/api/sync/');

  final SharedPreferences _prefs;
  final SyncTarget target;
  final http.Client _client;
  final Uri server;

  /// The sync code, or null when sync is off (the default).
  String? get code => _prefs.getString('syncCode');
  bool get enabled => code != null;

  /// When this device last finished a round.
  DateTime? get lastSynced {
    final ms = _prefs.getInt('syncLast');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Why the last round failed, in English (translated where shown), or null.
  String? error;
  bool busy = false;

  SyncKeys? _keys;
  String? _keysFor;
  bool _again = false;
  Timer? _check, _later, _periodic;
  AppLifecycleListener? _life;

  /// How often to look for changes made elsewhere while the app is open.
  static const pollEvery = Duration(minutes: 5);

  /// Reading position alone syncs at most this often (it changes with every page turned).
  static const positionEvery = Duration(minutes: 2);

  /// Starts sync with a code typed in from another device, or a new one; returns false for a code that is not six
  /// words from the list.
  Future<bool> turnOn(String typed) async {
    final normalized = normalizeSyncCode(typed);
    if (normalized == null) return false;
    await _forget();
    await _prefs.setString('syncCode', normalized);
    start();
    notifyListeners();
    await syncNow();
    return true;
  }

  /// Stops syncing on this device; with [erase], also deletes the synced copy from the server (for every device
  /// using this code). Nothing on this device is removed.
  Future<void> turnOff({bool erase = false}) async {
    if (erase && enabled) {
      final keys = await _keysForCode();
      final res = await _client.delete(server.resolve(keys.mailbox));
      if (res.statusCode >= 300 && res.statusCode != 404) throw SyncException('The server did not answer');
    }
    _periodic?.cancel();
    _check?.cancel();
    _later?.cancel();
    await _prefs.remove('syncCode');
    await _forget();
    error = null;
    notifyListeners();
  }

  Future<void> _forget() async {
    for (final k in ['syncBase', 'syncLocal', 'syncLast']) {
      await _prefs.remove(k);
    }
  }

  /// Begins the regular checks (call once the app is ready); does nothing while sync is off.
  void start() {
    _periodic?.cancel();
    if (!enabled) return;
    _periodic = Timer.periodic(pollEvery, (_) => syncNow());
    // Back in the app: fetch what changed elsewhere. Leaving it: send what changed here.
    _life ??= AppLifecycleListener(onResume: syncNow, onPause: syncNow, onHide: syncNow);
  }

  /// Something changed here: syncs a few seconds later, once changes settle (position alone, less often).
  void localChanged() {
    if (!enabled) return;
    // At most one check every few seconds, however often things change (recitation changes them constantly).
    _check ??= Timer(const Duration(seconds: 3), () {
      _check = null;
      final now = target.snapshot(), last = _lastLocal;
      final changed = {...now.keys, ...last.keys}.where((k) => !sameValue(now[k], last[k])).toList();
      if (changed.isEmpty) return;
      if (changed.any((k) => k != 'pos')) {
        syncNow();
        return;
      }
      final since = DateTime.now().difference(lastSynced ?? DateTime(0));
      _later?.cancel();
      _later = since >= positionEvery ? null : Timer(positionEvery - since, syncNow);
      if (_later == null) syncNow();
    });
  }

  Map<String, Object?> get _lastLocal {
    final s = _prefs.getString('syncLocal');
    return s == null ? {} : (jsonDecode(s) as Map).cast<String, Object?>();
  }

  SyncItems get _base {
    final s = _prefs.getString('syncBase');
    return s == null ? {} : decodeSyncDoc(s);
  }

  Future<SyncKeys> _keysForCode() async {
    final c = code!;
    if (_keys == null || _keysFor != c) {
      _keys = await SyncKeys.of(c);
      _keysFor = c;
    }
    return _keys!;
  }

  /// One round now (or right after the one running).
  Future<void> syncNow() async {
    if (!enabled) return;
    if (busy) {
      _again = true;
      return;
    }
    busy = true;
    notifyListeners();
    try {
      await _round();
      error = null;
    } on SyncException catch (e) {
      error = e.message;
    } catch (e) {
      debugPrint('sync: $e');
      error = 'Could not reach the sync server';
    } finally {
      busy = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await syncNow();
    }
  }

  Future<void> _round() async {
    final keys = await _keysForCode();
    final url = server.resolve(keys.mailbox);
    for (var attempt = 0; attempt < 4; attempt++) {
      // What the other devices have.
      final got = await _client.get(url);
      SyncItems remote = {};
      String? etag;
      // A web page instead of sync data: the address answers, but the sync service isn't there.
      if (got.statusCode == 200 && got.bodyBytes.isNotEmpty && got.bodyBytes.first == 0x3C) {
        throw SyncException('Sync is not available yet');
      }
      if (got.statusCode == 200) {
        etag = got.headers['etag'];
        try {
          remote = decodeSyncDoc(utf8.decode(await keys.open(got.bodyBytes)));
        } catch (_) {
          throw SyncException('The synced data could not be read');
        }
      } else if (got.statusCode != 404) {
        throw SyncException(got.statusCode == 503 ? 'Sync is not available yet' : 'The server did not answer');
      }

      // What changed here, merged with theirs.
      final clock = DateTime.now().millisecondsSinceEpoch;
      final now = target.snapshot();
      // A device joining others adopts their settings; the first device of a code keeps its own.
      final joining = !_prefs.containsKey('syncLocal') && remote.isNotEmpty;
      final mine = localItems(
          now: now, lastLocal: _lastLocal, base: _base, clock: clock, stamps: target.stamps(), joining: joining);
      final merged = pruneSync(mergeSync(mine, remote), clock);

      // Their copy, if it is missing anything.
      if (!_sameItems(merged, remote)) {
        final body = await keys.seal(utf8.encode(encodeSyncDoc(merged)));
        final put = await _client.put(url,
            headers: {'Content-Type': 'application/octet-stream', if (etag != null) 'If-Match': etag else 'If-None-Match': '*'},
            body: body);
        if (put.statusCode == 412) continue; // another device wrote first: merge with that
        if (put.statusCode >= 300) throw SyncException('The server did not answer');
      }

      // Ours, then remember where both stand.
      final changed = <String, SyncItem>{
        for (final e in merged.entries)
          if (e.value.deleted ? now.containsKey(e.key) : !(now.containsKey(e.key) && sameValue(now[e.key], e.value.value)))
            e.key: e.value,
      };
      if (changed.isNotEmpty) target.apply(changed);
      await _prefs.setString('syncBase', encodeSyncDoc(merged));
      await _prefs.setString('syncLocal', jsonEncode(target.snapshot()));
      await _prefs.setInt('syncLast', DateTime.now().millisecondsSinceEpoch);
      return;
    }
    throw SyncException('Other devices kept changing the data; will try again');
  }

  static bool _sameItems(SyncItems a, SyncItems b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  void dispose() {
    _life?.dispose();
    _periodic?.cancel();
    _check?.cancel();
    _later?.cancel();
    super.dispose();
  }
}

class SyncException implements Exception {
  final String message;
  SyncException(this.message);
  @override
  String toString() => message;
}
