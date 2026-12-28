import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/meta.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshot_surahs.dart';

/// Folding the phone, or opening the verse panel next to the page, switches between two pages and one: the reader
/// must stay on its page.
void main() {
  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('fold');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    for (final f in Directory('../pages').listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
      f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
    }
  });

  testWidgets('switching between two pages and one keeps the page', (tester) async {
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true, 'lastPage': 50, 'language': 'en', 'theme': 'classic',
      'dualPage': true, 'kahfAsked': true,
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
    // iPhone Duo's inner and outer screens, in points.
    const open = Size(951, 669), closed = Size(466, 678);
    tester.view.physicalSize = open;
    tester.view.devicePixelRatio = 1;
    // The inner screen's clock and battery sit at the right.
    tester.view.padding = const FakeViewPadding(right: 62);
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    int shown() => tester.widget<PageView>(find.byType(PageView)).controller!.page!.round();

    await tester.pumpWidget(const QuranReaderApp());
    await settle();
    expect(model.status, LoadStatus.ready);
    expect((model.effectiveDual, model.page, shown()), (true, 50, 24));
    tester.view.physicalSize = closed;
    await settle();
    expect((model.effectiveDual, model.page, shown()), (false, 50, 49));
    tester.view.physicalSize = open;
    await settle();
    expect((model.effectiveDual, model.page, shown()), (true, 50, 24));
    model.showInspector = true;
    model.update(() {});
    await settle();
    expect((model.effectiveDual, model.page, shown()), (false, 50, 49));
    model.showInspector = false;
    model.update(() {});
    await settle();
    expect((model.effectiveDual, model.page, shown()), (true, 50, 24));
  });
}
