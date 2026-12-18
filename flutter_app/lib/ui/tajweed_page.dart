import 'package:flutter/material.dart';

import '../app_model.dart';
import '../core/l10n.dart';
import '../data/glyph_db.dart';
import '../data/tajweed.dart';

/// The printed page's word lines redrawn in the page's colour tajweed font, each in its own line's place, over
/// paper: the surah headers and basmalas stay from the page image, and the layout doesn't change.
class TajweedLayer extends StatelessWidget {
  final int page;
  final double scale;
  final Color paper, ink;
  const TajweedLayer({super.key, required this.page, required this.scale, required this.paper, required this.ink});

  @override
  Widget build(BuildContext context) {
    final store = model.tajweed;
    final data = store.page(page), db = model.db;
    if (data == null || db == null) {
      if (data == null) Future.microtask(() => store.ensure(page));
      final error = store.errors[page];
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: error == null
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : ActionChip(
                  avatar: const Icon(Icons.refresh, size: 18),
                  label: Text(tr('The tajweed colours need the internet the first time.')),
                  onPressed: () => store.ensure(page),
                ),
        ),
      );
    }
    return CustomPaint(
      painter: _TajweedPainter(
        data,
        lineBands(db, page),
        inkWidths(db, page),
        scale,
        paper,
        ink,
      ),
    );
  }
}

class _TajweedPainter extends CustomPainter {
  final TajweedPage data;
  final Map<int, ({Rect words, Rect band})> bands;
  final Map<int, double> inks;
  final double scale;
  final Color paper, ink;
  _TajweedPainter(this.data, this.bands, this.inks, this.scale, this.paper, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final cover = Paint()..color = paper;
    final family = ink.computeLuminance() > 0.5 ? data.darkFamily : data.family;
    TextPainter painter(String text, double fontSize) => TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontFamily: family, fontSize: fontSize, color: ink)),
          textDirection: TextDirection.rtl,
        )..layout();
    final byLine = <int, List<String>>{};
    for (final w in data.words) {
      (byLine[w.line] ??= []).add(w.code);
    }
    for (final MapEntry(key: line, value: codes) in byLine.entries) {
      final printed = bands[line], inked = inks[line];
      if (printed == null || inked == null) continue;
      final band = printed.band, box = printed.words;
      canvas.drawRect(
          Rect.fromLTRB(band.left * scale, band.top * scale, band.right * scale, band.bottom * scale), cover);
      // The letters are as big as the printed ones (the words' ink spans what the printed words' ink spans), and
      // the room left is shared between the words, so the line fills the printed line from edge to edge.
      final probes = [for (final c in codes) painter(c, 100)];
      final drawn = probes.fold(0.0, (sum, p) => sum + p.width);
      for (final p in probes) {
        p.dispose();
      }
      final fontSize = (100 * inked * scale / drawn).clamp(1.0, 100 * box.width * scale / drawn);
      final words = [for (final c in codes) painter(c, fontSize)];
      final used = words.fold(0.0, (sum, p) => sum + p.width);
      final gap = words.length > 1 ? (box.width * scale - used) / (words.length - 1) : 0.0;
      final middle = box.center.dy * scale;
      // Right to left.
      var x = words.length > 1 ? box.right * scale : box.center.dx * scale + used / 2;
      for (final w in words) {
        x -= w.width;
        w.paint(canvas, Offset(x, middle - w.height / 2));
        x -= gap;
        w.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_TajweedPainter old) =>
      old.data != data || old.inks != inks || old.scale != scale || old.paper != paper || old.ink != ink;
}

/// How wide each line's words are without the spaces between them, from the printed page's word boxes.
Map<int, double> inkWidths(GlyphDB db, int page) {
  final widths = <int, double>{};
  for (final g in db.glyphs(page)) {
    widths[g.line] = (widths[g.line] ?? 0) + g.rect.width;
  }
  return widths;
}

/// Each word line of a page: the box around its words, and a band reaching halfway to the lines around it.
Map<int, ({Rect words, Rect band})> lineBands(GlyphDB db, int page) {
  final lines = <int, Rect>{};
  for (final g in db.glyphs(page)) {
    lines[g.line] = lines[g.line]?.expandToInclude(g.rect) ?? g.rect;
  }
  return {
    for (final e in lines.entries)
      e.key: (
        words: e.value,
        band: Rect.fromLTRB(
          e.value.left - 8,
          lines[e.key - 1] == null ? e.value.top - 22 : (lines[e.key - 1]!.bottom + e.value.top) / 2,
          e.value.right + 8,
          lines[e.key + 1] == null ? e.value.bottom + 10 : (e.value.bottom + lines[e.key + 1]!.top) / 2,
        ),
      ),
  };
}
