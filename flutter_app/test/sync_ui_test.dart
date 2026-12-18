import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/meta.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:quran_reader_hd/sync/app_sync.dart';
import 'package:quran_reader_hd/sync/sync_crypto.dart';
import 'package:quran_reader_hd/sync/sync_doc.dart';
import 'package:quran_reader_hd/ui/home.dart';
import 'package:quran_reader_hd/ui/settings.dart';
import 'package:quran_reader_hd/ui/sync_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshot_surahs.dart';

/// The sync screens, driven as a reader would, with a stand-in server. With `--dart-define=OUT=folder` (and LANG,
/// PLATFORM, SIZE, DPR, NAME as in subject_titles_shots_test.dart) it also saves screenshots of each step.
const out = String.fromEnvironment('OUT');
const language = String.fromEnvironment('LANG', defaultValue: 'en');
const _platform = String.fromEnvironment('PLATFORM', defaultValue: 'android');
const _name = String.fromEnvironment('NAME', defaultValue: 'phone');
const _sizeDefine = String.fromEnvironment('SIZE', defaultValue: '412x915');
final _size = Size(double.parse(_sizeDefine.split('x')[0]), double.parse(_sizeDefine.split('x')[1]));
final _pixelRatio = double.parse(const String.fromEnvironment('DPR', defaultValue: '2.625'));
final _screen = GlobalKey();

/// The mailbox, as the real server keeps it, in memory.
final boxes = <String, (int, Uint8List)>{};
final server = MockClient((req) async {
  final id = req.url.pathSegments.last;
  final box = boxes[id];
  switch (req.method) {
    case 'GET':
      return box == null ? http.Response('', 404) : http.Response.bytes(box.$2, 200, headers: {'etag': '"${box.$1}"'});
    case 'DELETE':
      boxes.remove(id);
      return http.Response('', 204);
    case 'PUT':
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

/// Another device writes into the mailbox: [items] on top of what is there.
Future<void> otherDeviceWrites(String code, SyncItems items) async {
  final keys = await SyncKeys.of(code);
  final box = boxes[keys.mailbox]!;
  final doc = decodeSyncDoc(utf8.decode(await keys.open(box.$2)));
  boxes[keys.mailbox] = (box.$1 + 1, await keys.seal(utf8.encode(encodeSyncDoc({...doc, ...items}))));
}

Future<void> _font(String family, List<Future<ByteData>> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(f);
  }
  await loader.load();
}

Future<ByteData> _file(String path) async => ByteData.sublistView(File(path).readAsBytesSync());

void main() {
  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('sync');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    final extra = const String.fromEnvironment('PAGES');
    for (final d in ['../pages', if (extra.isNotEmpty) extra]) {
      for (final f in Directory(d).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
        f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
      }
    }
  });

  testWidgets('sync: turn on, show the code, follow another device, turn off, join with a code', (tester) async {
    debugDefaultTargetPlatformOverride = switch (_platform) {
      'ios' => TargetPlatform.iOS,
      'windows' => TargetPlatform.windows,
      _ => TargetPlatform.android,
    };
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true, 'lastPage': 42, 'language': language, 'theme': 'coloured',
      'dualPage': _size.width > _size.height, 'kahfAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, const Locale(language));
    syncClientForTests = server;
    syncServerForTests = Uri.parse('https://sync.test/api/sync/');
    model = AppModel(prefs)..showDedication = false;
    model.meta = QuranMeta([
      for (final s in screenshotSurahs)
        Surah.fromJson({
          'number': s[0], 'name': s[1], 'englishName': s[2], 'englishNameTranslation': '',
          'numberOfAyahs': s[3], 'revelationType': s[4],
        }),
    ], [const AyahKey(1, 1), const AyahKey(2, 142), const AyahKey(2, 253)], const []);
    if (out.isNotEmpty) {
      await tester.runAsync(() async {
        await _font('Amiri Quran', [rootBundle.load('assets/fonts/AmiriQuran-Regular.ttf')]);
        await _font('Amiri', [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]);
        final sdk = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
        final files = sdk.listSync().whereType<File>().map((f) => p.basename(f.path)).toList();
        await _font('MaterialIcons', [for (final n in files.where((n) => n.startsWith('MaterialIcons'))) _file('${sdk.path}/$n')]);
        final uiFont = language == 'ar'
            ? [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]
            : [for (final n in files.where((n) => n.startsWith('Roboto-'))) _file('${sdk.path}/$n')];
        for (final family in ['Roboto', '.SF UI Text', '.SF UI Display', 'CupertinoSystemText', 'CupertinoSystemDisplay', 'Segoe UI']) {
          await _font(family, uiFont);
        }
      });
    }
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(RepaintBoundary(key: _screen, child: const QuranReaderApp()));
    Future<void> settle([int rounds = 4]) async {
      for (var i = 0; i < rounds; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle(6);
    expect(model.status, LoadStatus.ready);
    expect(model.sync.enabled, isFalse, reason: 'sync is off until turned on');

    Future<void> shot(String step) async {
      if (out.isEmpty) return;
      await settle(2);
      await tester.runAsync(() async {
        for (final e in tester.elementList(find.byType(Image))) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() async {
        final boundary = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: _pixelRatio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/$_name-$language-$step.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    // Settings: the sync row, off.
    unawaitedSettings(tester.element(find.byType(Home)));
    await settle();
    await tester.scrollUntilVisible(find.byType(SyncTile), 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.byType(SyncTile));
    await settle(1);
    await settle(1);
    expect(find.text(tr('Off')), findsOneWidget);
    await shot('1-settings');

    // The explanation, then a new code.
    await tester.tap(find.byType(SyncTile));
    await settle();
    expect(find.byKey(const Key('syncStart')), findsOneWidget);
    await shot('2-intro');
    await tester.tap(find.byKey(const Key('syncStart')));
    await settle();
    expect(model.sync.enabled, isTrue);
    expect(model.sync.error, isNull);
    final code = model.sync.code!;
    expect(find.text(code), findsOneWidget);
    expect(boxes, hasLength(1), reason: 'the first round writes the mailbox');
    await shot('3-code');

    // Back in the reader; another device bookmarks a page and reads on.
    Navigator.of(tester.element(find.byType(SyncDialog))).pop();
    await settle(1);
    Navigator.of(tester.element(find.byType(SyncTile))).pop();
    await settle(1);
    final later = DateTime.now().millisecondsSinceEpoch + 1000;
    await otherDeviceWrites(code, {
      'bm/100': SyncItem(later, {'created': '2026-12-17T10:00:00Z', 'title': 'From my phone'}),
      'pos': SyncItem(later, {'page': 43, 'listening': false}),
    });
    await tester.runAsync(model.sync.syncNow);
    await settle();
    expect(model.library.isBookmarked(100), isTrue);
    expect(model.page, 42, reason: 'the position is offered, never forced');
    expect(find.byType(SyncedPositionOffer), findsOneWidget);
    await shot('4-offer');
    await tester.tap(find.text(tr('Go')));
    await settle();
    expect(model.page, 43);
    expect(find.byType(SyncedPositionOffer), findsNothing);

    // Turning off keeps everything here.
    unawaitedSettings(tester.element(find.byType(Home)));
    await settle();
    await tester.scrollUntilVisible(find.byType(SyncTile), 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.byType(SyncTile));
    await settle(1);
    await tester.tap(find.byType(SyncTile));
    await settle();
    await tester.tap(find.text(tr('Turn Off')));
    await settle();
    await shot('6-turn-off');
    await tester.tap(find.text(tr('Turn Off')).last);
    await settle();
    expect(model.sync.enabled, isFalse);
    expect(model.library.isBookmarked(100), isTrue);

    // Joining with a code: a wrong one is explained, the right one works.
    await tester.tap(find.byKey(const Key('syncHaveCode')));
    await settle();
    await tester.enterText(find.byKey(const Key('syncCodeField')), 'hello world');
    await tester.tap(find.text(tr('Sync')).last);
    await settle();
    expect(find.text(tr('Enter the six words exactly as your other device shows them')), findsOneWidget);
    await shot('5-enter');
    await tester.enterText(find.byKey(const Key('syncCodeField')), code.toUpperCase().replaceAll(' ', '-'));
    await tester.tap(find.text(tr('Sync')).last);
    await settle();
    expect(model.sync.code, code);
    expect(model.sync.error, isNull);

    model.sync.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
    tester.view.reset();
    debugDefaultTargetPlatformOverride = null;
    syncClientForTests = null;
    syncServerForTests = null;
  });
}

void unawaitedSettings(BuildContext context) => showSettings(context);
