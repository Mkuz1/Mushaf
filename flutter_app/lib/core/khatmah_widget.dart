import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../ui/memorise.dart';
import 'l10n.dart';
import 'quran.dart';

/// The Home Screen and Lock Screen widget on iPhone and iPad (ios/KhatmahWidget): today's portion of the khatmah
/// plan. The app hands the plan over, already in the reader's language, whenever it changes; the widget works out
/// the day by itself, so it is right the next morning without the app being opened.
class KhatmahWidget {
  static const _channel = MethodChannel('mushaf/khatmah_widget');
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static String? _shown;

  static Future<void> show(MemoriseState memo, {required String? Function(int page) where}) async {
    if (!supported) return;
    final plan = jsonEncode(payload(memo, where: where));
    if (plan == _shown) return;
    _shown = plan;
    try {
      await _channel.invokeMethod('show', plan);
    } catch (_) {
      // No widget in this build.
    }
  }

  /// Calls [onOpen] when the reader taps the widget, also when that tap started the app.
  static Future<void> listen(Future<void> Function() onOpen) async {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') await onOpen();
    });
    try {
      if (await _channel.invokeMethod<bool>('opened') ?? false) await onOpen();
    } catch (_) {}
  }

  /// What the widget draws. `{day}` and `{behind}` are filled in by the widget, which knows the date.
  @visibleForTesting
  static Map<String, Object?> payload(MemoriseState memo, {required String? Function(int page) where}) {
    final days = memo.khatmahDays, start = memo.khatmahStart, portion = memo.nextPortion;
    final base = {'lang': Localizer.shared.language.code, 'title': tr('Khatmah')};
    if (days == null || start == null) return {...base, 'message': tr('Open Mushaf to start a khatmah plan.')};
    if (portion == null) return {...base, 'message': tr('Khatmah complete. May Allah accept it.'), 'progress': 1.0};
    final from = where(portion.$1);
    return {
      ...base,
      'start': '${start.year}-${'${start.month}'.padLeft(2, '0')}-${'${start.day}'.padLeft(2, '0')}',
      'days': days,
      'done': memo.khatmahDone,
      'progress': (memo.khatmahDone * memo.pagesPerDay / Quran.pageCount).clamp(0.0, 1.0),
      'pages': tr('Pages %@–%@', [localDigits(portion.$1), localDigits(portion.$2)]),
      'range': '${localDigits(portion.$1)}–${localDigits(portion.$2)}',
      if (from != null) 'from': tr('From %@', [from]),
      'day': tr('Day %@ of %@', ['{day}', localDigits(days)]),
      'behind': tr('%@ portions behind', ['{behind}']),
      'read': tr("Today's portion is read"),
    };
  }
}
