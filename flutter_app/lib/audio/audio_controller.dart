import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n.dart';
import '../core/quran.dart';
import '../core/storage.dart';
import '../data/glyph_db.dart';
import 'reciters.dart';

enum PlayScope {
  ayah('This ayah'),
  surah('To end of surah'),
  quran('Continue through Quran');

  const PlayScope(this.label);
  final String label;
}

/// Verse-by-verse recitation with per-verse and per-range repeat, for memorisation.
class AudioController extends ChangeNotifier {
  final SharedPreferences _prefs;
  GlyphDB? db;

  AudioController(this._prefs) {
    final saved = _prefs.getString('reciter');
    _reciter = reciters.any((r) => r.id == saved) ? saved! : defaultReciterId;
    _speed = _prefs.getDouble('speed') ?? 1;
    _repeatPause = _prefs.getInt('repeatPause') ?? 0;
  }

  static const speedChoices = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  late double _speed;

  /// Playback speed, kept for the next launch.
  double get speed => _speed;
  set speed(double v) {
    _speed = v;
    _prefs.setDouble('speed', v);
    if (current != null) _player.setPlaybackRate(v);
    notifyListeners();
  }

  /// Seconds of silence before a repeat, so the reader can recite it; [pauseAsVerse] waits as long as the verse.
  static const pauseAsVerse = -1;
  static const pauseChoices = [0, 2, 4, 6, 10, pauseAsVerse];
  static String speedLabel(double v) => '${v.toString().replaceAll(RegExp(r'\.0$'), '')}×';
  static String pauseLabel(int n) => n == 0
      ? tr('No pause')
      : n == pauseAsVerse
      ? tr('As long as the verse')
      : tr('%d s', [n]);
  late int _repeatPause;
  int get repeatPause => _repeatPause;
  set repeatPause(int v) {
    _repeatPause = v;
    _prefs.setInt('repeatPause', v);
    notifyListeners();
  }

  Duration? _verseLength;

  /// Waits [repeatPause] before [then], unless playback moved on meanwhile.
  void _afterPause(void Function() then) {
    final pause = _repeatPause == pauseAsVerse
        ? Duration(milliseconds: ((_verseLength?.inMilliseconds ?? 4000) / _speed).round())
        : Duration(seconds: _repeatPause);
    if (pause == Duration.zero) return then();
    final gen = _generation;
    isPlaying = false;
    notifyListeners();
    Future.delayed(pause, () {
      if (gen == _generation && current != null) then();
    });
  }

  /// Created on first use, so launching doesn't start the audio engine.
  AudioPlayer? _audioPlayer;
  AudioPlayer get _player => _audioPlayer ??= AudioPlayer()..onPlayerComplete.listen((_) => _itemFinished());

  late String _reciter;
  String get reciter => _reciter;
  set reciter(String id) {
    _reciter = id;
    _prefs.setString('reciter', id);
    final c = current;
    if (c != null) play(c);
    notifyListeners();
  }

  PlayScope scope = PlayScope.surah;

  /// Repeat counts; [infinite] loops until stopped.
  int verseRepeat = 1;
  int rangeRepeat = 1;
  static const infinite = 1 << 30;
  static const repeatChoices = [1, 2, 3, 5, 7, 10, infinite];
  static String repeatLabel(int n) => n == infinite
      ? '∞'
      : n == 1
      ? tr('Once')
      : '$n×';

  AyahKey? rangeStart;
  AyahKey? rangeEnd;

  AyahKey? current;
  bool isPlaying = false;
  bool isLoading = false;
  String? errorMessage;

  AyahKey _start = const AyahKey(1, 1);
  AyahKey? _end; // null: run to the end of the Quran
  int _verseCount = 0;
  int _rangeCount = 0;
  bool _inBismillah = false;
  int _generation = 0;

  bool get isActive => current != null;

  void changed() => notifyListeners();

  // MARK: Sleep timer

  /// Minutes until the recitation stops by itself; 0 is off, [sleepEndOfSurah] stops where the surah ends.
  static const sleepEndOfSurah = -1;
  static const sleepChoices = [0, 15, 30, 45, 60, 90, sleepEndOfSurah];
  static String sleepLabel(int n) => n == 0
      ? tr('No timer')
      : n == sleepEndOfSurah
      ? tr('End of the surah')
      : tr('%d minutes', [n]);

  int _sleepTimer = 0;
  int get sleepTimer => _sleepTimer;

  /// When a timer in minutes runs out. The ayah being recited then is finished first, so nothing is cut short.
  DateTime? _sleepAt;
  DateTime? get sleepAt => _sleepAt;

  set sleepTimer(int v) {
    _sleepTimer = v;
    _sleepAt = v > 0 ? clock().add(Duration(minutes: v)) : null;
    notifyListeners();
  }

  /// The time now; tests move it.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  bool get _sleepTimeOver => _sleepAt != null && !clock().isBefore(_sleepAt!);

  /// Whether the recitation stops for the night after [key], the next ayah being [next].
  @visibleForTesting
  bool sleepsAfter(AyahKey key, AyahKey? next) =>
      _sleepTimeOver || (_sleepTimer == sleepEndOfSurah && (next == null || next.sura != key.sura));

  /// Starts at [key]. Without an explicit [to], the current scope decides where to stop.
  void play(AyahKey key, {AyahKey? to}) {
    final db = this.db;
    if (db == null) return;
    // Played again after the timer ran out while paused.
    if (_sleepTimeOver) sleepTimer = 0;
    _start = key;
    if (to != null) {
      _end = maxKey(to, key);
    } else {
      _end = switch (scope) {
        PlayScope.ayah => key,
        PlayScope.surah => AyahKey(key.sura, db.ayahCounts[key.sura]),
        PlayScope.quran => null,
      };
    }
    _verseCount = 0;
    _rangeCount = 0;
    _load(key, withBismillah: true);
  }

  void playRange() {
    final s = rangeStart;
    if (s != null) play(s, to: rangeEnd ?? s);
  }

  void togglePause() {
    if (current == null) return;
    if (isPlaying) {
      _player.pause();
    } else {
      // Resumed after the timer ran out while paused: the listener is awake, so it no longer applies.
      if (_sleepTimeOver) sleepTimer = 0;
      _player.resume();
    }
    isPlaying = !isPlaying;
    notifyListeners();
  }

  void stop() {
    _generation++;
    _audioPlayer?.stop();
    current = null;
    isPlaying = false;
    isLoading = false;
    _inBismillah = false;
    _sleepTimer = 0;
    _sleepAt = null;
    notifyListeners();
  }

  void skip(bool forward) {
    final c = current, db = this.db;
    if (c == null || db == null) return;
    if (_sleepTimeOver && !isPlaying) sleepTimer = 0;
    final target = forward ? db.next(c) : db.previous(c);
    if (target == null) return;
    _verseCount = 0;
    final e = _end;
    if (e != null && target > e) _end = target;
    if (target < _start) _start = target;
    _load(target, withBismillah: true);
  }

  Future<void> _load(AyahKey key, {required bool withBismillah}) async {
    final gen = ++_generation;
    current = key;
    errorMessage = null;
    // Every surah except Al-Fatiha (where it is ayah 1) and At-Tawbah opens with the basmala.
    final bismillah = withBismillah && key.ayah == 1 && key.sura != 1 && key.sura != 9;
    _inBismillah = bismillah;
    isLoading = true;
    notifyListeners();
    try {
      final file = await _file(bismillah ? const AyahKey(1, 1) : key);
      if (gen != _generation) return;
      await _player.stop();
      await _player.play(DeviceFileSource(file.path));
      if (_speed != 1) await _player.setPlaybackRate(_speed);
      isPlaying = true;
      if (!bismillah) unawaited(_player.getDuration().then((d) => _verseLength = d));
      isLoading = false;
      notifyListeners();
      _prefetch(key);
    } catch (e) {
      if (gen != _generation) return;
      errorMessage = e.toString();
      stop();
    }
  }

  void _itemFinished() {
    final c = current, db = this.db;
    if (c == null || db == null) return;
    if (_inBismillah) {
      _load(c, withBismillah: false);
      return;
    }
    if (_sleepTimeOver) return stop();
    _verseCount++;
    if (_verseCount < verseRepeat) {
      _afterPause(() => _load(c, withBismillah: false));
      return;
    }
    _verseCount = 0;
    final next = db.next(c);
    if (sleepsAfter(c, next)) return stop();
    final end = _end;
    if (next == null || (end != null && c >= end)) {
      _rangeCount++;
      if (_rangeCount < rangeRepeat) {
        _afterPause(() => _load(_start, withBismillah: true));
      } else {
        stop();
      }
      return;
    }
    _load(next, withBismillah: true);
  }

  /// The reciter's recording of [key], downloaded if needed.
  Future<File> fileFor(AyahKey key) => _file(key);

  Future<File> _file(AyahKey key) => Downloader.fetch(
    Remote.audio(_reciter, key),
    File(p.join(Paths.audio(_reciter).path, '${pad3(key.sura)}${pad3(key.ayah)}.mp3')),
  );

  void _prefetch(AyahKey key) {
    final db = this.db;
    if (db == null) return;
    unawaited(() async {
      var k = key;
      for (var i = 0; i < 3; i++) {
        final n = db.next(k);
        if (n == null) break;
        try {
          await _file(n);
        } catch (_) {}
        k = n;
      }
    }());
  }
}
