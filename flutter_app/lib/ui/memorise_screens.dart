import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';

import '../app_model.dart';
import '../core/friday_reminder.dart';
import '../core/l10n.dart';
import '../core/quran.dart';
import '../core/storage.dart';
import '../data/similar_verses.dart';
import '../data/text_library.dart';
import 'common.dart';
import 'memorise.dart';

/// The Memorise menu in the reader's bar: the views drawn on the page, then the memorisation screens.
class MemoriseButton extends StatelessWidget {
  const MemoriseButton({super.key});

  @override
  Widget build(BuildContext context) => ModelBuilder(builder: _build);

  Widget _build(BuildContext context) {
    final m = memorise;
    final on = m.hideWords || m.markMistakes || m.dimOthers;
    return PopupMenuButton<VoidCallback>(
      tooltip: tr('Memorise'),
      icon: Icon(on ? Icons.school : Icons.school_outlined),
      onSelected: (action) => action(),
      itemBuilder: (context) {
        PopupMenuItem<VoidCallback> check(String label, bool value, VoidCallback action) =>
            CheckedPopupMenuItem(value: action, checked: value, child: Text(label));
        PopupMenuItem<VoidCallback> item(String label, IconData icon, VoidCallback action) => PopupMenuItem(
          value: action,
          child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon), title: Text(label)),
        );
        return [
          check(tr('Hide the words'), m.hideWords, () => m.setHideWords(!m.hideWords)),
          check(tr('First-word hint'), m.hintFirstWord, () => m.update(() => m.hintFirstWord = !m.hintFirstWord)),
          if (!onTelevision) check(tr('Mark mistakes'), m.markMistakes, () => m.update(() => m.markMistakes = !m.markMistakes)),
          check(
            tr('Dim the other verses while reciting'),
            m.dimOthers,
            () => m.update(() => m.dimOthers = !m.dimOthers),
          ),
          check(tr('Tajweed colours'), m.tajweed, () => m.update(() => m.tajweed = !m.tajweed)),
          const PopupMenuDivider(),
          item(tr('My memorisation'), Icons.grid_view, () => showMemorisationMap(context)),
          item(tr('Khatmah plan'), Icons.event_available, () => showKhatmah(context)),
          item(tr('Self-test'), Icons.quiz_outlined, () => showSelfTest(context)),
          if (canRecord) item(tr('Record and compare'), Icons.mic_none, () => showRecordCompare(context)),
          item(tr('Similar verses'), Icons.compare_arrows, () => showSimilarVerses(context)),
        ];
      },
    );
  }
}

/// The Memorise menu as a sheet, for phones, where the bar has no room for another button.
Future<void> showMemoriseSheet(BuildContext context) => _sheet(context, (context) {
      final m = memorise;
      void open(Future<void> Function(BuildContext) screen) {
        final nav = Navigator.of(context);
        final parent = nav.context;
        nav.pop();
        screen(parent);
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _title(context, tr('Memorise')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Hide the words')),
          value: m.hideWords,
          onChanged: m.setHideWords,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('First-word hint')),
          value: m.hintFirstWord,
          onChanged: (v) => m.update(() => m.hintFirstWord = v),
        ),
        if (!onTelevision)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Mark mistakes')),
          value: m.markMistakes,
          onChanged: (v) => m.update(() => m.markMistakes = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Dim the other verses while reciting')),
          value: m.dimOthers,
          onChanged: (v) => m.update(() => m.dimOthers = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Tajweed colours')),
          value: m.tajweed,
          onChanged: (v) => m.update(() => m.tajweed = v),
        ),
        const Divider(),
        for (final (label, icon, screen) in [
          ('My memorisation', Icons.grid_view, showMemorisationMap),
          ('Khatmah plan', Icons.event_available, showKhatmah),
          ('Self-test', Icons.quiz_outlined, showSelfTest),
          if (canRecord) ('Record and compare', Icons.mic_none, showRecordCompare),
          ('Similar verses', Icons.compare_arrows, showSimilarVerses),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon),
            title: Text(tr(label)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(screen),
          ),
      ]);
    });

/// Controls over the page while words are hidden or mistakes are being marked.
class MemoriseBar extends StatelessWidget {
  const MemoriseBar({super.key});

  static bool get visible => memorise.hideWords || memorise.markMistakes;

  // A const widget isn't rebuilt with its parent: listen to the model.
  @override
  Widget build(BuildContext context) => ModelBuilder(builder: _build);

  Widget _build(BuildContext context) {
    final m = memorise;
    final scheme = Theme.of(context).colorScheme;
    Widget chip(String label, IconData icon, VoidCallback onTap, {bool selected = false}) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: FilterChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => onTap(),
      ),
    );
    return Material(
      color: scheme.surfaceContainer.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            if (m.hideWords) ...[
              chip(
                tr('Hint'),
                Icons.lightbulb_outline,
                () => m.update(() => m.hintFirstWord = !m.hintFirstWord),
                selected: m.hintFirstWord,
              ),
              chip(tr('Reveal all'), Icons.visibility_outlined, () => m.revealAll(true)),
              chip(tr('Hide all'), Icons.visibility_off_outlined, () => m.revealAll(false)),
            ],
            if (!onTelevision)
            chip(
              tr('Mistakes'),
              Icons.edit_outlined,
              () => m.update(() => m.markMistakes = !m.markMistakes),
              selected: m.markMistakes,
            ),
            if (m.mistakes.isNotEmpty)
              chip(tr('Clear'), Icons.layers_clear_outlined, () => m.clearMistakes(pages: model.visiblePages())),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: tr('Close'),
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => m.update(() {
                m.markMistakes = false;
                m.hideWords = false;
                m.revealed = {};
              }),
            ),
          ],
        ),
      ),
    );
  }
}

String _num(Object n) => Localizer.shared.language == AppLanguage.arabic
    ? '$n'.replaceAllMapped(RegExp('[0-9]'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)])
    : '$n';

Future<void> _sheet(BuildContext context, WidgetBuilder builder) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 620),
  builder: (context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ModelBuilder(builder: builder),
      ),
    ),
  ),
);

Widget _title(BuildContext context, String title, [String? subtitle]) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
      if (subtitle != null) Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ],
  ),
);

// MARK: Memorisation map

Future<void> showMemorisationMap(BuildContext context) => _sheet(context, (context) {
  final m = memorise;
  final scheme = Theme.of(context).colorScheme;
  final memorised = m.surahStates.values.where((s) => s == SurahState.memorised).length;
  final revising = m.surahStates.values.where((s) => s == SurahState.revising).length;
  Color colour(SurahState s) => switch (s) {
    SurahState.memorised => AppColors.accent,
    SurahState.revising => AppColors.gold,
    SurahState.notYet => scheme.surfaceContainerHighest,
  };
  final due = m.dueToday();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title(
        context,
        tr('My memorisation'),
        tr('%@ surahs memorised · %@ in revision', [_num(memorised), _num(revising)]),
      ),
      Text(tr('Tap a surah to mark it: revising, then memorised.'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 10),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var s = 1; s <= 114; s++)
            Tooltip(
              message: model.surahTitle(s),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => m.setState(s, SurahState.values[(m.stateOf(s).index + 1) % SurahState.values.length]),
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: colour(m.stateOf(s)), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    _num(s),
                    style: TextStyle(
                      fontSize: 12,
                      color: m.stateOf(s) == SurahState.memorised ? Colors.white : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 16,
        children: [
          for (final (s, l) in [
            (SurahState.memorised, tr('Memorised')),
            (SurahState.revising, tr('Revising')),
            (SurahState.notYet, tr('Not yet')),
          ])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: colour(s), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 6),
                Text(l),
              ],
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text(tr('Due for revision today'), style: Theme.of(context).textTheme.titleSmall),
      if (due.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            tr('Nothing due. Mark surahs above to plan revision.'),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      for (final s in due.take(8))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(m.stateOf(s) == SurahState.revising ? Icons.autorenew : Icons.event_repeat),
          title: Text(model.surahTitle(s)),
          subtitle: Text(
            m.revisedOn[s] == null
                ? tr('Not revised yet')
                : tr('Last revised %@', [MaterialLocalizations.of(context).formatShortDate(m.revisedOn[s]!)]),
          ),
          trailing: Wrap(
            children: [
              IconButton(tooltip: tr('Revised'), icon: const Icon(Icons.check), onPressed: () => m.markRevised(s)),
              IconButton(
                tooltip: tr('Open'),
                icon: const Icon(Icons.menu_book_outlined),
                onPressed: () {
                  Navigator.pop(context);
                  model.goToAyah(AyahKey(s, 1), select: false);
                },
              ),
            ],
          ),
        ),
    ],
  );
});

// MARK: Khatmah

Future<void> showKhatmah(BuildContext context) => _sheet(context, (context) {
  final m = memorise;
  final scheme = Theme.of(context).colorScheme;
  final days = m.khatmahDays;
  if (days == null) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(context, tr('Khatmah plan'), tr('Read the whole Quran in daily portions.')),
        Text(tr('Finish in'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in [7, 10, 15, 20, 30, 60])
              ActionChip(
                label: Text(tr('%@ days · %@ pages a day', [_num(d), _num((Quran.pageCount / d).ceil())])),
                onPressed: () => m.startKhatmah(d),
              ),
          ],
        ),
      ],
    );
  }
  final portion = m.nextPortion;
  final read = (m.khatmahDone * m.pagesPerDay).clamp(0, Quran.pageCount);
  final behind = m.khatmahDay - 1 - m.khatmahDone;
  String where(int page) {
    final a = model.firstAyah(page);
    return a == null ? tr('Page %d', [page]) : '${model.surahName(a.sura)} ${_num(a.ayah)}';
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title(context, tr('Khatmah plan'), tr('Finish in %@ days · %@ pages a day', [_num(days), _num(m.pagesPerDay)])),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: read / Quran.pageCount, minHeight: 10),
      ),
      const SizedBox(height: 6),
      Text(
        tr('Day %@ of %@ · %@ of %@ pages', [
          _num(m.khatmahDay.clamp(1, days)),
          _num(days),
          _num(read),
          _num(Quran.pageCount),
        ]),
      ),
      if (behind > 0) Text(tr('%@ portions behind', [_num(behind)]), style: TextStyle(color: scheme.error)),
      const SizedBox(height: 14),
      if (portion == null)
        Card(
          margin: EdgeInsets.zero,
          color: scheme.primaryContainer,
          child: ListTile(
            leading: const Icon(Icons.celebration_outlined),
            title: Text(tr('Khatmah complete. May Allah accept it.')),
          ),
        )
      else
        Card(
          margin: EdgeInsets.zero,
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Next portion: pages %@–%@', [_num(portion.$1), _num(portion.$2)]),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('${where(portion.$1)} – ${where(portion.$2)}'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.menu_book),
                      label: Text(tr('Read')),
                      onPressed: () {
                        Navigator.pop(context);
                        model.goTo(portion.$1);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.check),
                      label: Text(tr('Portion read')),
                      onPressed: m.portionDone,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      if (FridayReminder.supported && portion != null)
        ListenableBuilder(
          listenable: model.reminder,
          builder: (context, _) {
            final r = model.reminder;
            return Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.notifications_outlined),
                  title: Text(tr('Daily reminder')),
                  value: r.khatmahEnabled,
                  onChanged: r.setKhatmahEnabled,
                ),
                if (r.khatmahEnabled)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: Text(tr('Time')),
                    trailing: Text(r.khatmahTime.format(context)),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: r.khatmahTime);
                      if (t != null) await r.setKhatmahTime(t);
                    },
                  ),
              ],
            );
          },
        ),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(onPressed: m.stopKhatmah, child: Text(tr('Stop this plan'))),
      ),
    ],
  );
});

// MARK: Self-test

Future<void> showSelfTest(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 620),
  builder: (_) => const SafeArea(child: _SelfTest()),
);

class _SelfTest extends StatefulWidget {
  const _SelfTest();

  @override
  State<_SelfTest> createState() => _SelfTestState();
}

class _SelfTestState extends State<_SelfTest> {
  final _random = Random();
  AyahKey? _question;
  List<AyahKey> _options = [];
  AyahKey? _picked;
  int _asked = 0, _right = 0;

  /// Memorised and revised surahs, else the surah open in the reader.
  List<int> get _pool {
    final chosen = [
      for (final e in memorise.surahStates.entries)
        if (e.value != SurahState.notYet) e.key,
    ];
    if (chosen.isNotEmpty) return chosen;
    final first = model.firstAyah(model.page);
    return [first?.sura ?? 1];
  }

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    final db = model.db;
    if (db == null) return;
    final pool = _pool.where((s) => db.ayahCounts[s] >= 2).toList();
    if (pool.isEmpty) pool.add(2);
    final sura = pool[_random.nextInt(pool.length)];
    final count = db.ayahCounts[sura];
    final ayah = 1 + _random.nextInt(count - 1);
    final q = AyahKey(sura, ayah), answer = AyahKey(sura, ayah + 1);
    final others = <AyahKey>{};
    var guard = 0;
    while (others.length < 2 && guard++ < 50) {
      final s = count >= 5 ? sura : 1 + _random.nextInt(114);
      final a = 1 + _random.nextInt(db.ayahCounts[s]);
      final k = AyahKey(s, a);
      if (k != q && k != answer) others.add(k);
    }
    setState(() {
      _question = q;
      _options = [answer, ...others]..shuffle(_random);
      _picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _question;
    final scheme = Theme.of(context).colorScheme;
    if (q == null) return const SizedBox(height: 120);
    final answer = AyahKey(q.sura, q.ayah + 1);
    String text(AyahKey k) => model.text.text(Edition.arabic.id, k) ?? '…';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(
            context,
            tr('Self-test'),
            '${tr('Which verse comes next?')} · ${tr('%@ of %@ right', [_num(_right), _num(_asked)])}',
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: AppColors.parchment, borderRadius: BorderRadius.circular(12)),
            child: ArabicText('${text(q)} ﴿${_num(q.ayah)}﴾', size: 22, color: Colors.black87),
          ),
          const SizedBox(height: 12),
          for (final k in _options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  side: BorderSide(
                    color: _picked == null
                        ? scheme.outlineVariant
                        : k == answer
                        ? AppColors.accent
                        : k == _picked
                        ? scheme.error
                        : scheme.outlineVariant,
                    width: _picked != null && (k == answer || k == _picked) ? 2 : 1,
                  ),
                ),
                onPressed: _picked != null
                    ? null
                    : () => setState(() {
                        _picked = k;
                        _asked++;
                        if (k == answer) _right++;
                      }),
                child: ArabicText(text(k), size: 18, maxLines: 3, color: scheme.onSurface),
              ),
            ),
          if (_picked != null)
            Row(
              children: [
                Icon(
                  _picked == answer ? Icons.check_circle : Icons.cancel,
                  color: _picked == answer ? AppColors.accent : scheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${tr(_picked == answer ? 'Correct' : 'Not quite')} · '
                    '${model.surahName(answer.sura)} ${_num(answer.ayah)}',
                  ),
                ),
                FilledButton(onPressed: _next, child: Text(tr('Next'))),
              ],
            ),
        ],
      ),
    );
  }
}

// MARK: Record and compare

/// On a TV (Android TV, as the Android app notes at start): no recording, and no marking words, which needs pointing.
bool get onTelevision => model.prefs.getBool('television') ?? false;
bool get canRecord => !onTelevision;

Future<void> showRecordCompare(BuildContext context) {
  final key = model.selected ?? model.firstAyah(model.page) ?? const AyahKey(1, 1);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (_) => SafeArea(child: _RecordCompare(ayah: key)),
  );
}

class _RecordCompare extends StatefulWidget {
  final AyahKey ayah;
  const _RecordCompare({required this.ayah});

  @override
  State<_RecordCompare> createState() => _RecordCompareState();
}

class _RecordCompareState extends State<_RecordCompare> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  StreamSubscription<Amplitude>? _levels;
  final List<double> _wave = [];
  bool _recording = false;
  String? _mine;
  String? _error;
  DateTime? _startedAt;
  Duration _length = Duration.zero;
  String? _playing; // 'reciter', 'mine' or 'both'

  late AyahKey _ayah = widget.ayah;

  @override
  void initState() {
    super.initState();
    model.audio.stop();
    _player.onPlayerComplete.listen((_) => _finished());
    final old = _file;
    if (old.existsSync()) _mine = old.path;
  }

  @override
  void dispose() {
    _levels?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  File get _file => File(p.join(Paths.data.path, 'recordings', '${pad3(_ayah.sura)}${pad3(_ayah.ayah)}.m4a'));

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      await _levels?.cancel();
      setState(() {
        _recording = false;
        _mine = path;
        _length = DateTime.now().difference(_startedAt ?? DateTime.now());
      });
      return;
    }
    await _player.stop();
    if (!await _recorder.hasPermission()) {
      setState(() => _error = tr('Microphone access is off. Allow it in Settings to record.'));
      return;
    }
    _file.parent.createSync(recursive: true);
    _wave.clear();
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: _file.path);
    _levels = _recorder.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
      // dBFS, about -45 (quiet) to 0 (loud).
      setState(() => _wave.add(((a.current + 45) / 45).clamp(0.05, 1.0)));
    });
    setState(() {
      _recording = true;
      _error = null;
      _startedAt = DateTime.now();
    });
  }

  Future<void> _play(String which) async {
    await _player.stop();
    setState(() => _playing = which);
    try {
      if (which == 'mine') {
        await _player.play(DeviceFileSource(_mine!));
      } else {
        final f = await model.audio.fileFor(_ayah);
        await _player.play(DeviceFileSource(f.path));
      }
    } catch (e) {
      setState(() {
        _playing = null;
        _error = '$e';
      });
    }
  }

  void _finished() {
    if (!mounted) return;
    if (_playing == 'both') {
      _play('mine');
    } else {
      setState(() => _playing = null);
    }
  }

  Widget _waveform(List<double> levels, Color colour) => SizedBox(
    height: 34,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (final l in levels.length > 60 ? [for (var i = 0; i < 60; i++) levels[i * levels.length ~/ 60]] : levels)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 0.8),
              height: 4 + 30 * l,
              decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2)),
            ),
          ),
        if (levels.isEmpty) Expanded(child: Container(height: 2, color: colour.withValues(alpha: 0.4))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final db = model.db;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _title(context, tr('Record and compare'), '${model.surahName(_ayah.sura)} ${_num(_ayah.ayah)}'),
              ),
              IconButton(
                tooltip: tr('Previous ayah'),
                onPressed: _recording || db?.previous(_ayah) == null
                    ? null
                    : () => setState(() {
                        _ayah = db!.previous(_ayah)!;
                        _mine = _file.existsSync() ? _file.path : null;
                        _wave.clear();
                      }),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: tr('Next ayah'),
                onPressed: _recording || db?.next(_ayah) == null
                    ? null
                    : () => setState(() {
                        _ayah = db!.next(_ayah)!;
                        _mine = _file.existsSync() ? _file.path : null;
                        _wave.clear();
                      }),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          ArabicText(model.text.text(Edition.arabic.id, _ayah), size: 22),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconButton(
              iconSize: 36,
              color: AppColors.accent,
              onPressed: _recording ? null : () => _play('reciter'),
              icon: Icon(_playing == 'reciter' ? Icons.graphic_eq : Icons.play_circle),
            ),
            title: Text(tr('Reciter')),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconButton(
              iconSize: 36,
              color: scheme.tertiary,
              onPressed: _mine == null || _recording ? null : () => _play('mine'),
              icon: Icon(_playing == 'mine' ? Icons.graphic_eq : Icons.play_circle),
            ),
            title: Text(
              _mine == null
                  ? tr('You · not recorded yet')
                  : _length == Duration.zero
                  ? tr('You')
                  : '${tr('You')} · ${_num(_length.inSeconds)} ${tr('s')}',
            ),
            subtitle: _recording || _wave.isNotEmpty ? _waveform(_wave, scheme.tertiary) : null,
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _mine == null || _recording ? null : () => _play('both'),
                icon: const Icon(Icons.compare_arrows),
                label: Text(tr('Play both')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.allahRed),
                onPressed: _toggleRecording,
                icon: Icon(_recording ? Icons.stop : Icons.mic),
                label: Text(
                  tr(
                    _recording
                        ? 'Stop'
                        : _mine == null
                        ? 'Record'
                        : 'Record again',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr('Recordings stay on this device.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// MARK: Similar verses

Future<void> showSimilarVerses(BuildContext context) => _sheet(context, (context) {
  final db = model.db;
  final scheme = Theme.of(context).colorScheme;
  if (db == null) return const SizedBox();
  final keys = [for (final p in model.visiblePages()) ...db.ayahs(p)]..sort();
  final rows = <Widget>[];
  var anyLoaded = true;
  for (final k in keys) {
    final found = SimilarVerses.shared.of(k);
    if (found == null) {
      anyLoaded = false;
      break;
    }
    if (found.isEmpty) continue;
    rows.add(
      Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${model.surahName(k.sura)} ${_num(k.ayah)}', style: Theme.of(context).textTheme.labelLarge),
              ArabicText(model.text.text(Edition.arabic.id, k), size: 18),
              for (final s in found) ...[
                const Divider(height: 10),
                InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    model.goToAyah(s.key);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${tr(s.identical ? 'Identical' : 'Close')} · ${model.surahName(s.key.sura)} ${_num(s.key.ayah)}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      ArabicText(model.text.text(Edition.arabic.id, s.key), size: 18, color: const Color(0xFF8E3A9B)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title(
        context,
        tr('Similar verses'),
        anyLoaded ? tr('Verses on this page worded like others · %@', [_num(rows.length)]) : null,
      ),
      if (!anyLoaded)
        Text(tr('The Arabic text is still downloading. Try again in a moment.'))
      else if (rows.isEmpty)
        Text(tr('No closely similar verses on this page.'), style: TextStyle(color: scheme.onSurfaceVariant))
      else
        ...rows,
    ],
  );
});
