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
    return CustomPaint(painter: _TajweedPainter(data, lineBands(db, page), scale, paper, ink));
  }
}

class _TajweedPainter extends CustomPainter {
  final TajweedPage data;
  final Map<int, ({Rect words, Rect band})> bands;
  final double scale;
  final Color paper, ink;
  _TajweedPainter(this.data, this.bands, this.scale, this.paper, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final cover = Paint()..color = paper;
    for (final e in bands.entries) {
      final text = data.lines[e.key];
      if (text == null) continue;
      final words = e.value.words, band = e.value.band;
      canvas.drawRect(
          Rect.fromLTRB(band.left * scale, band.top * scale, band.right * scale, band.bottom * scale), cover);
      // Sized so the line spans the printed line's width, and centred on it.
      TextPainter painter(double fontSize) => TextPainter(
            text: TextSpan(
              text: text,
              style: TextStyle(
                fontFamily: ink.computeLuminance() > 0.5 ? data.darkFamily : data.family,
                fontSize: fontSize,
                color: ink,
              ),
            ),
            textDirection: TextDirection.rtl,
          )..layout();
      final probe = painter(100);
      final fontSize = 100 * words.width * scale / probe.width;
      probe.dispose();
      final line = painter(fontSize);
      final centre = words.center * scale;
      line.paint(canvas, centre - Offset(line.width / 2, line.height / 2));
      line.dispose();
    }
  }

  @override
  bool shouldRepaint(_TajweedPainter old) =>
      old.data != data || old.scale != scale || old.paper != paper || old.ink != ink;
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
