import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/page_words.dart';
import 'package:quran_reader_hd/data/similar_verses.dart';
import 'package:quran_reader_hd/data/tajweed.dart';
import 'package:quran_reader_hd/sync/app_sync.dart';
import 'package:quran_reader_hd/sync/sync_doc.dart';
import 'package:quran_reader_hd/ui/tajweed_page.dart';
import 'package:quran_reader_hd/data/text_library.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:quran_reader_hd/ui/memorise.dart';
import 'package:quran_reader_hd/ui/memorise_screens.dart';
import 'package:quran_reader_hd/ui/page_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The memorisation features: words hidden and revealed on the page, mistakes marked, and each screen of the
/// Memorise menu opening in English and Arabic without errors.
void main() {
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('memo');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    for (final n in ['page001.png', 'page002.png', 'page042.png', 'page043.png']) {
      File('../pages/$n').copySync(p.join(Paths.pages.path, n));
    }
  });

  /// Stand-in Arabic text for every ayah (offline there is none), with 2:5 and 31:5 worded alike.
  void fakeText() {
    final db = model.db!;
    for (final id in [Edition.arabic.id, Edition.arabicSearch.id]) {
      model.text.texts[id] = [
        for (var s = 1; s <= 114; s++)
          [for (var a = 1; a <= db.ayahCounts[s]; a++) 'كلمة$s ثانية$a ثالثة$s$a رابعة خامسة$a$s'],
      ];
      model.text.texts[id]![1][4] = 'اولئك على هدى من ربهم واولئك هم المفلحون';
      model.text.texts[id]![30][4] = 'اولئك على هدى من ربهم واولئك هم المفلحون';
    }
  }

  Future<void> pump(WidgetTester tester, String language) async {
    SharedPreferences.setMockInitialValues(
        {'pagesChoiceMade': true, 'lastPage': 2, 'theme': 'classic', 'dualPage': false, 'kahfAsked': true});
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, Locale(language));
    model = AppModel(prefs)..showDedication = false;
    clearPageCache();
    await tester.runAsync(() async {
      for (final (family, file) in [('Amiri Quran', 'assets/fonts/AmiriQuran-Regular.ttf')]) {
        await (FontLoader(family)..addFont(rootBundle.load(file))).load();
      }
    });
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const QuranReaderApp());
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(model.status, LoadStatus.ready);
    fakeText();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpWidget(const SizedBox());
  }

  /// Taps the middle of a word on the page shown.
  Future<void> tapWord(WidgetTester tester, AyahKey key, int position) async {
    final glyph = model.db!.glyphs(2).firstWhere((g) => g.key == key && g.position == position);
    final box = tester.renderObject<RenderBox>(find.byType(MushafPage));
    final scale = box.size.width / Quran.pageWidth;
    await tester.tapAt(box.localToGlobal(glyph.rect.center * scale));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Opens the Memorise sheet from the phone's ⋮ menu.
  Future<void> openMemorise(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('Memorise')));
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
  }

  testWidgets('hidden words reveal one by one, and mistakes are marked and kept', (tester) async {
    await pump(tester, 'en');
    await openMemorise(tester);
    await tester.tap(find.text('Hide the words'));
    await tester.pumpAndSettle();
    expect(memorise.hideWords, isTrue);
    await closeSheet(tester);
    expect(find.byType(MemoriseBar), findsOneWidget);

    await tapWord(tester, const AyahKey(2, 3), 2);
    expect(memorise.revealed[const AyahKey(2, 3)], 1);
    await tapWord(tester, const AyahKey(2, 3), 2);
    expect(memorise.revealed[const AyahKey(2, 3)], 2);

    await tester.ensureVisible(find.text('Mistakes'));
    await tester.tap(find.text('Mistakes'));
    await tester.pump();
    expect(memorise.markMistakes, isTrue);
    await tapWord(tester, const AyahKey(2, 4), 3);
    expect(memorise.mistakes, {const WordRef(AyahKey(2, 4), 3)});
    // Kept for the next launch.
    expect(model.prefs.getStringList('memo/mistakes'), ['2:4:3']);
    expect(MemoriseState(model.prefs).mistakes, {const WordRef(AyahKey(2, 4), 3)});

    await tester.ensureVisible(find.text('Clear'));
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(memorise.mistakes, isEmpty);
    await finish(tester);
  });

  testWidgets('similar verses find a verse worded the same', (tester) async {
    await pump(tester, 'en');
    final found = SimilarVerses.shared.of(const AyahKey(2, 5))!;
    expect(found.first.key, const AyahKey(31, 5));
    expect(found.first.identical, isTrue);
    await finish(tester);
  });

  testWidgets('memorisation data follows the reader to other devices', (tester) async {
    await pump(tester, 'en');
    memorise.setState(18, SurahState.memorised);
    memorise.toggleMistake(const WordRef(AyahKey(2, 4), 3));
    memorise.startKhatmah(30);
    model.audio.speed = 1.25;
    final target = AppSyncTarget(model);
    final snap = target.snapshot();
    expect((snap['ms/18'] as Map)['s'], 'memorised');
    expect(snap['mk/2:4:3'], true);
    expect((snap['khatmah'] as Map)['days'], 30);
    expect(snap['set/speed'], 1.25);

    // Another device: a surah memorised, the mistake cleared, the plan stopped, Allah in black, slower recitation.
    target.apply({
      'ms/36': const SyncItem(5, {'s': 'revising'}),
      'mk/2:4:3': const SyncItem.deleted(5),
      'khatmah': const SyncItem.deleted(5),
      'set/allahBlack': const SyncItem(5, true),
      'set/speed': const SyncItem(5, 0.75),
    });
    expect(memorise.stateOf(36), SurahState.revising);
    expect(memorise.stateOf(18), SurahState.memorised);
    expect(memorise.mistakes, isEmpty);
    expect(memorise.khatmahDays, isNull);
    expect(memorise.allahBlack, isTrue);
    expect(model.audio.speed, 0.75);
    // Saved, so it is there after a restart.
    expect(MemoriseState(model.prefs).stateOf(36), SurahState.revising);
    await finish(tester);
  });

  test('tajweed mark-up splits into coloured runs, without the verse number', () {
    final runs = TajweedPages.parse(
        'هُ<tajweed class=idgham_wo_ghunnah>دًى ل</tajweed>ِّلْمُتَّق<tajweed class=madda_permissible>ِي</tajweed>نَ <span class=end>٢</span>');
    expect(runs.map((r) => r.text).join(), 'هُدًى لِّلْمُتَّقِينَ');
    expect(runs.map((r) => r.rule).toList(),
        [null, TajweedRule.idghamNoGhunnah, null, TajweedRule.maddPermissible, null]);
  });

  testWidgets('tajweed colours show the page as coloured text', (tester) async {
    await pump(tester, 'en');
    final cache = File(p.join(Paths.text.path, 'tajweed', 'page002.json'))..createSync(recursive: true);
    cache.writeAsStringSync(jsonEncode({
      'verses': [
        {'verse_key': '2:1', 'text_uthmani_tajweed': 'ا<tajweed class=madda_necessary>لٓ</tajweed>مٓ <span class=end>١</span>'},
        {'verse_key': '2:2', 'text_uthmani_tajweed': 'ذَٰلِكَ <tajweed class=ham_wasl>ٱ</tajweed>لْكِتَٰبُ <span class=end>٢</span>'},
      ]
    }));
    // Loaded for real (file reads started inside the test's fake clock never finish).
    await tester.runAsync(() => model.tajweed.ensure(2));
    memorise.update(() => memorise.tajweed = true);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TajweedPage), findsOneWidget);
    expect(find.byType(TajweedKey), findsOneWidget);
    final text = tester.widget<RichText>(find.descendant(of: find.byType(TajweedPage), matching: find.byType(RichText)));
    expect(text.text.toPlainText(), contains('لْكِتَٰبُ'));
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  for (final language in ['en', 'ar']) {
    testWidgets('every Memorise screen opens ($language)', (tester) async {
      await pump(tester, language);
      memorise.setState(2, SurahState.memorised);
      memorise.setState(1, SurahState.revising);
      for (final label in ['My memorisation', 'Khatmah plan', 'Self-test', 'Similar verses']) {
        await openMemorise(tester);
        await tester.tap(find.text(tr(label)).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
        if (label == 'Khatmah plan') {
          await tester.tap(find.byType(ActionChip).first);
          await tester.pumpAndSettle();
          expect(memorise.khatmahDays, 7);
          await tester.tap(find.text(tr('Portion read')));
          await tester.pumpAndSettle();
          expect(memorise.khatmahDone, 1);
        }
        if (label == 'Self-test') {
          await tester.tap(find.byType(OutlinedButton).first);
          await tester.pumpAndSettle();
          expect(find.text(tr('Next')), findsOneWidget);
        }
        if (label == 'Similar verses') expect(find.textContaining(model.surahName(31)), findsWidgets);
        await closeSheet(tester);
      }
      expect(memorise.dueToday(), contains(1));
      await finish(tester);
    });
  }
}
