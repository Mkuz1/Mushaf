import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_model.dart';
import '../core/l10n.dart';
import '../core/quran.dart';
import '../data/tajweed.dart';
import 'common.dart';
import 'memorise.dart';
import 'page_widget.dart' show invertsInk;

String _arabicDigits(int n) => '$n'.replaceAllMapped(RegExp('[0-9]'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)]);

/// One page of the mushaf as text coloured by the rules of tajweed: the same verses as the printed page, laid out
/// to fill it (lines break where the text wraps, not where the printed page breaks them). A tap selects a verse.
class TajweedPage extends StatefulWidget {
  final int page;
  const TajweedPage({super.key, required this.page});

  @override
  State<TajweedPage> createState() => _TajweedPageState();
}

class _TajweedPageState extends State<TajweedPage> {
  final Map<AyahKey, TapGestureRecognizer> _taps = {};

  @override
  void dispose() {
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _tap(AyahKey key) => _taps.putIfAbsent(
      key,
      () => TapGestureRecognizer()
        ..onTap = () {
          if (model.fullScreen) return model.showControls(!model.controlsVisible);
          model.select(model.selected == key ? null : key);
        });

  @override
  Widget build(BuildContext context) => ModelBuilder(also: [model.tajweed], builder: _build);

  Widget _build(BuildContext context) {
    final store = model.tajweed;
    final verses = store.page(widget.page);
    final dark = invertsInk(context);
    final ink = dark ? Colors.white.withValues(alpha: 0.9) : Colors.black;
    final paper = paperColour(context);
    if (verses == null) {
      store.ensure(widget.page);
      final error = store.errors[widget.page];
      return ColoredBox(
        color: paper,
        child: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('The tajweed text needs the internet the first time.'),
                      textAlign: TextAlign.center, style: TextStyle(color: ink)),
                  const SizedBox(height: 8),
                  FilledButton.tonal(onPressed: () => store.ensure(widget.page), child: Text(tr('Retry'))),
                ]),
        ),
      );
    }
    final selected = model.selected, recited = model.audio.current;
    TextSpan spans(double size) {
      final children = <InlineSpan>[];
      for (final v in verses) {
        final k = v.key;
        if (k.ayah == 1) {
          if (children.isNotEmpty) children.add(const TextSpan(text: '\n'));
          children.add(TextSpan(
            text: '${model.surah(k.sura)?.name ?? 'سورة ${_arabicDigits(k.sura)}'}\n',
            style: TextStyle(fontSize: size * 1.05, color: AppColors.frameGold, fontFamily: arabicFont),
          ));
          if (k.sura != 1 && k.sura != 9) {
            children.add(TextSpan(text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ\n', style: TextStyle(color: ink)));
          }
        }
        final background = k == recited
            ? Colors.green.withValues(alpha: 0.28)
            : k == selected
                ? AppColors.accent.withValues(alpha: 0.22)
                : null;
        final tap = _tap(k);
        for (final r in v.runs) {
          children.add(TextSpan(
            text: r.text,
            recognizer: tap,
            style: TextStyle(color: r.rule?.color ?? ink, backgroundColor: background),
          ));
        }
        children.add(TextSpan(
          text: ' ﴿${_arabicDigits(k.ayah)}﴾ ',
          recognizer: tap,
          style: TextStyle(color: AppColors.frameGold, backgroundColor: background),
        ));
      }
      return TextSpan(style: TextStyle(fontFamily: quranFont, fontSize: size, height: 1.75, color: ink), children: children);
    }

    return ColoredBox(
      color: paper,
      child: LayoutBuilder(builder: (context, c) {
        final width = c.maxWidth - 16, height = c.maxHeight - 12;
        // The largest size that fits the page.
        var lo = 6.0, hi = 60.0;
        for (var i = 0; i < 12; i++) {
          final mid = (lo + hi) / 2;
          final painter = TextPainter(
            text: spans(mid),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            textScaler: TextScaler.noScaling,
          )..layout(maxWidth: width);
          if (painter.height <= height) {
            lo = mid;
          } else {
            hi = mid;
          }
          painter.dispose();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text.rich(
            spans(lo),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            textScaler: TextScaler.noScaling,
          ),
        );
      }),
    );
  }
}

/// The colours of tajweed, over the pages while they are shown.
class TajweedKey extends StatelessWidget {
  const TajweedKey({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final r in TajweedRule.key)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 10, height: 10, decoration: BoxDecoration(color: r.color, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Text(tr(r.label), style: Theme.of(context).textTheme.labelMedium),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Whether [memorise] shows tajweed (for the reader's layout).
bool get showsTajweed => memorise.tajweed;
