import 'dart:typed_data';
import 'dart:ui' show Color;

/// Removes the hairline frames left in some colour layers of the King Fahd Complex tajweed page fonts: two
/// rectangles a few units apart (straight or slightly rotated), which draw a faint box around a mark.
///
/// Only COLR (version 0) layer glyphs are touched. Each such glyph is rewritten in place without the frame's
/// two outlines: the result is never longer than the original, so no table moves or changes size.
Uint8List removeLayerFrames(Uint8List font) {
  final data = ByteData.sublistView(font);
  final tables = <String, (int offset, int length)>{};
  final count = data.getUint16(4);
  for (var i = 0; i < count; i++) {
    final at = 12 + 16 * i;
    final tag = String.fromCharCodes(font.sublist(at, at + 4));
    tables[tag] = (data.getUint32(at + 8), data.getUint32(at + 12));
  }
  final colr = tables['COLR'], glyf = tables['glyf'], loca = tables['loca'], head = tables['head'];
  if (colr == null || glyf == null || loca == null || head == null) return font;
  if (data.getUint16(colr.$1) != 0) return font;
  final longLoca = data.getInt16(head.$1 + 50) == 1;
  int start(int gid) =>
      glyf.$1 + (longLoca ? data.getUint32(loca.$1 + 4 * gid) : data.getUint16(loca.$1 + 2 * gid) * 2);

  final layers = <int>{};
  final layerOffset = data.getUint32(colr.$1 + 8), layerCount = data.getUint16(colr.$1 + 12);
  for (var i = 0; i < layerCount; i++) {
    layers.add(data.getUint16(colr.$1 + layerOffset + 4 * i));
  }
  for (final gid in layers) {
    final from = start(gid), to = start(gid + 1);
    if (to - from < 10) continue;
    final glyph = _SimpleGlyph.parse(ByteData.sublistView(font, from, to));
    if (glyph == null || !glyph.dropFrames()) continue;
    final bytes = glyph.encode();
    if (bytes.length > to - from) continue;
    font.setRange(from, from + bytes.length, bytes);
    font.fillRange(from + bytes.length, to, 0);
  }
  return font;
}

class _Point {
  final int x, y;
  final bool onCurve;
  const _Point(this.x, this.y, this.onCurve);
}

class _SimpleGlyph {
  List<List<_Point>> contours;
  final Uint8List instructions;
  _SimpleGlyph(this.contours, this.instructions);

  static _SimpleGlyph? parse(ByteData d) {
    final n = d.getInt16(0);
    if (n <= 0) return null;
    var at = 10;
    final ends = [for (var i = 0; i < n; i++) d.getUint16(at + 2 * i)];
    at += 2 * n;
    final instructionLength = d.getUint16(at);
    at += 2;
    final instructions = Uint8List.fromList(d.buffer.asUint8List(d.offsetInBytes + at, instructionLength));
    at += instructionLength;
    final total = ends.last + 1;
    final flags = <int>[];
    while (flags.length < total) {
      final f = d.getUint8(at++);
      flags.add(f);
      if (f & 8 != 0) {
        for (var r = d.getUint8(at++); r > 0; r--) {
          flags.add(f);
        }
      }
    }
    List<int> coordinates(int shortBit, int sameBit) {
      final values = <int>[];
      var v = 0;
      for (final f in flags) {
        if (f & shortBit != 0) {
          final b = d.getUint8(at++);
          v += f & sameBit != 0 ? b : -b;
        } else if (f & sameBit == 0) {
          v += d.getInt16(at);
          at += 2;
        }
        values.add(v);
      }
      return values;
    }

    final xs = coordinates(2, 16), ys = coordinates(4, 32);
    final contours = <List<_Point>>[];
    var first = 0;
    for (final end in ends) {
      contours.add([for (var i = first; i <= end; i++) _Point(xs[i], ys[i], flags[i] & 1 != 0)]);
      first = end + 1;
    }
    return _SimpleGlyph(contours, instructions);
  }

  /// Drops each pair of neighbouring four-corner outlines, one just inside the other. True if any went.
  bool dropFrames() {
    bool corners(List<_Point> c) => c.length == 4 && c.every((p) => p.onCurve);
    (int, int, int, int) box(List<_Point> c) => (
          c.map((p) => p.x).reduce((a, b) => a < b ? a : b),
          c.map((p) => p.y).reduce((a, b) => a < b ? a : b),
          c.map((p) => p.x).reduce((a, b) => a > b ? a : b),
          c.map((p) => p.y).reduce((a, b) => a > b ? a : b),
        );
    final kept = <List<_Point>>[];
    var dropped = false;
    for (var i = 0; i < contours.length; i++) {
      if (i + 1 < contours.length && corners(contours[i]) && corners(contours[i + 1])) {
        final a = box(contours[i]), b = box(contours[i + 1]);
        final gap = [a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3, a.$4 - b.$4].map((v) => v.abs());
        final size = (a.$3 - a.$1) + (a.$4 - a.$2);
        if (size > 0 && gap.every((g) => g <= size / 20)) {
          i++;
          dropped = true;
          continue;
        }
      }
      kept.add(contours[i]);
    }
    contours = kept;
    return dropped;
  }

  Uint8List encode() {
    final out = BytesBuilder();
    void u16(int v) => out.add([(v >> 8) & 0xff, v & 0xff]);
    final points = contours.expand((c) => c).toList();
    if (points.isEmpty) {
      // An empty outline: no contours, a zero box.
      for (var i = 0; i < 5; i++) {
        u16(0);
      }
      return out.toBytes();
    }
    u16(contours.length);
    u16(points.map((p) => p.x).reduce((a, b) => a < b ? a : b));
    u16(points.map((p) => p.y).reduce((a, b) => a < b ? a : b));
    u16(points.map((p) => p.x).reduce((a, b) => a > b ? a : b));
    u16(points.map((p) => p.y).reduce((a, b) => a > b ? a : b));
    var end = -1;
    for (final c in contours) {
      end += c.length;
      u16(end);
    }
    u16(instructions.length);
    out.add(instructions);
    final flags = <int>[], xBytes = <int>[], yBytes = <int>[];
    var px = 0, py = 0;
    for (final p in points) {
      var f = p.onCurve ? 1 : 0;
      int axis(int delta, int shortBit, int sameBit, List<int> bytes) {
        if (delta == 0) return sameBit;
        if (delta.abs() < 256) {
          bytes.add(delta.abs());
          return shortBit | (delta > 0 ? sameBit : 0);
        }
        bytes.addAll([(delta >> 8) & 0xff, delta & 0xff]);
        return 0;
      }

      f |= axis(p.x - px, 2, 16, xBytes);
      f |= axis(p.y - py, 4, 32, yBytes);
      px = p.x;
      py = p.y;
      flags.add(f);
    }
    for (var i = 0; i < flags.length;) {
      var run = 1;
      while (i + run < flags.length && flags[i + run] == flags[i] && run < 256) {
        run++;
      }
      if (run > 1) {
        out.add([flags[i] | 8, run - 1]);
      } else {
        out.addByte(flags[i]);
      }
      i += run;
    }
    out
      ..add(xBytes)
      ..add(yBytes);
    return out.toBytes();
  }
}

/// A copy of a colour font for dark pages: its near-black colours (the ink) turned to [ink] and its near-white
/// ones to [paper]. The tajweed page fonts give their ink as black, not as the text colour.
Uint8List withInk(Uint8List font, Color ink, Color paper) {
  final out = Uint8List.fromList(font);
  final data = ByteData.sublistView(out);
  final count = data.getUint16(4);
  for (var i = 0; i < count; i++) {
    final at = 12 + 16 * i;
    if (String.fromCharCodes(out.sublist(at, at + 4)) != 'CPAL') continue;
    final cpal = data.getUint32(at + 8);
    final records = data.getUint16(cpal + 6), first = cpal + data.getUint32(cpal + 8);
    for (var r = 0; r < records; r++) {
      final c = first + 4 * r; // blue, green, red, alpha
      final dark = out[c] < 40 && out[c + 1] < 40 && out[c + 2] < 40;
      final light = out[c] > 200 && out[c + 1] > 200 && out[c + 2] > 200;
      if (dark || light) {
        // Ink becomes [ink]; the light fills (inside the verse-number circles) become [paper].
        final to = dark ? ink : paper;
        out
          ..[c] = (to.b * 255).round()
          ..[c + 1] = (to.g * 255).round()
          ..[c + 2] = (to.r * 255).round();
      }
    }
  }
  return out;
}
