import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/meta.dart';
import 'package:quran_reader_hd/data/subjects.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshot_surahs.dart';

/// The subject colours with and without the passage titles, for review on each platform. Skipped unless run with
/// `flutter test test/subject_titles_shots_test.dart --dart-define=OUT=folder --dart-define=LANG=en|ar|fr
/// --dart-define=PLATFORM=ios|android|windows|macos --dart-define=SIZE=393x852 --dart-define=DPR=3
/// --dart-define=PAGE=2 --dart-define=NAME=iphone`.
const out = String.fromEnvironment('OUT');
const language = String.fromEnvironment('LANG', defaultValue: 'en');
const _platform = String.fromEnvironment('PLATFORM', defaultValue: 'android');
const _name = String.fromEnvironment('NAME', defaultValue: 'phone');
const _page = int.fromEnvironment('PAGE', defaultValue: 2);
const _night = bool.fromEnvironment('NIGHT');
const _sizeDefine = String.fromEnvironment('SIZE', defaultValue: '412x824');
final _size = Size(double.parse(_sizeDefine.split('x')[0]), double.parse(_sizeDefine.split('x')[1]));
final _pixelRatio = double.parse(const String.fromEnvironment('DPR', defaultValue: '2.625'));
final _screen = GlobalKey();

Future<void> _font(String family, List<Future<ByteData>> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(f);
  }
  await loader.load();
}

Future<ByteData> _file(String path) async => ByteData.sublistView(File(path).readAsBytesSync());

void main() {
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('titles');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    final extra = const String.fromEnvironment('PAGES');
    for (final d in ['../pages', if (extra.isNotEmpty) extra]) {
      for (final f in Directory(d).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
        f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
      }
    }
  });

  testWidgets('subject titles screenshots', skip: out.isEmpty, (tester) async {
    debugDefaultTargetPlatformOverride = switch (_platform) {
      'ios' => TargetPlatform.iOS,
      'windows' => TargetPlatform.windows,
      'macos' => TargetPlatform.macOS,
      _ => TargetPlatform.android,
    };
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true, 'lastPage': _page, 'language': language, 'theme': _night ? 'night' : 'coloured',
      'subjects': true, 'dualPage': _size.width > _size.height, 'kahfAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, const Locale(language));
    tester.platformDispatcher.platformBrightnessTestValue = _night ? Brightness.dark : Brightness.light;
    model = AppModel(prefs)..showDedication = false;
    model.meta = QuranMeta([
      for (final s in screenshotSurahs)
        Surah.fromJson({
          'number': s[0], 'name': s[1], 'englishName': s[2], 'englishNameTranslation': '',
          'numberOfAyahs': s[3], 'revelationType': s[4],
        }),
    ], [const AyahKey(1, 1), const AyahKey(2, 142), const AyahKey(2, 253)], const []);
    await tester.runAsync(() async {
      await _font('Amiri Quran', [rootBundle.load('assets/fonts/AmiriQuran-Regular.ttf')]);
      await _font('Amiri', [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]);
      final sdk = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
      final files = sdk.listSync().whereType<File>().map((f) => p.basename(f.path)).toList();
      await _font('MaterialIcons', [for (final n in files.where((n) => n.startsWith('MaterialIcons'))) _file('${sdk.path}/$n')]);
      final ui = language == 'ar'
          ? [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]
          : [for (final n in files.where((n) => n.startsWith('Roboto-'))) _file('${sdk.path}/$n')];
      // The system font of each platform is not in the repository: Roboto (Amiri for Arabic) stands in for all.
      for (final family in ['Roboto', '.SF UI Text', '.SF UI Display', 'CupertinoSystemText', 'CupertinoSystemDisplay', 'Segoe UI']) {
        await _font(family, ui);
      }
    });
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    Future<void> pumpApp() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(RepaintBoundary(key: _screen, child: const QuranReaderApp()));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(model.status, LoadStatus.ready);
    }

    Future<void> shot(String file) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() async {
          for (final e in tester.elementList(find.byType(Image))) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.runAsync(() async {
        final boundary = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: _pixelRatio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/$file.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    showSubjectTitles = false;
    await pumpApp();
    await shot('$_name-$language-today');
    showSubjectTitles = true;
    await pumpApp();
    await shot('$_name-$language-titles');

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    tester.view.reset();
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    debugDefaultTargetPlatformOverride = null;
  });
}
