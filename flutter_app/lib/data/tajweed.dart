import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/quran.dart';
import '../core/storage.dart';
import 'font_frames.dart';

/// One word of a page in its tajweed font: [code] is the word's glyph, [line] its printed line (1–15).
class TajweedWord {
  final AyahKey key;
  final int position, line;
  final String code;
  const TajweedWord(this.key, this.position, this.line, this.code);
}

/// One printed page's words in the King Fahd Complex colour tajweed font for that page (QCF V4), each drawn in its
/// own place on the printed page, so the page keeps its layout. Downloaded once per page, kept on the device.
class TajweedPage {
  /// The font family the page's words are drawn in, and its copy with light ink for dark pages.
  final String family, darkFamily;
  final List<TajweedWord> words;
  const TajweedPage(this.family, this.darkFamily, this.words);
}

class TajweedPages extends ChangeNotifier {
  /// The ink and light fills of the dark pages' copy of each font.
  static const darkInk = Color(0xFFE6E6E6), darkFill = Color(0xFF2B2B2B);

  final Map<int, TajweedPage> _pages = {};
  final Set<int> _loading = {};
  final Map<int, String> errors = {};

  TajweedPage? page(int n) => _pages[n];

  Future<void> ensure(int n) async {
    if (_pages.containsKey(n) || _loading.contains(n)) return;
    _loading.add(n);
    errors.remove(n);
    final dir = p.join(Paths.text.path, 'tajweed');
    final words = File(p.join(dir, 'lines${pad3(n)}.json'));
    final font = File(p.join(dir, 'p${pad3(n)}.ttf'));
    try {
      await Future.wait([
        Downloader.fetch(Remote.pageTajweedLines(n), words),
        Downloader.fetch(Remote.pageTajweedFont(n), font),
      ]);
      final parsed = parseWords(jsonDecode(await words.readAsString()) as Map<String, dynamic>);
      final family = 'QCF4_P$n';
      // Without the hairline frames some layers carry (see font_frames.dart).
      final bytes = removeLayerFrames(await font.readAsBytes());
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      final dark = withInk(bytes, darkInk, darkFill);
      await (FontLoader('${family}_dark')..addFont(Future.value(ByteData.sublistView(dark)))).load();
      _pages[n] = TajweedPage(family, '${family}_dark', parsed);
    } catch (e) {
      errors[n] = '$e';
      for (final f in [words, font]) {
        if (f.existsSync()) f.deleteSync();
      }
    } finally {
      _loading.remove(n);
      notifyListeners();
    }
  }

  /// The words of quran.com's `verses/by_page`, verse-end markers included.
  @visibleForTesting
  static List<TajweedWord> parseWords(Map<String, dynamic> json) => [
        for (final v in json['verses'] as List)
          if (AyahKey.parse('${(v as Map)['verse_key']}') case final key?)
            for (final w in v['words'] as List)
              if ((w as Map)['line_number'] case final int line)
                if (w['position'] case final int position)
                  if (w['code_v2'] case final String code) TajweedWord(key, position, line, code),
      ];
}
