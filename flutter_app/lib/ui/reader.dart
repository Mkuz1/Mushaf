import 'dart:ui' show DisplayFeatureState, DisplayFeatureType, PointerDeviceKind;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/subjects.dart';
import '../app_model.dart';
import '../core/quran.dart';
import 'common.dart';
import 'memorise_screens.dart';
import 'page_widget.dart';
import 'sync_settings.dart';

/// A vertical hinge or fold, in global coordinates, that a two-page spread should straddle.
Rect? verticalFold(MediaQueryData mq) {
  for (final f in mq.displayFeatures) {
    if (f.type == DisplayFeatureType.cutout) continue;
    if (f.bounds.height >= mq.size.height * 0.9 && f.bounds.width < mq.size.width / 3) return f.bounds;
  }
  return null;
}

/// A horizontal fold (a foldable half-opened like a laptop), in global coordinates.
Rect? horizontalFold(MediaQueryData mq) {
  for (final f in mq.displayFeatures) {
    if (f.type == DisplayFeatureType.cutout || f.state != DisplayFeatureState.postureHalfOpened) continue;
    if (f.bounds.width >= mq.size.width * 0.9 && f.bounds.height < mq.size.height / 3) return f.bounds;
  }
  return null;
}

/// One page or a two-page spread, turned right-to-left like the printed mushaf.
class MushafReader extends StatefulWidget {
  /// The hinge, when the reader spans the whole screen width on an unfolded device.
  final Rect? fold;

  /// Space kept free at the bottom for the floating dock, so it never covers the page.
  final double bottomInset;

  /// Full screen: the page gets nearly all the room, with only a hairline margin.
  final bool edgeToEdge;
  const MushafReader({super.key, this.fold, this.bottomInset = 0, this.edgeToEdge = false});

  @override
  State<MushafReader> createState() => _MushafReaderState();
}

class _MushafReaderState extends State<MushafReader> {
  PageController? _controller;
  bool? _dual;
  DateTime _lastWheel = DateTime(0);

  /// The zoom of each page or spread on screen, by index; only one is ever zoomed.
  final _zooms = <int, _PinchZoomState>{};
  bool _zoomed = false;

  void _zoomChanged() {
    final z = _zooms.values.any((s) => s.zoomed);
    if (z != _zoomed) setState(() => _zoomed = z);
  }

  _PinchZoomState? get _shownZoom {
    final c = _controller;
    if (c == null || !c.hasClients || c.page == null) return null;
    return _zooms[c.page!.round()];
  }

  static int _index(int page, bool dual) => dual ? (page - 1) ~/ 2 : page - 1;
  static int _pageAt(int index, bool dual) => dual ? index * 2 + 1 : index + 1;

  @override
  void initState() {
    super.initState();
    model.addListener(_sync);
  }

  @override
  void dispose() {
    model.removeListener(_sync);
    _controller?.dispose();
    super.dispose();
  }

  /// Follows page changes made elsewhere (sidebar, slider, recitation).
  void _sync() {
    final c = _controller, dual = _dual;
    if (c == null || dual == null || !c.hasClients || c.page == null) return;
    final target = _index(model.page, dual);
    final shown = c.page!.round();
    if (shown == target) return;
    // A page opened from elsewhere starts at its normal size.
    for (final z in _zooms.values) {
      z.reset();
    }
    if ((shown - target).abs() <= 2) {
      c.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      c.jumpToPage(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final ratio = box.maxWidth / box.maxHeight;
      final fold = widget.fold;
      // Two pages side by side need a landscape-ish area; a hinge down the middle makes a natural spread.
      final dual = model.dualPage && (ratio > 0.95 || (fold != null && ratio > 0.7));
      model.effectiveDual = dual;
      if (_dual != dual) {
        _controller?.dispose();
        _controller = PageController(initialPage: _index(model.page, dual), keepPage: false);
        _dual = dual;
      }
      final count = dual ? (Quran.pageCount + 1) ~/ 2 : Quran.pageCount;
      return ModelBuilder(builder: (context) {
        final background = switch (model.theme) {
          PageTheme.classic =>
            MediaQuery.platformBrightnessOf(context) == Brightness.dark ? AppColors.paperDark : AppColors.paperLight,
          PageTheme.coloured =>
            MediaQuery.platformBrightnessOf(context) == Brightness.dark ? AppColors.deskDark : AppColors.parchmentDesk,
          PageTheme.night => AppColors.night,
        };
        return Container(
          color: background,
          child: Stack(fit: StackFit.expand, children: [
            Listener(
              onPointerSignal: (e) {
                // Mouse wheel: one notch turns one page (or spread).
                if (e is! PointerScrollEvent) return;
                final zoom = _shownZoom;
                // Ctrl (or ⌘) with the wheel zooms, as in a browser; a zoomed page scrolls instead of turning.
                final keys = HardwareKeyboard.instance;
                if (zoomEnabled && (keys.isControlPressed || keys.isMetaPressed)) {
                  zoom?.zoomBy(e.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15, e.position);
                  return;
                }
                if (zoom != null && zoom.zoomed) {
                  zoom.panBy(-e.scrollDelta);
                  return;
                }
                if (e.scrollDelta.dy.abs() < e.scrollDelta.dx.abs()) return;
                final now = DateTime.now();
                if (now.difference(_lastWheel).inMilliseconds < 350) return;
                _lastWheel = now;
                model.turn(forward: e.scrollDelta.dy > 0);
              },
              child: ScrollConfiguration(
                behavior: const _DragAnywhere(),
                child: Directionality(
                  // Book order: page 1 on the right, later pages slide in from the left.
                  textDirection: TextDirection.ltr,
                  child: PageView.builder(
                    // A new view for each layout: an existing one keeps its scroll position when the controller
                    // changes, so going from two pages to one with the reader in place (the verse panel opening
                    // beside it on iPhone Duo) landed on page 25 instead of 50.
                    key: ValueKey(dual),
                    controller: _controller,
                    reverse: true,
                    physics: model.swipeEnabled && !_zoomed ? const PageScrollPhysics() : const NeverScrollableScrollPhysics(),
                    itemCount: count,
                    onPageChanged: (i) {
                      final p = _pageAt(i, dual);
                      // Keep the exact page within a spread when it is already showing.
                      if (!dual || _index(model.page, true) != i) model.goTo(p);
                    },
                    itemBuilder: (context, i) => zoomEnabled
                        ? _PinchZoom(
                            index: i,
                            zooms: _zooms,
                            onChanged: _zoomChanged,
                            child: _spread(context, _pageAt(i, dual), dual),
                          )
                        : _spread(context, _pageAt(i, dual), dual),
                  ),
                ),
              ),
            ),
            if (model.showSubjects)
              const Positioned(top: 6, left: 8, right: 8, child: SubjectKey()),
            if (MemoriseBar.visible)
              Positioned(
                  top: 6 + (model.showSubjects ? 36 : 0), left: 8, right: 8, child: const Center(child: MemoriseBar())),
            // The original's brightness control: dims the page without touching the app chrome.
            IgnorePointer(child: Container(color: Colors.black.withValues(alpha: (1 - model.brightness) * 0.75))),
            // Another device is further on (sync): offered above the dock, never forced.
            if (model.offeredPosition != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: widget.bottomInset + 12,
                child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460), child: const SyncedPositionOffer()),
                ),
              ),
          ]),
        );
      });
    });
  }

  Widget _spread(BuildContext context, int first, bool dual) {
    final coloured = model.theme == PageTheme.coloured;
    final side = widget.edgeToEdge ? 4.0 : 12.0;
    final bottom = widget.edgeToEdge ? side : (coloured ? 14.0 : 22.0) + widget.bottomInset;
    // Room above the pages for the subjects' key.
    final pad = EdgeInsets.fromLTRB(side, side + 2 + (model.showSubjects ? 36 : 0) + (MemoriseBar.visible ? 46 : 0), side, bottom);
    if (!dual) {
      return Padding(padding: pad, child: Center(child: MushafPage(page: first, outerEdgeIsRight: true)));
    }
    final right = first, left = first + 1 <= Quran.pageCount ? first + 1 : null;
    final fold = widget.fold;
    Widget pageBox(int? p, bool rightSide) => p == null
        ? const SizedBox()
        : Align(
            alignment: rightSide ? Alignment.centerLeft : Alignment.centerRight,
            child: MushafPage(page: p, outerEdgeIsRight: rightSide),
          );
    if (fold != null) {
      // Each page on its own half of the hinge.
      final width = MediaQuery.sizeOf(context).width;
      return Padding(
        padding: pad,
        child: Row(children: [
          SizedBox(width: fold.left - pad.left, child: pageBox(left, false)),
          SizedBox(width: fold.width),
          SizedBox(width: width - fold.right - pad.right, child: pageBox(right, true)),
        ]),
      );
    }
    return Padding(
      padding: pad,
      child: Row(children: [
        Expanded(child: pageBox(left, false)),
        if (!coloured)
          Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 8), color: Colors.black12)
        else
          const SizedBox(width: 6),
        Expanded(child: pageBox(right, true)),
      ]),
    );
  }
}

/// Pinch to zoom a page or spread, from its normal size up to four times; nothing else changes.
///
/// Only two fingers (or a trackpad pinch, or Ctrl/⌘ with the wheel) zoom, so a double tap still plays
/// the verse. While zoomed, one finger moves around the page and swiping to the next page pauses until
/// the page is pinched back to its normal size. Taps, long presses and right clicks reach the page as before.
/// Pinch to zoom: on iPhone, iPad, Windows, macOS and the web, not on Android (Mohamad's choice, 2026-12-17).
bool get zoomEnabled => defaultTargetPlatform != TargetPlatform.android;

class _PinchZoom extends StatefulWidget {
  final int index;
  final Map<int, _PinchZoomState> zooms;
  final VoidCallback onChanged;
  final Widget child;
  const _PinchZoom({required this.index, required this.zooms, required this.onChanged, required this.child});

  @override
  State<_PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<_PinchZoom> {
  static const maxScale = 4.0;
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero, _startFocal = Offset.zero;
  bool _pinching = false;

  bool get zoomed => _scale > 1;

  @override
  void initState() {
    super.initState();
    widget.zooms[widget.index] = this;
  }

  @override
  void didUpdateWidget(_PinchZoom old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      if (identical(old.zooms[old.index], this)) old.zooms.remove(old.index);
      widget.zooms[widget.index] = this;
      _set(1, Offset.zero);
    }
  }

  @override
  void dispose() {
    if (identical(widget.zooms[widget.index], this)) widget.zooms.remove(widget.index);
    super.dispose();
  }

  Size get _size => (context.findRenderObject() as RenderBox?)?.size ?? Size.zero;

  /// Keeps the page covering the whole area: no blank margin can be dragged into view.
  Offset _clamp(Offset o, double scale) {
    final s = _size;
    return Offset(o.dx.clamp(s.width - s.width * scale, 0), o.dy.clamp(s.height - s.height * scale, 0));
  }

  void _set(double scale, Offset offset) {
    final was = zoomed;
    if (scale <= 1.01) scale = 1;
    final o = scale == 1 ? Offset.zero : _clamp(offset, scale);
    if (scale == _scale && o == _offset) return;
    if (mounted) {
      setState(() {
        _scale = scale;
        _offset = o;
      });
    }
    if (was != zoomed) widget.onChanged();
  }

  void reset() => _set(1, Offset.zero);

  /// Zooms around a point on the screen (the mouse pointer).
  void zoomBy(double factor, Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final focal = box.globalToLocal(global);
    final scale = (_scale * factor).clamp(1.0, maxScale);
    final content = (focal - _offset) / _scale;
    _set(scale, focal - content * scale);
  }

  void panBy(Offset delta) => _set(_scale, _offset + delta);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onScaleStart: (d) {
        _pinching = d.pointerCount >= 2;
        _startScale = _scale;
        _startOffset = _offset;
        _startFocal = d.localFocalPoint;
      },
      onScaleUpdate: (d) {
        if (d.pointerCount >= 2 && !_pinching) {
          // A second finger joined: start the pinch from here.
          _pinching = true;
          _startScale = _scale;
          _startOffset = _offset;
          _startFocal = d.localFocalPoint;
        }
        // One finger only moves a zoomed page; at normal size it does nothing here (the swipe turns pages).
        if (!_pinching && _startScale == 1 && d.scale == 1) return;
        final scale = (_startScale * (_pinching || d.scale != 1 ? d.scale : 1)).clamp(1.0, maxScale);
        final content = (_startFocal - _startOffset) / _startScale;
        _set(scale, d.localFocalPoint - content * scale);
      },
      onScaleEnd: (_) => _pinching = false,
      child: ClipRect(
        child: Transform(
          transform: Matrix4.identity()
            ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
            ..scaleByDouble(_scale, _scale, 1, 1),
          child: PageZoom(zoomed: zoomed, child: widget.child),
        ),
      ),
    );
  }
}

/// Lets the mouse drag pages as well as touch, like a swipe.
class _DragAnywhere extends MaterialScrollBehavior {
  const _DragAnywhere();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}

/// The key to the colours on the pages shown: each section's surah and ayahs.
class SubjectKey extends StatelessWidget {
  const SubjectKey({super.key});

  static String label(Subject s) {
    // The passage's title alone, in the interface language; without a title, the surah and verses as before.
    final title = s.title;
    if (title != null) return title;
    final ayahs = s.from.ayah == s.to.ayah ? '${s.from.ayah}' : '${s.from.ayah}–${s.to.ayah}';
    return '${model.surahName(s.from.sura)} $ayahs';
  }

  // A const widget isn't rebuilt with its parent: listen to the model so a page turn changes the titles.
  @override
  Widget build(BuildContext context) => ModelBuilder(builder: _build);

  Widget _build(BuildContext context) {
    final db = model.db;
    if (db == null) return const SizedBox();
    final shown = <Subject>[];
    for (final p in model.visiblePages()) {
      for (final k in db.ayahs(p)) {
        final s = subjectOf(k);
        if (s != null && !shown.contains(s)) shown.add(s);
      }
    }
    if (shown.isEmpty) return const SizedBox();
    final scheme = Theme.of(context).colorScheme;
    // One row, centred when it fits, else scrolled sideways.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
            for (final s in shown)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: s.color, width: 1.5),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(label(s), style: TextStyle(fontSize: 12, color: scheme.onSurface)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
