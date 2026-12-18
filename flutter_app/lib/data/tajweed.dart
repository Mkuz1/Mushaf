import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/storage.dart';
import 'font_frames.dart';

/// One printed page's lines in the King Fahd Complex colour tajweed font for that page (QCF V4): each line holds
/// the same words as the printed line, so the page keeps its layout. Downloaded once per page, kept on the device.
class TajweedPage {
  /// The font family the page's lines are drawn in, and its copy with light ink for dark pages.
  final String family, darkFamily;

  /// Line number on the printed page (1–15) → the line's glyph codes.
  final Map<int, String> lines;
  const TajweedPage(this.family, this.darkFamily, this.lines);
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
      final lines = parseLines(jsonDecode(await words.readAsString()) as Map<String, dynamic>);
      final family = 'QCF4_P$n';
      // Without the hairline frames some layers carry (see font_frames.dart).
      final bytes = removeLayerFrames(await font.readAsBytes());
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      final dark = withInk(bytes, darkInk, darkFill);
      await (FontLoader('${family}_dark')..addFont(Future.value(ByteData.sublistView(dark)))).load();
      _pages[n] = TajweedPage(family, '${family}_dark', lines);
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

  /// The words of quran.com's `verses/by_page` joined line by line.
  @visibleForTesting
  static Map<int, String> parseLines(Map<String, dynamic> json) {
    final lines = <int, String>{};
    for (final v in json['verses'] as List) {
      for (final w in (v as Map)['words'] as List) {
        final line = (w as Map)['line_number'];
        final code = w['code_v2'];
        if (line is int && code is String) lines[line] = (lines[line] ?? '') + code;
      }
    }
    return lines;
  }
}
