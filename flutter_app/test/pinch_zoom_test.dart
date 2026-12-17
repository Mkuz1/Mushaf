import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/meta.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:quran_reader_hd/ui/page_widget.dart';
import 'package:quran_reader_hd/data/subjects.dart';
import 'package:quran_reader_hd/ui/reader.dart' show SubjectKey, zoomEnabled;
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshot_surahs.dart';

/// Pinch to zoom must leave every existing gesture as it was: swipe turns pages, a tap selects, a double tap
/// plays, a long press opens the menu, and the mouse wheel turns pages. Android has no zoom.
void main() {
  // Zoom is on everywhere but Android (the tests' default platform), so the zoom tests run as an iPhone.
  final zoomPlatform = TargetPlatformVariant.only(TargetPlatform.iOS);

  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('zoom');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    for (final f in Directory('../pages').listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
      f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
    }
  });

  Future<void> start(WidgetTester tester, {int page = 42}) async {
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true, 'lastPage': page, 'language': 'en', 'theme': 'classic',
      'dualPage': false, 'kahfAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, const Locale('en'));
    model = AppModel(prefs)..showDedication = false;
    model.meta = QuranMeta([
      for (final s in screenshotSurahs)
        Surah.fromJson({
          'number': s[0], 'name': s[1], 'englishName': s[2], 'englishNameTranslation': '',
          'numberOfAyahs': s[3], 'revelationType': s[4],
        }),
    ], [const AyahKey(1, 1), const AyahKey(2, 142), const AyahKey(2, 253)], const []);
    tester.view.physicalSize = const Size(412, 824);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const QuranReaderApp());
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Decode the page images, so each page is ready to be tapped.
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() async {
        for (final e in tester.elementList(find.byType(Image))) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(model.status, LoadStatus.ready);
    expect(model.page, page);
  }

  // Pages not in the repository show a progress spinner, so the tree never settles: pump enough for a page turn.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    model.audio.stop();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
  }

  Offset pageCentre(WidgetTester tester) => tester.getCenter(find.byType(MushafPage).hitTestable().first);

  double shownScale(WidgetTester tester) {
    // The zoom of the page on screen: the nearest transform above it.
    final t = tester.widget<Transform>(
        find.ancestor(of: find.byType(MushafPage).hitTestable().first, matching: find.byType(Transform)).first);
    return t.transform.getMaxScaleOnAxis();
  }

  Future<void> pinch(WidgetTester tester, Offset centre, double from, double to) async {
    final a = await tester.startGesture(centre - Offset(from, 0));
    final b = await tester.startGesture(centre + Offset(from, 0));
    for (var i = 1; i <= 10; i++) {
      final d = from + (to - from) * i / 10;
      await a.moveTo(centre - Offset(d, 0));
      await b.moveTo(centre + Offset(d, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pump();
  }

  testWidgets('taps, double tap and long press work as before, and on a zoomed page; pinch pauses swiping', (tester) async {
    // In one test: a page image, once loaded, is cached for the whole run and cannot be tapped in a later test.
    await start(tester);
    final c = pageCentre(tester);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 400));
    expect(model.selected, isNotNull);
    final tapped = model.selected;
    model.select(null);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 400));
    expect(model.selected, tapped);
    // (The recitation itself needs the audio database, which tests do not have; selecting is what the double
    // tap does first, from the same handler.)
    model.audio.stop();
    await tester.longPressAt(c);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsWidgets, reason: 'the long press opens the ayah menu');
    // Close the menu by tapping beside it.
    await tester.tapAt(const Offset(4, 4));
    await settle(tester);
    expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNothing);

    expect(shownScale(tester), 1);
    await pinch(tester, c, 40, 120);
    expect(shownScale(tester), greaterThan(1.5));
    // While zoomed, one finger moves around the page instead of turning it.
    await tester.dragFrom(c, const Offset(150, 0));
    await settle(tester);
    expect(model.page, 42);
    // A tap on the zoomed page still selects an ayah.
    model.select(null);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 400));
    expect(model.selected, isNotNull);
    await pinch(tester, c, 120, 20);
    expect(shownScale(tester), 1);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await settle(tester);
    expect(model.page, 43);
    await finish(tester);
  }, variant: zoomPlatform);

  testWidgets('a swipe still turns the page when not zoomed; on Android a pinch does nothing', (tester) async {
    expect(zoomEnabled, isFalse);
    await start(tester, page: 1);
    await pinch(tester, pageCentre(tester), 40, 120);
    await settle(tester);
    expect(model.page, 1);
    // Book order: dragging to the right shows the next page.
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await settle(tester);
    expect(model.page, 2);
    await finish(tester);
  });

  testWidgets('the wheel turns pages; Ctrl with the wheel zooms instead', (tester) async {
    await start(tester, page: 1);
    final c = pageCentre(tester);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(c));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    await settle(tester);
    expect(model.page, 2);
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await settle(tester);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(model.page, 2);
    expect(shownScale(tester), greaterThan(1));
    await finish(tester);
  }, variant: zoomPlatform);

  testWidgets('a page opened from elsewhere starts at normal size', (tester) async {
    await start(tester);
    await pinch(tester, pageCentre(tester), 40, 120);
    expect(shownScale(tester), greaterThan(1));
    model.goTo(1);
    await settle(tester);
    model.goTo(42);
    await settle(tester);
    expect(shownScale(tester), 1);
    await finish(tester);
  }, variant: zoomPlatform);
  testWidgets('the passage titles follow the page when it is turned', (tester) async {
    await start(tester, page: 50);
    model.update(() => model.showSubjects = true);
    await settle(tester);
    List<String> shown() => tester
        .widgetList<Text>(find.descendant(of: find.byType(SubjectKey), matching: find.byType(Text)))
        .map((t) => t.data!)
        .toList();
    List<String> expected(int page) => [
          for (final s in {for (final k in model.db!.ayahs(page)) subjectOf(k)}.nonNulls) SubjectKey.label(s),
        ];
    expect(shown(), expected(50));
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await settle(tester);
    expect(model.page, 51);
    expect(expected(51), isNot(expected(50)));
    expect(shown(), expected(51));
    await finish(tester);
  });
}
