import '../app_model.dart';
import '../core/quran.dart';
import '../data/text_library.dart';

/// A verse worded like another (mutashabihat), found from the Arabic search text: the longest run of words
/// the two share, in order.
class SimilarVerse {
  final AyahKey key;

  /// Words shared in a row, and the share of the shorter verse they cover.
  final int run;
  final double cover;
  final bool identical;
  const SimilarVerse(this.key, this.run, this.cover, this.identical);
}

class SimilarVerses {
  SimilarVerses._();
  static final shared = SimilarVerses._();

  final Map<AyahKey, List<String>> _words = {};
  final Map<String, List<AyahKey>> _byTrigram = {};

  bool get ready => _words.isNotEmpty;

  /// Indexes every verse once (about 6,200), when the search text is loaded.
  bool _build() {
    if (ready) return true;
    final db = model.db;
    if (db == null) return false;
    for (var s = 1; s <= 114; s++) {
      for (var a = 1; a <= db.ayahCounts[s]; a++) {
        final key = AyahKey(s, a);
        final t = model.text.text(Edition.arabicSearch.id, key);
        if (t == null) {
          _words.clear();
          _byTrigram.clear();
          return false;
        }
        final w = t.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
        _words[key] = w;
        for (var i = 0; i + 2 < w.length; i++) {
          (_byTrigram['${w[i]} ${w[i + 1]} ${w[i + 2]}'] ??= []).add(key);
        }
      }
    }
    return true;
  }

  /// Verses elsewhere sharing at least four words in a row with [key] that cover half of the shorter verse,
  /// closest first. Null while the search text isn't loaded.
  List<SimilarVerse>? of(AyahKey key, {int limit = 4}) {
    if (!_build()) return null;
    final mine = _words[key];
    if (mine == null || mine.length < 3) return const [];
    final candidates = <AyahKey>{};
    for (var i = 0; i + 2 < mine.length; i++) {
      final list = _byTrigram['${mine[i]} ${mine[i + 1]} ${mine[i + 2]}'];
      // A phrase found in very many verses (a formula) says nothing about this verse in particular.
      if (list != null && list.length < 40) candidates.addAll(list);
    }
    candidates.remove(key);
    final found = <SimilarVerse>[];
    for (final other in candidates) {
      final theirs = _words[other]!;
      final run = _longestRun(mine, theirs);
      final shorter = mine.length < theirs.length ? mine.length : theirs.length;
      final cover = run / shorter;
      if (run >= 4 && cover >= 0.5) {
        found.add(SimilarVerse(other, run, cover, run == mine.length && run == theirs.length));
      }
    }
    found.sort((a, b) => b.cover.compareTo(a.cover) != 0 ? b.cover.compareTo(a.cover) : b.run.compareTo(a.run));
    return found.take(limit).toList();
  }

  static int _longestRun(List<String> a, List<String> b) {
    var best = 0;
    final prev = List.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      var diag = 0;
      for (var j = 1; j <= b.length; j++) {
        final up = prev[j];
        prev[j] = a[i - 1] == b[j - 1] ? diag + 1 : 0;
        if (prev[j] > best) best = prev[j];
        diag = up;
      }
    }
    return best;
  }
}
