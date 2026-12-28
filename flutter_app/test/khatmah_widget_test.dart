import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_reader_hd/audio/audio_controller.dart';
import 'package:quran_reader_hd/core/khatmah_widget.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/ui/memorise.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the iPhone widget is given, and when the recitation's sleep timer stops it.
void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'language': 'en'});
    prefs = await SharedPreferences.getInstance();
    Paths.useDirectory(Directory.systemTemp.createTempSync('widget'));
    Localizer.init(prefs, const Locale('en'));
  });

  group('khatmah widget', () {
    test('without a plan it invites to start one', () {
      final p = KhatmahWidget.payload(MemoriseState(prefs), where: (_) => null);
      expect(p['message'], 'Open Mushaf to start a khatmah plan.');
      expect(p.containsKey('pages'), isFalse);
    });

    test('shows the next portion and leaves the day to the widget', () {
      final memo = MemoriseState(prefs)..startKhatmah(30);
      var p = KhatmahWidget.payload(memo, where: (page) => 'Al-Fatihah $page');
      expect(p['pages'], 'Pages 1–21');
      expect(p['from'], 'From Al-Fatihah 1');
      expect(p['day'], 'Day {day} of 30');
      expect(p['start'], matches(r'^\d{4}-\d\d-\d\d$'));
      expect(p['progress'], 0);
      memo.portionDone();
      p = KhatmahWidget.payload(memo, where: (_) => null);
      expect(p['pages'], 'Pages 22–42');
      expect(p['done'], 1);
      expect(p.containsKey('from'), isFalse);
    });

    test('is in Arabic, digits too', () {
      Localizer.shared.value = AppLanguage.arabic;
      final p = KhatmahWidget.payload(MemoriseState(prefs)..startKhatmah(30), where: (_) => null);
      expect(p['pages'], 'الصفحات ١–٢١');
      expect(p['day'], 'اليوم {day} من ٣٠');
    });

    test('says when the khatmah is complete', () {
      final memo = MemoriseState(prefs)..startKhatmah(7);
      while (memo.nextPortion != null) {
        memo.portionDone();
      }
      final p = KhatmahWidget.payload(memo, where: (_) => null);
      expect(p['message'], startsWith('Khatmah complete'));
      expect(p['progress'], 1);
    });
  });

  group('sleep timer', () {
    const inSurah = AyahKey(2, 5), nextAyah = AyahKey(2, 6), lastAyah = AyahKey(2, 286), nextSurah = AyahKey(3, 1);

    test('is off by default', () {
      final audio = AudioController(prefs);
      expect(audio.sleepsAfter(lastAyah, nextSurah), isFalse);
    });

    test('stops after the ayah that is being recited when the time is up', () {
      final audio = AudioController(prefs);
      var now = DateTime(2027, 2, 8, 23);
      audio.clock = () => now;
      audio.sleepTimer = 30;
      expect(audio.sleepAt, DateTime(2027, 2, 8, 23, 30));
      now = DateTime(2027, 2, 8, 23, 29);
      expect(audio.sleepsAfter(inSurah, nextAyah), isFalse);
      now = DateTime(2027, 2, 8, 23, 30);
      expect(audio.sleepsAfter(inSurah, nextAyah), isTrue);
    });

    test('stops at the end of the surah, or of the Quran', () {
      final audio = AudioController(prefs)..sleepTimer = AudioController.sleepEndOfSurah;
      expect(audio.sleepsAfter(inSurah, nextAyah), isFalse);
      expect(audio.sleepsAfter(lastAyah, nextSurah), isTrue);
      expect(audio.sleepsAfter(const AyahKey(114, 6), null), isTrue);
    });

    test('is over once the recitation stops', () {
      final audio = AudioController(prefs)..sleepTimer = 15;
      audio.stop();
      expect(audio.sleepTimer, 0);
      expect(audio.sleepAt, isNull);
    });
  });
}
