import 'dart:convert';
import 'dart:io' show HttpOverrides;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quran_reader_hd/sync/sync_crypto.dart';
import 'package:quran_reader_hd/sync/sync_doc.dart';
import 'package:quran_reader_hd/sync/sync_service.dart';
import 'package:quran_reader_hd/sync/sync_words.dart';
import 'package:shared_preferences/shared_preferences.dart' show SharedPreferences;

/// The mailbox as the real server keeps it (see sync-server/functions/api/sync/[id].js), in memory. Set
/// [server] (--dart-define=SYNC_SERVER=http://localhost:8788/api/sync/) to run against a real one instead.
class FakeServer {
  final boxes = <String, (int, Uint8List)>{};
  int puts = 0;

  /// Runs once just before the next write is handled, to play another device writing first.
  Future<void> Function()? beforeNextPut;

  late final client = MockClient((req) async {
    final id = req.url.pathSegments.last;
    switch (req.method) {
      case 'GET':
        final box = boxes[id];
        return box == null ? http.Response('', 404) : http.Response.bytes(box.$2, 200, headers: {'etag': '"${box.$1}"'});
      case 'DELETE':
        boxes.remove(id);
        return http.Response('', 204);
      case 'PUT':
        final hook = beforeNextPut;
        beforeNextPut = null;
        await hook?.call();
        puts++;
        final box = boxes[id];
        if (req.headers['If-None-Match'] == '*') {
          if (box != null) return http.Response('', 412);
          boxes[id] = (1, req.bodyBytes);
          return http.Response('', 201, headers: {'etag': '"1"'});
        }
        final want = int.parse(req.headers['If-Match']!.replaceAll('"', ''));
        if (box == null || box.$1 != want) return http.Response('', 412);
        boxes[id] = (want + 1, req.bodyBytes);
        return http.Response('', 200, headers: {'etag': '"${want + 1}"'});
    }
    return http.Response('', 405);
  });
}

/// A device: its state as plain maps.
class FakeDevice implements SyncTarget {
  final state = <String, Object?>{};
  final noteTimes = <String, int>{};
  final offered = <Object?>[];

  @override
  Map<String, Object?> snapshot() => {...state};

  @override
  Map<String, int> stamps() => {...noteTimes};

  @override
  void apply(SyncItems changed) {
    changed.forEach((key, item) {
      if (key == 'pos') {
        offered.add(item.value);
        return;
      }
      if (item.deleted) {
        state.remove(key);
      } else {
        state[key] = item.value;
      }
    });
  }
}

const serverOverride = String.fromEnvironment('SYNC_SERVER');

/// A separate preferences store per device (the plugin's mock is one global store).
class Prefs implements SharedPreferences {
  final _m = <String, Object>{};
  @override
  String? getString(String key) => _m[key] as String?;
  @override
  int? getInt(String key) => _m[key] as int?;
  @override
  bool containsKey(String key) => _m.containsKey(key);
  @override
  Future<bool> setString(String key, String value) async => (_m[key] = value) == value;
  @override
  Future<bool> setInt(String key, int value) async => (_m[key] = value) == value;
  @override
  Future<bool> remove(String key) async => _m.remove(key) != null || true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

SyncService service(http.Client client, FakeDevice d) => SyncService(Prefs(), d,
    client: client,
    server: serverOverride.isEmpty ? Uri.parse('https://sync.test/api/sync/') : Uri.parse(serverOverride));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('codes and encryption', () {
    test('a new code is six words from the list, and reads back however it is typed', () {
      final code = newSyncCode();
      final words = code.split(' ');
      expect(words, hasLength(6));
      expect(words.every(syncWords.contains), isTrue);
      final typed = '  ${words.map((w) => w.toUpperCase()).join('-\n')} ';
      expect(normalizeSyncCode(typed), code);
      expect(normalizeSyncCode(words.take(5).join(' ')), isNull);
      expect(normalizeSyncCode('${words.take(5).join(' ')} notaword'), isNull);
    });

    test('the word list is the one every app uses', () {
      expect(syncWords.length, 1226);
      expect(syncWords.toSet().length, syncWords.length);
      expect(syncWords.first, 'acid');
      expect(syncWords.last, 'zoom');
    });

    test('a code gives a fixed mailbox and key; the data only opens with the same code', () async {
      const code = 'acid acorn acre acts afar affix';
      final a = await SyncKeys.of(code), again = await SyncKeys.of(code);
      final other = await SyncKeys.of('acid acorn acre acts afar aged');
      expect(a.mailbox, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(again.mailbox, a.mailbox);
      expect(other.mailbox, isNot(a.mailbox));
      final sealed = await a.seal(utf8.encode('{"hello":1}'));
      expect(utf8.decode(await again.open(sealed)), '{"hello":1}');
      expect(() => other.open(sealed), throwsA(anything));
      final tampered = Uint8List.fromList(sealed)..[20] ^= 1;
      expect(() => a.open(tampered), throwsA(anything));
      // Nothing readable on the wire.
      expect(latin1.decode(sealed, allowInvalid: true).contains('hello'), isFalse);
    });
  });

  group('merging', () {
    test('the newer change of each item wins, and the result is the same both ways', () {
      final a = {'x': const SyncItem(5, 1), 'y': const SyncItem(9, 'a'), 'z': const SyncItem.deleted(7)};
      final b = {'x': const SyncItem(6, 2), 'y': const SyncItem(3, 'b'), 'z': const SyncItem(6, 'kept?')};
      final ab = mergeSync(a, b), ba = mergeSync(b, a);
      expect(ab['x']!.value, 2);
      expect(ab['y']!.value, 'a');
      expect(ab['z']!.deleted, isTrue);
      expect(ab, ba);
    });

    test('only what changed here since the last sync gets a new time', () {
      final base = {'a': const SyncItem(10, 1), 'b': const SyncItem(20, 2), 'c': const SyncItem(30, 3)};
      final out = localItems(
          now: {'a': 1, 'b': 22, 'd': 4}, lastLocal: {'a': 1, 'b': 2, 'c': 3}, base: base, clock: 1000);
      expect(out['a'], base['a']);
      expect(out['b'], const SyncItem(1000, 22));
      expect(out['c']!.deleted, isTrue);
      expect(out['d'], const SyncItem(1000, 4));
    });

    test('a change here beats what this device last synced, even with a slow clock', () {
      final out = localItems(now: {'a': 2}, lastLocal: {'a': 1}, base: {'a': const SyncItem(500, 1)}, clock: 100);
      expect(out['a']!.t, greaterThan(500));
    });

    test('old deletion markers are dropped', () {
      const day = 86400000;
      final items = {'old': const SyncItem.deleted(0), 'new': const SyncItem.deleted(200 * day), 'v': const SyncItem(0, 1)};
      expect(pruneSync(items, 200 * day).keys, unorderedEquals(['new', 'v']));
    });
  });

  group('two devices', () {
    late FakeServer server;
    late http.Client client;
    setUp(() {
      server = FakeServer();
      client = server.client;
    });

    test('a device joining adopts the settings and adds its bookmarks and notes; deletions travel', () async {
      final a = FakeDevice()
        ..state.addAll({
          'bm/50': {'created': '2026-01-01T00:00:00Z'},
          'note/2:255': {'text': 'Ayat al-Kursi'},
          'set/theme': 'night',
          'pos': {'page': 42, 'listening': false},
        });
      final b = FakeDevice()
        ..state.addAll({
          'bm/3': {'created': '2026-02-01T00:00:00Z'},
          'set/theme': 'coloured',
          'pos': {'page': 1, 'listening': false},
        });
      final sa = service(client, a), sb = service(client, b);
      final code = newSyncCode();
      expect(await sa.turnOn(code), isTrue);
      expect(sa.error, isNull);
      expect(await sb.turnOn(code.toUpperCase()), isTrue);
      expect(sb.error, isNull);

      expect(b.state['set/theme'], 'night', reason: 'the joining device adopts the settings');
      expect(b.state.keys, containsAll(['bm/50', 'bm/3', 'note/2:255']));
      expect(b.state['pos'], {'page': 1, 'listening': false}, reason: 'the position is offered, not forced');
      expect(b.offered, [
        {'page': 42, 'listening': false}
      ]);

      await sa.syncNow();
      expect(a.state.keys, containsAll(['bm/50', 'bm/3']));
      expect(a.state['set/theme'], 'night');

      // A deletes a bookmark and changes a setting; B follows.
      a.state.remove('bm/3');
      a.state['set/theme'] = 'classic';
      await sa.syncNow();
      await sb.syncNow();
      expect(b.state.containsKey('bm/3'), isFalse);
      expect(b.state['set/theme'], 'classic');

      // B moves on; A is offered B's page, and keeps its own until it chooses.
      b.state['pos'] = {'page': 77, 'listening': false};
      await sb.syncNow();
      await sa.syncNow();
      expect(a.offered.last, {'page': 77, 'listening': false});
      expect(a.state['pos'], {'page': 42, 'listening': false});
    });

    test('the same note edited on both: the later edit wins on both', () async {
      final a = FakeDevice(), b = FakeDevice();
      final sa = service(client, a), sb = service(client, b);
      final code = newSyncCode();
      await sa.turnOn(code);
      await sb.turnOn(code);
      a.state['note/1:1'] = {'text': 'first'};
      a.noteTimes['note/1:1'] = 1000;
      b.state['note/1:1'] = {'text': 'second'};
      b.noteTimes['note/1:1'] = 2000;
      await sa.syncNow();
      await sb.syncNow();
      await sa.syncNow();
      expect(a.state['note/1:1'], {'text': 'second'});
      expect(b.state['note/1:1'], {'text': 'second'});
    });

    test('two devices writing at once: nothing is lost', () async {
      final a = FakeDevice(), b = FakeDevice();
      final sa = service(client, a), sb = service(client, b);
      final code = newSyncCode();
      await sa.turnOn(code);
      await sb.turnOn(code);
      a.state['bm/10'] = {'created': '2026-03-01T00:00:00Z'};
      b.state['bm/20'] = {'created': '2026-03-01T00:00:00Z'};
      // B syncs completely while A is between reading the mailbox and writing it: A's write is refused as
      // stale, and A merges again with B's change before writing.
      var ran = false;
      server.beforeNextPut = () async {
        ran = true;
        await sb.syncNow();
      };
      final before = server.puts;
      await sa.syncNow();
      expect(ran, isTrue);
      expect(server.puts - before, 3, reason: "B's write, A's refused write, A's merged write");
      await sa.syncNow();
      await sb.syncNow();
      expect(a.state.keys, containsAll(['bm/10', 'bm/20']));
      expect(b.state.keys, containsAll(['bm/10', 'bm/20']));
      expect(sa.error, isNull);
      expect(sb.error, isNull);
    });

    test('nothing is written when nothing changed', () async {
      final a = FakeDevice()..state['set/theme'] = 'night';
      final sa = service(client, a);
      await sa.turnOn(newSyncCode());
      final puts = server.puts;
      await sa.syncNow();
      await sa.syncNow();
      expect(server.puts, puts);
    });

    test('the server sees only the mailbox id and ciphertext', () async {
      final a = FakeDevice()..state['note/2:255'] = {'text': 'a private reflection'};
      final sa = service(client, a);
      final code = newSyncCode();
      await sa.turnOn(code);
      final stored = server.boxes.values.single.$2;
      expect(latin1.decode(stored).contains('private'), isFalse);
      expect(server.boxes.keys.single, (await SyncKeys.of(code)).mailbox);
    });

    test('turning off with erase deletes the server copy and keeps this device as it is', () async {
      final a = FakeDevice()..state['bm/5'] = {'created': '2026-03-01T00:00:00Z'};
      final sa = service(client, a);
      await sa.turnOn(newSyncCode());
      expect(server.boxes, isNotEmpty);
      await sa.turnOff(erase: true);
      expect(server.boxes, isEmpty);
      expect(sa.enabled, isFalse);
      expect(a.state.keys, contains('bm/5'));
    });

    test('a code that is not six known words is refused', () async {
      final sa = service(client, FakeDevice());
      expect(await sa.turnOn('hello world'), isFalse);
      expect(sa.enabled, isFalse);
    });
  });

  group('against a real server', skip: serverOverride.isEmpty ? 'set SYNC_SERVER to run' : null, () {
    test('two devices join, edit, delete and race through the real mailbox', () async {
      HttpOverrides.global = null; // the test binding blocks real connections
      final client = http.Client();
      final a = FakeDevice()..state.addAll({'bm/50': {'created': '2026-01-01T00:00:00Z'}, 'set/theme': 'night'});
      final b = FakeDevice()..state.addAll({'bm/3': {'created': '2026-01-01T00:00:00Z'}, 'set/theme': 'classic'});
      final sa = service(client, a), sb = service(client, b);
      final code = newSyncCode();
      await sa.turnOn(code);
      await sb.turnOn(code);
      expect([sa.error, sb.error], [null, null]);
      expect(b.state['set/theme'], 'night');
      a.state.remove('bm/50');
      b.state['note/1:1'] = {'text': 'x'};
      await Future.wait([sa.syncNow(), sb.syncNow()]);
      await sa.syncNow();
      await sb.syncNow();
      for (final d in [a, b]) {
        expect(d.state.keys, containsAll(['bm/3', 'note/1:1']));
        expect(d.state.containsKey('bm/50'), isFalse);
      }
      await sa.turnOff(erase: true);
      final gone = await client.get(Uri.parse(serverOverride).resolve((await SyncKeys.of(code)).mailbox));
      expect(gone.statusCode, 404);
    });
  });
}
