import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_model.dart';
import '../core/quran.dart';
import '../data/glyph_db.dart';
import '../data/page_words.dart';
import 'common.dart';
import 'page_widget.dart' show invertsInk;

/// Memorisation: words hidden on the page, revealed word by word, mistakes marked, the surahs memorised and a
/// khatmah plan. Kept on this device (shared preferences), not synced.
class MemoriseState extends ChangeNotifier {
  final SharedPreferences _prefs;
  MemoriseState(this._prefs) {
    hideWords = _prefs.getBool('memo/hide') ?? false;
    hintFirstWord = _prefs.getBool('memo/hint') ?? false;
    dimOthers = _prefs.getBool('memo/dim') ?? false;
    allahBlack = _prefs.getBool('allahBlack') ?? false;
    tajweed = _prefs.getBool('tajweed') ?? false;
    for (final s in _prefs.getStringList('memo/mistakes') ?? const <String>[]) {
      final parts = s.split(':');
      if (parts.length == 3) {
        mistakes.add(WordRef(AyahKey(int.parse(parts[0]), int.parse(parts[1])), int.parse(parts[2])));
      }
    }
    final states = _prefs.getString('memo/surahs');
    if (states != null) {
      (jsonDecode(states) as Map<String, dynamic>).forEach(
        (k, v) => surahStates[int.parse(k)] = SurahState.values[v as int],
      );
    }
    final revised = _prefs.getString('memo/revised');
    if (revised != null) {
      (jsonDecode(revised) as Map<String, dynamic>).forEach(
        (k, v) => revisedOn[int.parse(k)] = DateTime.parse(v as String),
      );
    }
    khatmahDays = _prefs.getInt('khatmah/days');
    final start = _prefs.getString('khatmah/start');
    khatmahStart = start == null ? null : DateTime.parse(start);
    khatmahDone = _prefs.getInt('khatmah/done') ?? 0;
  }

  void _save() {
    _prefs
      ..setBool('memo/hide', hideWords)
      ..setBool('memo/hint', hintFirstWord)
      ..setBool('memo/dim', dimOthers)
      ..setBool('allahBlack', allahBlack)
      ..setBool('tajweed', tajweed)
      ..setStringList('memo/mistakes', [for (final m in mistakes) '${m.key.sura}:${m.key.ayah}:${m.position}'])
      ..setString('memo/surahs', jsonEncode({for (final e in surahStates.entries) '${e.key}': e.value.index}))
      ..setString(
        'memo/revised',
        jsonEncode({for (final e in revisedOn.entries) '${e.key}': e.value.toIso8601String()}),
      );
    final days = khatmahDays, start = khatmahStart;
    if (days == null || start == null) {
      _prefs
        ..remove('khatmah/days')
        ..remove('khatmah/start');
    } else {
      _prefs
        ..setInt('khatmah/days', days)
        ..setString('khatmah/start', start.toIso8601String());
    }
    _prefs.setInt('khatmah/done', khatmahDone);
  }

  /// Applies a change, saves and redraws.
  void update(void Function() change) {
    change();
    _save();
    notifyListeners();
  }

  // MARK: On the page

  /// Hide every word, keeping the verse-end numbers (the last glyph of each ayah).
  bool hideWords = false;

  /// With [hideWords]: how many words of an ayah have been revealed, word by word. Not saved.
  Map<AyahKey, int> revealed = {};

  /// With [hideWords]: show each ayah's first word faintly, as a hint.
  bool hintFirstWord = false;

  /// With [hideWords]: the ayah shown in full while it is pressed.
  AyahKey? peek;

  /// Taps on the page mark or unmark words as mistakes, instead of selecting ayahs.
  bool markMistakes = false;

  /// Dim every ayah but the one being recited.
  bool dimOthers = false;

  AyahKey? _focus;

  /// The ayah left undimmed: the one being recited, when [dimOthers] is on.
  AyahKey? get focus => _focus ?? (dimOthers ? model.audio.current : null);
  set focus(AyahKey? key) => _focus = key;

  /// Words marked as recited wrongly.
  Set<WordRef> mistakes = {};

  /// Draw the word Allah in the ink colour instead of red.
  bool allahBlack = false;

  /// The printed page's lines redrawn in colour by the rules of tajweed (see tajweed_page.dart), same layout.
  bool tajweed = false;

  // MARK: Sync

  /// What follows the reader to other devices: surahs memorised, mistakes, the khatmah plan and these settings.
  Map<String, Object?> snapshot() => {
        for (final e in surahStates.entries)
          'ms/${e.key}': {'s': e.value.name, if (revisedOn[e.key] != null) 'r': revisedOn[e.key]!.toIso8601String()},
        for (final m in mistakes) 'mk/${m.key.sura}:${m.key.ayah}:${m.position}': true,
        if (khatmahDays != null && khatmahStart != null)
          'khatmah': {'days': khatmahDays, 'start': khatmahStart!.toIso8601String(), 'done': khatmahDone},
        'set/allahBlack': allahBlack,
        'set/tajweed': tajweed,
        'set/hint': hintFirstWord,
        'set/dim': dimOthers,
      };

  /// Applies one item from another device; returns whether it was one of these.
  bool applySynced(String key, Object? value, {required bool deleted}) {
    final v = value is Map ? value.cast<String, Object?>() : const <String, Object?>{};
    if (key.startsWith('ms/')) {
      final sura = int.tryParse(key.substring(3));
      if (sura == null || sura < 1 || sura > 114) return true;
      final state = SurahState.values.asNameMap()[v['s']];
      if (deleted || state == null || state == SurahState.notYet) {
        surahStates.remove(sura);
      } else {
        surahStates[sura] = state;
      }
      final r = DateTime.tryParse('${v['r']}');
      if (r != null) revisedOn[sura] = r;
    } else if (key.startsWith('mk/')) {
      final parts = key.substring(3).split(':').map(int.tryParse).toList();
      if (parts.length != 3 || parts.contains(null)) return true;
      final word = WordRef(AyahKey(parts[0]!, parts[1]!), parts[2]!);
      if (deleted) {
        mistakes.remove(word);
      } else {
        mistakes.add(word);
      }
    } else if (key == 'khatmah') {
      if (deleted) {
        khatmahDays = null;
        khatmahStart = null;
        khatmahDone = 0;
      } else if (v['days'] is int && DateTime.tryParse('${v['start']}') != null) {
        khatmahDays = v['days'] as int;
        khatmahStart = DateTime.parse('${v['start']}');
        khatmahDone = v['done'] is int ? v['done'] as int : 0;
      }
    } else if (!deleted && value is bool && key.startsWith('set/')) {
      switch (key.substring(4)) {
        case 'allahBlack':
          allahBlack = value;
        case 'tajweed':
          tajweed = value;
        case 'hint':
          hintFirstWord = value;
        case 'dim':
          dimOthers = value;
        default:
          return false;
      }
    } else {
      return false;
    }
    return true;
  }

  /// Saves and redraws after [applySynced].
  void syncedChanges() => update(() {});

  void setHideWords(bool on) => update(() {
    hideWords = on;
    revealed = {};
    peek = null;
  });

  /// Reveals the next word of [key] (the whole ayah once every word is out, then hides it again).
  void revealNext(AyahKey key) {
    final db = model.db;
    if (db == null) return;
    final words = db.glyphTotal(key) - 1;
    final n = (revealed[key] ?? 0) + 1;
    revealed = {...revealed, key: n > words ? 0 : n};
    notifyListeners();
  }

  /// The next hidden word in reading order on the pages in view (a TV remote's OK button). Wraps to hidden.
  void revealNextInView() {
    final db = model.db;
    if (db == null) return;
    final ayahs = [for (final p in model.visiblePages()) ...db.ayahs(p)];
    for (final k in ayahs) {
      if ((revealed[k] ?? 0) < db.glyphTotal(k) - 1) return revealNext(k);
    }
    revealAll(false);
  }

  void revealAll(bool on) {
    final db = model.db;
    if (db == null) return;
    revealed = on
        ? {
            for (final p in model.visiblePages())
              for (final k in db.ayahs(p)) k: db.glyphTotal(k),
          }
        : {};
    notifyListeners();
  }

  void setPeek(AyahKey? key) {
    if (peek == key) return;
    peek = key;
    notifyListeners();
  }

  void toggleMistake(WordRef word) => update(() {
    if (!mistakes.remove(word)) mistakes.add(word);
  });

  /// Clears the mistakes marked on [pages], or everywhere.
  void clearMistakes({Iterable<int>? pages}) => update(() {
    final db = model.db;
    if (pages == null || db == null) return mistakes.clear();
    final keys = {for (final p in pages) ...db.ayahs(p)};
    mistakes.removeWhere((m) => keys.contains(m.key));
  });

  // MARK: Surahs memorised

  final Map<int, SurahState> surahStates = {};
  final Map<int, DateTime> revisedOn = {};

  SurahState stateOf(int sura) => surahStates[sura] ?? SurahState.notYet;

  void setState(int sura, SurahState state) => update(() {
    if (state == SurahState.notYet) {
      surahStates.remove(sura);
    } else {
      surahStates[sura] = state;
    }
  });

  void markRevised(int sura) => update(() => revisedOn[sura] = DateTime.now());

  /// Surahs being revised, then memorised ones not revised in the last week (oldest first).
  List<int> dueToday() {
    final now = DateTime.now();
    final revising = [
      for (final e in surahStates.entries)
        if (e.value == SurahState.revising) e.key,
    ]..sort();
    final stale = [
      for (final e in surahStates.entries)
        if (e.value == SurahState.memorised && now.difference(revisedOn[e.key] ?? DateTime(2000)).inDays >= 7) e.key,
    ]..sort((a, b) => (revisedOn[a] ?? DateTime(2000)).compareTo(revisedOn[b] ?? DateTime(2000)));
    return [...revising.where((s) => !_revisedToday(s)), ...stale];
  }

  bool _revisedToday(int sura) {
    final r = revisedOn[sura];
    final now = DateTime.now();
    return r != null && r.year == now.year && r.month == now.month && r.day == now.day;
  }

  // MARK: Khatmah

  int? khatmahDays;
  DateTime? khatmahStart;

  /// Daily portions read so far.
  int khatmahDone = 0;

  /// A plan with portions left to read.
  bool get khatmahRunning => khatmahDays != null && nextPortion != null;

  int get pagesPerDay => ((Quran.pageCount) / (khatmahDays ?? 30)).ceil();

  /// The next portion to read: its first and last page (1-based), or null when the khatmah is finished.
  (int, int)? get nextPortion {
    final first = khatmahDone * pagesPerDay + 1;
    if (first > Quran.pageCount) return null;
    return (first, (first + pagesPerDay - 1).clamp(1, Quran.pageCount));
  }

  /// Day of the plan today (1-based).
  int get khatmahDay {
    final s = khatmahStart;
    if (s == null) return 1;
    final today = DateTime.now();
    return DateTime(today.year, today.month, today.day).difference(DateTime(s.year, s.month, s.day)).inDays + 1;
  }

  void startKhatmah(int days) => update(() {
    khatmahDays = days;
    khatmahStart = DateTime.now();
    khatmahDone = 0;
  });

  void stopKhatmah() => update(() {
    khatmahDays = null;
    khatmahStart = null;
    khatmahDone = 0;
  });

  void portionDone() => update(() => khatmahDone++);
}

enum SurahState { notYet, revising, memorised }

MemoriseState get memorise => model.memo;

/// The word under [point] (in page units), the ayah-end marker excluded.
WordRef? wordAt(Offset point, int page) {
  final db = model.db;
  if (db == null) return null;
  for (final g in db.glyphs(page)) {
    if (g.rect.inflate(2).contains(point) && g.position < db.glyphTotal(g.key)) return WordRef(g.key, g.position);
  }
  return null;
}

/// The colour the page's ink sits on, used to mask words.
Color paperColour(BuildContext context) => switch (model.theme) {
  PageTheme.coloured => AppColors.parchment,
  PageTheme.night => AppColors.night,
  PageTheme.classic => invertsInk(context) ? AppColors.paperDark : AppColors.paperLight,
};

/// What hiding words draws on a page, in page units: paper over each line, then the parts that stay shown.
class HiddenLayers {
  final List<Rect> masks = [], bars = [], shown = [], hints = [];

  /// Words left showing, so the name of Allah among them can stay red.
  final Set<WordRef> shownWords = {};

  HiddenLayers(GlyphDB db, int page) {
    final m = memorise;
    final glyphs = db.glyphs(page);
    final lines = <int, Rect>{};
    for (final g in glyphs) {
      lines[g.line] = lines[g.line]?.expandToInclude(g.rect) ?? g.rect;
    }
    // Each line's band reaches halfway to its neighbours, so the marks above and below the words are covered too.
    final bands = <int, Rect>{};
    for (final e in lines.entries) {
      final r = e.value;
      final above = lines[e.key - 1], below = lines[e.key + 1];
      final top = above == null ? r.top - 22 : (above.bottom + r.top) / 2;
      final bottom = below == null ? r.bottom + 10 : (r.bottom + below.top) / 2;
      bands[e.key] = Rect.fromLTRB(r.left - 8, top, r.right + 8, bottom);
    }
    masks.addAll(bands.values);
    for (final g in glyphs) {
      final band = bands[g.line]!;
      final column = Rect.fromLTRB(g.rect.left - 1, band.top, g.rect.right + 1, band.bottom);
      final marker = g.position == db.glyphTotal(g.key);
      if (marker || g.key == m.peek || g.position <= (m.revealed[g.key] ?? 0)) {
        shown.add(column);
        shownWords.add(WordRef(g.key, g.position));
      } else if (m.hintFirstWord && g.position == 1) {
        hints.add(column);
      } else {
        bars.add(g.rect);
      }
    }
  }
}

/// Paper over the hidden lines, with a faint bar where each hidden word was, so a line keeps its shape.
class HidePainter extends CustomPainter {
  final HiddenLayers layers;
  final double scale;
  final Color paper;
  final Color ink;
  HidePainter(this.layers, this.scale, this.paper, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final mask = Paint()..color = paper;
    for (final r in layers.masks) {
      canvas.drawRect(Rect.fromLTRB(r.left * scale, r.top * scale, r.right * scale, r.bottom * scale), mask);
    }
    final bar = Paint()..color = ink.withValues(alpha: 0.10);
    for (final r in layers.bars) {
      final h = r.height * scale * 0.2;
      final y = r.center.dy * scale;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(r.left * scale + 2, y - h / 2, r.right * scale - 2, y + h / 2),
          Radius.circular(h / 2),
        ),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(HidePainter old) => true;
}

/// Dims the ayahs but the one being recited, and marks words recited wrongly.
class MarksPainter extends CustomPainter {
  final int page;
  final double scale;
  final Color paper;
  MarksPainter(this.page, this.scale, this.paper);

  static bool active() => memorise.focus != null || memorise.mistakes.isNotEmpty;

  Rect _view(Rect r, double d) =>
      Rect.fromLTRB(r.left * scale - d, r.top * scale - d, r.right * scale + d, r.bottom * scale + d);

  @override
  void paint(Canvas canvas, Size size) {
    final db = model.db;
    if (db == null) return;
    final glyphs = db.glyphs(page);
    final m = memorise;
    if (m.focus != null) {
      final dim = Paint()..color = paper.withValues(alpha: 0.72);
      for (final g in glyphs) {
        if (g.key != m.focus) canvas.drawRect(_view(g.rect, 3), dim);
      }
    }
    if (m.mistakes.isNotEmpty) {
      final fill = Paint()..color = const Color(0xFFD9433A).withValues(alpha: 0.16);
      final line = Paint()
        ..color = const Color(0xFFD9433A)
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke;
      for (final g in glyphs) {
        if (!m.mistakes.contains(WordRef(g.key, g.position))) continue;
        final v = _view(g.rect, 1);
        canvas.drawRRect(RRect.fromRectAndRadius(v, const Radius.circular(4)), fill);
        final path = Path()..moveTo(v.left, v.bottom - 1);
        for (var x = v.left; x < v.right; x += 6) {
          path.relativeQuadraticBezierTo(1.5, 3, 3, 0);
          path.relativeQuadraticBezierTo(1.5, -3, 3, 0);
        }
        canvas.drawPath(path, line);
      }
    }
  }

  @override
  bool shouldRepaint(MarksPainter old) => true;
}
