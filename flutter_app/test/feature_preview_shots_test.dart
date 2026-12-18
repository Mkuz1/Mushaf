import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quran_reader_hd/app_model.dart';
import 'package:quran_reader_hd/core/l10n.dart';
import 'package:quran_reader_hd/core/quran.dart';
import 'package:quran_reader_hd/core/storage.dart';
import 'package:quran_reader_hd/data/meta.dart';
import 'package:quran_reader_hd/data/page_words.dart';
import 'package:quran_reader_hd/ui/common.dart';
import 'package:quran_reader_hd/ui/memorise.dart';
import 'package:quran_reader_hd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshot_surahs.dart';

/// Previews of the planned memorisation features, for review on each platform. Skipped unless run with
/// `flutter test test/feature_preview_shots_test.dart --dart-define=OUT=folder --dart-define=LANG=en|ar|fr
/// --dart-define=PLATFORM=ios|android|windows|macos --dart-define=SIZE=393x852 --dart-define=DPR=3
/// --dart-define=PAGE=2 --dart-define=NAME=iphone`.
const out = String.fromEnvironment('OUT');
const language = String.fromEnvironment('LANG', defaultValue: 'en');
const _platform = String.fromEnvironment('PLATFORM', defaultValue: 'android');
const _name = String.fromEnvironment('NAME', defaultValue: 'phone');
const _page = int.fromEnvironment('PAGE', defaultValue: 2);
const _night = bool.fromEnvironment('NIGHT');
const _sizeDefine = String.fromEnvironment('SIZE', defaultValue: '412x824');
final _size = Size(double.parse(_sizeDefine.split('x')[0]), double.parse(_sizeDefine.split('x')[1]));
final _pixelRatio = double.parse(const String.fromEnvironment('DPR', defaultValue: '2.625'));
final _screen = GlobalKey();

Future<void> _font(String family, List<Future<ByteData>> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(f);
  }
  await loader.load();
}

Future<ByteData> _file(String path) async => ByteData.sublistView(File(path).readAsBytesSync());

String? _mock;

void main() {
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('preview');
    Paths.useDirectory(dir);
    File('../data/ayahinfo_1024.db').copySync(p.join(Paths.data.path, 'ayahinfo_1024.db'));
    // The word lists that mark the name of Allah come from quran.com, which tests can't reach: pass saved copies.
    final words = const String.fromEnvironment('WORDS');
    if (words.isNotEmpty) {
      Paths.words.createSync(recursive: true);
      for (final f in Directory(words).listSync().whereType<File>()) {
        f.copySync(p.join(Paths.words.path, p.basename(f.path)));
      }
    }
    final extra = const String.fromEnvironment('PAGES');
    for (final d in ['../pages', if (extra.isNotEmpty) extra]) {
      for (final f in Directory(d).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
        f.copySync(p.join(Paths.pages.path, p.basename(f.path)));
      }
    }
  });

  testWidgets('feature preview screenshots', skip: out.isEmpty, (tester) async {
    debugDefaultTargetPlatformOverride = switch (_platform) {
      'ios' => TargetPlatform.iOS,
      'windows' => TargetPlatform.windows,
      'macos' => TargetPlatform.macOS,
      _ => TargetPlatform.android,
    };
    SharedPreferences.setMockInitialValues({
      'pagesChoiceMade': true,
      'lastPage': _page,
      'language': language,
      'theme': _night ? 'night' : 'coloured',
      'subjects': false,
      'dualPage': _size.width > _size.height && _page <= 2,
      'kahfAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    Localizer.init(prefs, const Locale(language));
    tester.platformDispatcher.platformBrightnessTestValue = _night ? Brightness.dark : Brightness.light;
    model = AppModel(prefs)..showDedication = false;
    model.meta = QuranMeta(
      [
        for (final s in screenshotSurahs)
          Surah.fromJson({
            'number': s[0],
            'name': s[1],
            'englishName': s[2],
            'englishNameTranslation': '',
            'numberOfAyahs': s[3],
            'revelationType': s[4],
          }),
      ],
      [const AyahKey(1, 1), const AyahKey(2, 142), const AyahKey(2, 253)],
      const [],
    );
    await tester.runAsync(() async {
      await _font('Amiri Quran', [rootBundle.load('assets/fonts/AmiriQuran-Regular.ttf')]);
      await _font('Amiri', [
        rootBundle.load('assets/fonts/Amiri-Regular.ttf'),
        rootBundle.load('assets/fonts/Amiri-Bold.ttf'),
      ]);
      final sdk = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
      final files = sdk.listSync().whereType<File>().map((f) => p.basename(f.path)).toList();
      await _font('MaterialIcons', [
        for (final n in files.where((n) => n.startsWith('MaterialIcons'))) _file('${sdk.path}/$n'),
      ]);
      final ui = language == 'ar'
          ? [rootBundle.load('assets/fonts/Amiri-Regular.ttf'), rootBundle.load('assets/fonts/Amiri-Bold.ttf')]
          : [for (final n in files.where((n) => n.startsWith('Roboto-'))) _file('${sdk.path}/$n')];
      // The system font of each platform is not in the repository: Roboto (Amiri for Arabic) stands in for all.
      for (final family in [
        'Roboto',
        '.SF UI Text',
        '.SF UI Display',
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        'Segoe UI',
      ]) {
        await _font(family, ui);
      }
    });
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    Future<void> pumpApp() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        RepaintBoundary(
          key: _screen,
          child: Directionality(
            textDirection: language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: Stack(
              children: [
                const QuranReaderApp(),
                if (_mock != null)
                  Positioned.fill(
                    child: Overlay(initialEntries: [OverlayEntry(builder: (_) => _Mock(_mock!))]),
                  ),
              ],
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(model.status, LoadStatus.ready);
    }

    Future<void> shot(String file) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() async {
          for (final e in tester.elementList(find.byType(Image))) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.runAsync(() async {
        final boundary = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: _pixelRatio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/$file.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    final page = model.page;
    Future<void> view(String name, void Function() set, {String? mock}) async {
      memorise
        ..hideWords = false
        ..revealed = {}
        ..hintFirstWord = false
        ..peek = null
        ..focus = null
        ..mistakes = {}
        ..allahBlack = false;
      set();
      _mock = mock;
      await pumpApp();
      await shot('$_name-$language-$name');
    }

    if (page <= 2) {
      await view('01-hide-words', () => memorise.hideWords = true);
      await view(
        '02-reveal-word-by-word',
        () => memorise
          ..hideWords = true
          ..revealed = {const AyahKey(2, 1): 9, const AyahKey(2, 2): 9, const AyahKey(2, 3): 3},
      );
      await view(
        '03-first-word-hint',
        () => memorise
          ..hideWords = true
          ..hintFirstWord = true,
      );
      await view(
        '04-peek-hold',
        () => memorise
          ..hideWords = true
          ..peek = const AyahKey(2, 4),
      );
      await view('05-dim-others', () => memorise.focus = const AyahKey(2, 3));
      await view(
        '06-mistake-marks',
        () => memorise.mistakes = {
          const WordRef(AyahKey(2, 3), 4),
          const WordRef(AyahKey(2, 4), 6),
          const WordRef(AyahKey(2, 5), 3),
        },
      );
      for (final m in [
        '07-speed-pause',
        '08-tracker',
        '09-khatmah',
        '10-self-test',
        '11-record-compare',
        '12-mutashabihat',
      ]) {
        await view(m, () {}, mock: m);
      }
    } else {
      await view('allah-red', () {});
      await view('allah-black', () => memorise.allahBlack = true);
    }

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    _mock = null;
    tester.view.reset();
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    debugDefaultTargetPlatformOverride = null;
  });
}

String _t(String en, String ar) => language == 'ar' ? ar : en;

const _ayat = {
  '2:2': 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ',
  '2:3': 'ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ',
  '2:4': 'وَٱلَّذِينَ يُؤْمِنُونَ بِمَآ أُنزِلَ إِلَيْكَ وَمَآ أُنزِلَ مِن قَبْلِكَ وَبِٱلْءَاخِرَةِ هُمْ يُوقِنُونَ',
  '2:5': 'أُو۟لَٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ ۖ وَأُو۟لَٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ',
  '2:6': 'إِنَّ ٱلَّذِينَ كَفَرُوا۟ سَوَآءٌ عَلَيْهِمْ ءَأَنذَرْتَهُمْ أَمْ لَمْ تُنذِرْهُمْ لَا يُؤْمِنُونَ',
  '8:3': 'ٱلَّذِينَ يُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ',
  '31:5': 'أُو۟لَٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ ۖ وَأُو۟لَٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ',
};

/// A mock-up of a planned screen, drawn as a sheet over the reader.
class _Mock extends StatelessWidget {
  final String name;
  const _Mock(this.name);

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent);
    return Theme(
      data: ThemeData(colorScheme: scheme, useMaterial3: true),
      child: Material(
        color: Colors.black38,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
                child: Builder(
                  builder: (context) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        ..._content(context, scheme),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String text, [String? sub]) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        if (sub != null) Text(sub, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.black54)),
      ],
    ),
  );

  Widget _label(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _quran(String text, {double size = 22, Color? color}) => Text(
    text,
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    style: TextStyle(fontFamily: 'Amiri Quran', fontSize: size, height: 2.0, color: color ?? Colors.black87),
  );

  List<Widget> _content(BuildContext context, ColorScheme scheme) {
    switch (name) {
      case '07-speed-pause':
        return [
          _title(context, _t('Playback', 'التشغيل')),
          _label(context, _t('Speed ×', 'السرعة ×')),
          SegmentedButton<double>(
            showSelectedIcon: false,
            segments: [
              for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                ButtonSegment(value: s, label: Text('$s'.replaceAll('.0', ''))),
            ],
            selected: {0.75},
            onSelectionChanged: (_) {},
          ),
          _label(context, _t('Repeat each verse (times)', 'تكرار كل آية (مرات)')),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (final n in [1, 3, 5, 7, 10]) ButtonSegment(value: n, label: Text('$n')),
            ],
            selected: const {5},
            onSelectionChanged: (_) {},
          ),
          _label(context, _t('Pause between repeats: 4 s', 'مهلة بين التكرارات: ٤ ث')),
          Slider(value: 4, min: 0, max: 10, divisions: 10, onChanged: (_) {}),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_t('Pause as long as the verse', 'مهلة بطول الآية')),
            subtitle: Text(_t('Time to repeat it yourself', 'وقت لتكرارها بنفسك')),
            value: true,
            onChanged: (_) {},
          ),
        ];
      case '08-tracker':
        final memorised = {
          1,
          112,
          113,
          114,
          2,
          36,
          67,
          78,
          18,
          55,
          56,
          103,
          108,
          110,
          111,
          109,
          107,
          106,
          105,
          104,
          102,
          101,
          100,
          99,
          97,
          95,
          94,
          93,
        };
        final revising = {3, 19, 87, 88, 89, 90, 91, 92, 96, 98};
        return [
          _title(
            context,
            _t('My memorisation', 'حفظي'),
            _t('28 surahs memorised · 10 in revision', '٢٨ سورة محفوظة · ١٠ قيد المراجعة'),
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var s = 1; s <= 114; s++)
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: memorised.contains(s)
                        ? AppColors.accent
                        : revising.contains(s)
                        ? AppColors.gold
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '$s',
                    style: TextStyle(fontSize: 10, color: memorised.contains(s) ? Colors.white : Colors.black87),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (c, l) in [
                (AppColors.accent, _t('Memorised', 'محفوظة')),
                (AppColors.gold, _t('Revising', 'مراجعة')),
                (scheme.surfaceContainerHighest, _t('Not yet', 'لم تبدأ')),
              ]) ...[
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 6),
                Text(l),
                const SizedBox(width: 16),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.event_repeat),
              title: Text(_t('Due for revision today', 'للمراجعة اليوم')),
              subtitle: Text(_t('Al-Kahf · Ya-Sin · Al-Mulk', 'الكهف · يس · الملك')),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        ];
      case '09-khatmah':
        return [
          _title(
            context,
            _t('Khatmah plan', 'ختمة'),
            _t('Finish in 30 days · 20 pages a day', 'الختم في ٣٠ يومًا · ٢٠ صفحة يوميًا'),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const LinearProgressIndicator(value: 0.4, minHeight: 10),
          ),
          const SizedBox(height: 6),
          Text(_t('Day 12 of 30 · 240 of 604 pages', 'اليوم ١٢ من ٣٠ · ٢٤٠ من ٦٠٤ صفحة')),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            color: scheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.menu_book),
              title: Text(_t("Today's portion: pages 241–260", 'ورد اليوم: الصفحات ٢٤١–٢٦٠')),
              subtitle: Text(_t('Al-Anfal 8:41 – At-Tawbah 9:33', 'الأنفال ٤١ – التوبة ٣٣')),
              trailing: FilledButton(onPressed: () {}, child: Text(_t('Read', 'اقرأ'))),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var d = 0; d < 7; d++)
                Column(
                  children: [
                    Text(_t(['M', 'T', 'W', 'T', 'F', 'S', 'S'][d], ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'][d])),
                    const SizedBox(height: 4),
                    Icon(
                      d < 4 ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: d < 4 ? AppColors.accent : scheme.outline,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_t('Daily reminder at 5:30 am', 'تذكير يومي ٥:٣٠ ص')),
            value: true,
            onChanged: (_) {},
          ),
        ];
      case '10-self-test':
        return [
          _title(
            context,
            _t('Self-test', 'اختبر نفسك'),
            _t('Which verse comes next? · 7 of 10', 'ما الآية التالية؟ · ٧ من ١٠'),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: AppColors.parchment, borderRadius: BorderRadius.circular(12)),
            child: _quran('${_ayat['2:3']!} ۝٣'),
          ),
          const SizedBox(height: 12),
          for (final (k, right) in [('2:6', false), ('2:4', true), ('2:5', false)])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  side: BorderSide(color: right ? AppColors.accent : scheme.outlineVariant, width: right ? 2 : 1),
                  backgroundColor: right ? AppColors.accent.withValues(alpha: 0.08) : null,
                ),
                onPressed: () {},
                child: _quran(_ayat[k]!, size: 17),
              ),
            ),
          Row(
            children: [
              const Icon(Icons.check_circle, color: AppColors.accent),
              const SizedBox(width: 8),
              Text(_t('Correct · Al-Baqarah 2:4', 'صحيح · البقرة ٤')),
            ],
          ),
        ];
      case '11-record-compare':
        Widget wave(int seed, Color c) => SizedBox(
          height: 36,
          child: Row(
            children: [
              for (var i = 0; i < 46; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: 6 + 28 * (((i * 7 + seed) * 13) % 17) / 17,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
            ],
          ),
        );
        return [
          _title(context, _t('Record and compare', 'سجّل وقارن'), _t('Al-Baqarah 2:3', 'البقرة ٣')),
          _quran(_ayat['2:3']!, size: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.play_circle, size: 36, color: AppColors.accent),
            title: Text(_t('Reciter · Bukhatir', 'القارئ · بوخاطر')),
            subtitle: wave(3, AppColors.accent),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.play_circle, size: 36, color: scheme.tertiary),
            title: Text(_t('You · 0:09', 'أنت · ٠:٠٩')),
            subtitle: wave(11, scheme.tertiary),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.compare_arrows),
                label: Text(_t('Play both', 'شغّل الاثنين')),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC7211A)),
                onPressed: () {},
                icon: const Icon(Icons.mic),
                label: Text(_t('Record again', 'سجّل مجددًا')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _t('Recordings stay on this device.', 'تبقى التسجيلات على هذا الجهاز.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54),
          ),
        ];
      case '12-mutashabihat':
        Widget pair(String a, String b, String note) => Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(note, style: const TextStyle(color: Colors.black54)),
                _quran(_ayat[a]!, size: 17),
                const Divider(height: 8),
                _quran(_ayat[b]!, size: 17, color: const Color(0xFF8E3A9B)),
              ],
            ),
          ),
        );
        return [
          _title(context, _t('Similar verses', 'المتشابهات'), _t('On this page · 2 verses', 'في هذه الصفحة · آيتان')),
          pair('2:5', '31:5', _t('Identical · 2:5 and Luqman 31:5', 'متطابقة · البقرة ٥ ولقمان ٥')),
          pair(
            '2:3',
            '8:3',
            _t(
              'Close · 2:3 and Al-Anfal 8:3, without "believe in the unseen"',
              'متقاربة · البقرة ٣ والأنفال ٣ بدون «يؤمنون بالغيب»',
            ),
          ),
        ];
    }
    return const [];
  }
}
