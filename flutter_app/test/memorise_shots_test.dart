import 'dart:async';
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
import 'package:quran_reader_hd/data/page_words.dart';
import 'package:quran_reader_hd/data/text_library.dart';
import 'package:quran_reader_hd/ui/dock.dart';
import 'package:quran_reader_hd/ui/home.dart';
import 'package:quran_reader_hd/ui/memorise_screens.dart';
import 'package:quran_reader_hd/ui/settings.dart';
import 'package:quran_reader_hd/ui/memorise.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The memorisation features as built, for review on each platform. Skipped unless run with
/// `flutter test test/memorise_shots_test.dart --dart-define=TEXT=folder --dart-define=OUT=folder --dart-define=LANG=en|ar|fr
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
    final dir = Directory.systemTemp.createTempSync('memoshots');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    // The word lists that mark the name of Allah come from quran.com, which tests can't reach: pass saved copies.
    final words = const String.fromEnvironment('WORDS');
    if (words.isNotEmpty) {
      Paths.words.createSync(recursive: true);
      for (final f in Directory(words).listSync().whereType<File>()) {
        f.copySync(p.join(Paths.words.path, p.basename(f.path)));
      }
    }
    // The Arabic text and surah list, saved from alquran.cloud (tests can't reach it).
    final text = const String.fromEnvironment('TEXT');
    if (text.isNotEmpty) {
      Paths.text.createSync(recursive: true);
      for (final e in ['quran-uthmani', 'quran-simple-clean']) {
        File('$text/$e.json').copySync(p.join(Paths.text.path, '$e.json'));
      }
      File('$text/meta.json').copySync(p.join(Paths.data.path, 'meta.json'));
      final tajweed = Directory('$text/tajweed');
      if (tajweed.existsSync()) {
        Directory(p.join(Paths.text.path, 'tajweed')).createSync(recursive: true);
        for (final f in tajweed.listSync().whereType<File>()) {
          f.copySync(p.join(Paths.text.path, 'tajweed', p.basename(f.path)));
        }
      }
    }
    final extra = const String.fromEnvironment('PAGES');
    for (final d in ['../pages', if (extra.isNotEmpty) extra]) {
      for (final f in Directory(d).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
        f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
      }
    }
  });

  testWidgets('memorisation screenshots', skip: out.isEmpty, (tester) async {
    debugDefaultTargetPlatformOverride = switch (_platform) {
      'ios' => TargetPlatform.iOS,
      'windows' => TargetPlatform.windows,
      'macos' => TargetPlatform.macOS,
      _ => TargetPlatform.android,
    };
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true,
      'lastPage': _page,
      'language': language,
      'theme': _night ? 'night' : 'coloured',
      'subjects': false,
      if (const bool.fromEnvironment('TV')) 'television': true,
      'dualPage': _size.width > _size.height && _page <= 2,
      'kahfAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, const Locale(language));
    tester.platformDispatcher.platformBrightnessTestValue = _night ? Brightness.dark : Brightness.light;
    model = AppModel(prefs)..showDedication = false;
    await tester.runAsync(() async {
      await _font('Amiri Quran', [rootBundle.load('assets/fonts/AmiriQuran-Regular.ttf')]);
      await _font('Amiri', [
        rootBundle.load('assets/fonts/Amiri-Regular.ttf'),
        rootBundle.load('assets/fonts/Amiri-Bold.ttf'),
      ]);
      final sdk = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
      final files = sdk.listSync().whereType<File>().map((f) => p.basename(f.path)).toList();
      await _font('MaterialIcons', [
        for (final n in files.where((n) => n.startsWith('MaterialIcons'))) _file('${sdk.path}/$n'),
      ]);
      final ui = language == 'ar'
          ? [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]
          : [for (final n in files.where((n) => n.startsWith('Roboto-'))) _file('${sdk.path}/$n')];
      // The system font of each platform is not in the repository: Roboto (Amiri for Arabic) stands in for all.
      for (final family in [
        'Roboto',
        '.SF UI Text',
        '.SF UI Display',
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        'Segoe UI',
      ]) {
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

    await pumpApp();
    await tester.runAsync(() => model.text.ensure(Edition.arabic.id));
    await tester.runAsync(() => model.text.ensure(Edition.arabicSearch.id));
    final m = model.memo;
    Future<void> screen(String name, Future<void> Function(BuildContext) open) async {
      unawaited(open(tester.element(find.byType(Home))));
      await tester.pumpAndSettle();
      await shot('$_name-$language-$name');
      Navigator.of(tester.element(find.byType(Home))).popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
    }

    if (_page > 2) {
      await shot('$_name-$language-00-allah-red');
      m.update(() => m.allahBlack = true);
      await tester.pump();
      await shot('$_name-$language-00-allah-black');
      m.update(() => m.allahBlack = false);
      for (final pg in model.visiblePages()) {
        await tester.runAsync(() => model.tajweed.ensure(pg));
      }
      m.update(() {
        m.mistakes = {};
        m.tajweed = true;
      });
      await tester.pump();
      await shot('$_name-$language-12-tajweed');
      m.update(() => m.tajweed = false);
    } else {
    m.setHideWords(true);
    await tester.pump();
    await shot('$_name-$language-01-hidden');
    m.revealed = {const AyahKey(2, 1): 9, const AyahKey(2, 2): 9, const AyahKey(2, 3): 3};
    m.update(() => m.hintFirstWord = true);
    await tester.pump();
    await shot('$_name-$language-02-revealed-hint');
    m.update(() {
      m.hideWords = false;
      m.hintFirstWord = false;
      m.markMistakes = true;
      m.mistakes = {const WordRef(AyahKey(2, 3), 4), const WordRef(AyahKey(2, 5), 3)};
    });
    await tester.pump();
    await shot('$_name-$language-03-mistakes');
    m.update(() => m.markMistakes = false);
    await screen('04-memorise-sheet', showMemoriseSheet);
    m.setState(1, SurahState.memorised);
    m.setState(2, SurahState.revising);
    for (final s in [36, 67, 78, 112, 113, 114]) {
      m.setState(s, SurahState.memorised);
    }
    await screen('05-map', showMemorisationMap);
    await screen('06-khatmah-start', showKhatmah);
    m.startKhatmah(30);
    await screen('07-khatmah', showKhatmah);
    await screen('08-self-test', showSelfTest);
    await screen('09-similar', showSimilarVerses);
    await screen('10-recitation', showAudioOptions);
    await screen('11-settings', showSettings);
    await tester.runAsync(() => model.tajweed.ensure(2));
    m.update(() {
      m.mistakes = {};
      m.tajweed = true;
    });
    await tester.pump();
    await shot('$_name-$language-12-tajweed');
    m.update(() => m.tajweed = false);
    }

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    tester.view.reset();
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    debugDefaultTargetPlatformOverride = null;
  });
}
