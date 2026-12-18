import 'package:flutter/material.dart';

import '../app_model.dart';
import '../core/quran.dart';
import '../data/glyph_db.dart';
import '../data/page_words.dart';
import 'common.dart';
import 'page_widget.dart' show invertsInk;

/// Memorisation views drawn over a page, from the word boxes in ayahinfo_1024.db.
/// Preview of the planned features: nothing here is saved or shown in a menu yet.
class MemoriseView {
  /// Hide every word, keeping the verse-end numbers (the last glyph of each ayah).
  bool hideWords = false;

  /// With [hideWords]: how many words of an ayah have been revealed, word by word.
  Map<AyahKey, int> revealed = {};

  /// With [hideWords]: show each ayah's first word faintly, as a hint.
  bool hintFirstWord = false;

  /// With [hideWords]: an ayah shown in full while it is pressed.
  AyahKey? peek;

  /// Dim every ayah but this one (the one being recited).
  AyahKey? focus;

  /// Words marked as mistakes while revising.
  Set<WordRef> mistakes = {};

  /// Draw the word Allah in the ink colour instead of red.
  bool allahBlack = false;
}

final memorise = MemoriseView();

/// The colour the page's ink sits on, used to mask words.
Color paperColour(BuildContext context) => switch (model.theme) {
  PageTheme.coloured => AppColors.parchment,
  PageTheme.night => AppColors.night,
  PageTheme.classic => invertsInk(context) ? AppColors.paperDark : AppColors.paperLight,
};

/// What hiding words draws on a page, in page units: paper over each line, then the parts that stay shown.
class HiddenLayers {
  final List<Rect> masks = [], bars = [], shown = [], hints = [];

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
