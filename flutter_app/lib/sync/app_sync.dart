import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app_model.dart';
import '../audio/audio_controller.dart';
import '../audio/reciters.dart';
import '../core/l10n.dart';
import '../core/quran.dart';
import '../data/text_library.dart';
import '../data/user_library.dart';
import 'sync_doc.dart';
import 'sync_service.dart';

/// A reading position from another device that is newer than this one's: offered, never forced on the reader.
class SyncedPosition {
  final int page;
  final AyahKey? ayah;
  const SyncedPosition(this.page, this.ayah);
}

/// The settings that follow the reader to every device. Screen-specific ones (two pages, brightness, full screen)
/// and reminders stay on each device. Memorisation adds its own (see MemoriseState.snapshot).
const syncedSettings = [
  'language', 'translation', 'tafsir', 'reciter', 'theme', 'subjects', 'study', 'swipe', 'speed', 'repeatPause',
];

/// Connects sync to the app: what it holds, and how changes from other devices come in.
class AppSyncTarget implements SyncTarget {
  final AppModel model;
  AppSyncTarget(this.model);

  UserLibrary get _library => model.library;

  @override
  Map<String, Object?> snapshot() => {
        for (final b in _library.bookmarks)
          'bm/${b.page}': {'created': isoDate(b.created), if (b.title != null) 'title': b.title},
        for (final e in _library.notes.entries) 'note/${e.key}': {'text': e.value.text},
        'pos': {
          'page': _library.lastPage,
          if (model.lastAyah != null) 'ayah': '${model.lastAyah}',
          'listening': model.lastListening,
        },
        'set/language': Localizer.shared.language.code,
        'set/translation': model.translationID,
        'set/tafsir': model.tafsirID,
        'set/reciter': model.audio.reciter,
        'set/theme': model.theme.name,
        'set/subjects': model.showSubjects,
        'set/study': model.studyDisplay.name,
        'set/swipe': model.swipeEnabled,
        'set/speed': model.audio.speed,
        'set/repeatPause': model.audio.repeatPause,
        ...model.memo.snapshot(),
      };

  @override
  Map<String, int> stamps() =>
      {for (final e in _library.notes.entries) 'note/${e.key}': e.value.updated.millisecondsSinceEpoch};

  @override
  void apply(SyncItems changed) {
    var library = false, memo = false;
    for (final MapEntry(:key, value: item) in changed.entries) {
      if (model.memo.applySynced(key, item.value, deleted: item.deleted)) {
        memo = true;
        continue;
      }
      final v = item.value is Map ? (item.value as Map).cast<String, Object?>() : const <String, Object?>{};
      if (key.startsWith('bm/')) {
        final page = int.tryParse(key.substring(3));
        if (page == null || page < 1 || page > Quran.pageCount) continue;
        _library.syncBookmark(page,
            present: !item.deleted, title: v['title'] as String?, created: DateTime.tryParse('${v['created']}'));
        library = true;
      } else if (key.startsWith('note/')) {
        final ayah = AyahKey.parse(key.substring(5));
        final text = v['text'];
        if (ayah == null || (!item.deleted && text is! String)) continue;
        _library.syncNote(ayah, item.deleted ? null : text as String, DateTime.fromMillisecondsSinceEpoch(item.t));
        library = true;
      } else if (key == 'pos' && !item.deleted) {
        final page = v['page'];
        if (page is int && page >= 1 && page <= Quran.pageCount) {
          model.offerPosition(SyncedPosition(page, AyahKey.parse('${v['ayah'] ?? ''}')));
        }
      }
    }
    if (library) _library.saveSynced();
    if (memo) model.memo.syncedChanges();
    _applySettings({
      for (final e in changed.entries)
        if (e.key.startsWith('set/') && !e.value.deleted) e.key.substring(4): e.value.value,
    });
  }

  void _applySettings(Map<String, Object?> s) {
    if (s.isEmpty) return;
    // The language first: changing it also picks that language's default translation and tafsir.
    final language = AppLanguage.values.where((l) => l.code == s['language']).firstOrNull;
    if (language != null) model.setLanguage(language);
    final speed = s['speed'];
    if (speed is num && AudioController.speedChoices.contains(speed.toDouble())) model.audio.speed = speed.toDouble();
    final pause = s['repeatPause'];
    if (pause is int && AudioController.pauseChoices.contains(pause)) model.audio.repeatPause = pause;
    final reciter = s['reciter'];
    if (reciter is String && reciters.any((r) => r.id == reciter)) model.audio.reciter = reciter;
    model.update(() {
      final translation = s['translation'], tafsir = s['tafsir'];
      if (translation is String && Edition.translations.any((e) => e.id == translation)) {
        model.translationID = translation;
      }
      if (tafsir is String && Edition.tafsirs.any((e) => e.id == tafsir)) model.tafsirID = tafsir;
      final theme = PageTheme.values.asNameMap()[s['theme']];
      if (theme != null) model.theme = theme;
      final study = StudyDisplay.values.asNameMap()[s['study']];
      if (study != null) model.studyDisplay = study;
      if (s['subjects'] is bool) model.showSubjects = s['subjects'] as bool;
      if (s['swipe'] is bool) model.swipeEnabled = s['swipe'] as bool;
    });
  }
}

/// Lets tests talk to a stand-in server.
@visibleForTesting
http.Client? syncClientForTests;
@visibleForTesting
Uri? syncServerForTests;

/// Sync wired into the app: changes here schedule a round; the reading position from elsewhere is offered.
SyncService createAppSync(AppModel model) {
  final sync = SyncService(model.prefs, AppSyncTarget(model), client: syncClientForTests, server: syncServerForTests);
  void changed() => sync.localChanged();
  model.addListener(changed);
  model.library.addListener(changed);
  model.audio.addListener(changed);
  Localizer.shared.addListener(changed);
  return sync;
}

