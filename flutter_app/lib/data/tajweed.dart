import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

import '../core/quran.dart';
import '../core/storage.dart';

/// The rules of tajweed marked in quran.com's `text_uthmani_tajweed`, with the usual colours of tajweed mushafs.
enum TajweedRule {
  hamWasl('ham_wasl', 'Silent', Color(0xFF9E9E9E)),
  silent('slnt', 'Silent', Color(0xFF9E9E9E)),
  laamShamsiyah('laam_shamsiyah', 'Silent', Color(0xFF9E9E9E)),
  maddNormal('madda_normal', 'Madd 2', Color(0xFFD4A017)),
  maddPermissible('madda_permissible', 'Madd 2, 4, 6', Color(0xFFE07B00)),
  maddObligatory('madda_obligatory', 'Madd 4–5', Color(0xFFD03B00)),
  maddNecessary('madda_necessary', 'Madd 6', Color(0xFFB0001E)),
  qalqalah('qalaqah', 'Qalqalah', Color(0xFF1E6FD9)),
  ghunnah('ghunnah', 'Ghunnah', Color(0xFF1A9E3A)),
  ikhfa('ikhafa', 'Ikhfa', Color(0xFF1A9E3A)),
  ikhfaShafawi('ikhafa_shafawi', 'Ikhfa', Color(0xFF1A9E3A)),
  iqlab('iqlab', 'Iqlab', Color(0xFF1A9E3A)),
  idghamGhunnah('idgham_ghunnah', 'Idgham', Color(0xFF1A9E3A)),
  idghamShafawi('idgham_shafawi', 'Idgham', Color(0xFF1A9E3A)),
  idghamNoGhunnah('idgham_wo_ghunnah', 'Idgham without ghunnah', Color(0xFF8A8A8A)),
  idghamMutajanisayn('idgham_mutajanisayn', 'Idgham without ghunnah', Color(0xFF8A8A8A)),
  idghamMutaqaribayn('idgham_mutaqaribayn', 'Idgham without ghunnah', Color(0xFF8A8A8A));

  const TajweedRule(this.tag, this.label, this.color);
  final String tag;
  final String label;
  final Color color;

  static final byTag = {for (final r in values) r.tag: r};

  /// One entry per colour, for the key.
  static List<TajweedRule> get key {
    final seen = <String>{};
    return [for (final r in values) if (seen.add(r.label)) r];
  }
}

/// A run of letters in a verse, with the rule that colours it (none for plain letters).
class TajweedRun {
  final String text;
  final TajweedRule? rule;
  const TajweedRun(this.text, this.rule);
}

class TajweedVerse {
  final AyahKey key;
  final List<TajweedRun> runs;
  const TajweedVerse(this.key, this.runs);
}

/// Each page's verses marked for tajweed, downloaded once from quran.com and kept on the device.
class TajweedPages extends ChangeNotifier {
  final Map<int, List<TajweedVerse>> _pages = {};
  final Set<int> _loading = {};
  final Map<int, String> errors = {};

  List<TajweedVerse>? page(int n) => _pages[n];

  Future<void> ensure(int n) async {
    if (_pages.containsKey(n) || _loading.contains(n)) return;
    _loading.add(n);
    errors.remove(n);
    final dest = File(p.join(Paths.text.path, 'tajweed', 'page${pad3(n)}.json'));
    try {
      final file = await Downloader.fetch(Remote.pageTajweed(n), dest);
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _pages[n] = [
        for (final v in json['verses'] as List)
          if (AyahKey.parse('${(v as Map)['verse_key']}') case final key?)
            TajweedVerse(key, parse('${v['text_uthmani_tajweed']}')),
      ];
    } catch (e) {
      errors[n] = '$e';
      if (dest.existsSync()) dest.deleteSync();
    } finally {
      _loading.remove(n);
      notifyListeners();
    }
  }

  static final _tag = RegExp(r'<tajweed class=([a-z_]+)>(.*?)</tajweed>|<span class=end>.*?</span>|<[^>]+>');

  /// Splits the marked-up text into coloured runs; the verse-end number is left out (the page draws its own).
  @visibleForTesting
  static List<TajweedRun> parse(String html) {
    // quran.com writes the small alef after a waw as U+0672, which the Quran font lacks; the printed page has a dagger alef.
    html = html.replaceAll('\u0672', '\u0670');
    final runs = <TajweedRun>[];
    var at = 0;
    for (final m in _tag.allMatches(html)) {
      if (m.start > at) runs.add(TajweedRun(html.substring(at, m.start), null));
      final rule = m.group(1);
      if (rule != null) runs.add(TajweedRun(m.group(2)!, TajweedRule.byTag[rule]));
      at = m.end;
    }
    if (at < html.length) runs.add(TajweedRun(html.substring(at), null));
    // The verse ends with a space before its number.
    while (runs.isNotEmpty && runs.last.rule == null && runs.last.text.trim().isEmpty) {
      runs.removeLast();
    }
    if (runs.isNotEmpty && runs.last.rule == null) runs[runs.length - 1] = TajweedRun(runs.last.text.trimRight(), null);
    // A mark that starts a run belongs to the letter before it: drawn on its own it shows as a dotted circle.
    for (var i = 1; i < runs.length; i++) {
      final text = runs[i].text;
      var n = 0;
      while (n < text.length && _isMark(text.codeUnitAt(n))) {
        n++;
      }
      if (n == 0) continue;
      runs[i - 1] = TajweedRun(runs[i - 1].text + text.substring(0, n), runs[i - 1].rule);
      runs[i] = TajweedRun(text.substring(n), runs[i].rule);
    }
    runs.removeWhere((r) => r.text.isEmpty);
    return runs;
  }

  static bool _isMark(int c) =>
      (c >= 0x064B && c <= 0x065F) || c == 0x0670 || (c >= 0x06D6 && c <= 0x06ED && c != 0x06DE && c != 0x06E5 && c != 0x06E6 && c != 0x06E9) ||
      (c >= 0x08D3 && c <= 0x08FF);
}
