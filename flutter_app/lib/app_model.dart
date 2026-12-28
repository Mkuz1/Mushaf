import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'audio/audio_controller.dart';
import 'core/friday_reminder.dart';
import 'core/khatmah_widget.dart';
import 'core/l10n.dart';
import 'core/quran.dart';
import 'core/storage.dart';
import 'data/glyph_db.dart';
import 'data/meta.dart';
import 'data/page_store.dart';
import 'data/page_words.dart';
import 'data/tajweed.dart';
import 'data/text_library.dart';
import 'data/user_library.dart';
import 'sync/app_sync.dart';
import 'sync/sync_service.dart';
import 'ui/memorise.dart';
import 'update/update_checker.dart';

enum ReadingMode { mushaf('Mushaf'), text('Translation & Tafsir');
  const ReadingMode(this.label); final String label; }

enum PageTheme { classic('Classic'), coloured('Coloured'), night('Night');
  const PageTheme(this.label); final String label; }

enum StudyDisplay { arabic('Arabic'), translation('Translation'), both('Both');
  const StudyDisplay(this.label); final String label; }

enum InspectorTab { translation('Translation'), tafsir('Tafsir'), note('Note');
  const InspectorTab(this.label); final String label; }

enum LoadStatus { loading, ready, failed }

late AppModel model;

class AppModel extends ChangeNotifier {
  final SharedPreferences prefs;
  final FridayReminder reminder;

  /// Memorisation views, the surahs memorised and the khatmah plan.
  final MemoriseState memo;
  AppModel(this.prefs)
      : library = UserLibrary(prefs),
        audio = AudioController(prefs),
        updates = UpdateChecker(prefs),
        reminder = FridayReminder(prefs),
        memo = MemoriseState(prefs) {
    memo.addListener(notifyListeners);
    // The daily khatmah reminder runs while a plan has portions left.
    reminder.khatmahActive = memo.khatmahRunning;
    memo.addListener(() => reminder.khatmahChanged(memo.khatmahRunning));
    memo.addListener(updateKhatmahWidget);
    Localizer.shared.addListener(updateKhatmahWidget);
    _page = library.lastPage;
    final d = Edition.defaults(Localizer.shared.language);
    translationID = prefs.getString('translation') ?? d.$1;
    tafsirID = prefs.getString('tafsir') ?? d.$2;
    dualPage = prefs.getBool('dualPage') ?? true;
    theme = PageTheme.values.asNameMap()[prefs.getString('theme')] ?? PageTheme.coloured;
    brightness = prefs.getDouble('brightness') ?? 1;
    swipeEnabled = prefs.getBool('swipe') ?? true;
    showSubjects = prefs.getBool('subjects') ?? false;
    studyDisplay = StudyDisplay.values.asNameMap()[prefs.getString('study')] ?? StudyDisplay.both;
    fullScreen = prefs.getBool('fullScreen') ?? false;
    lastAyah = AyahKey.parse(prefs.getString('lastAyah') ?? '');
    lastListening = prefs.getBool('lastListening') ?? false;
    // Recitation turns the pages: follow the ayah being recited, and remember it as where reading stopped.
    audio.addListener(() {
      final c = audio.current;
      if (c != null && c != _followed) {
        goToAyah(c, select: false);
        _remember(c, listening: true);
      }
      _followed = c;
    });
    sync = createAppSync(this);
  }

  // MARK: Sync between devices

  /// Off until the reader turns it on in Settings.
  late final SyncService sync;

  /// A newer reading position from another device, offered in the reader until opened or dismissed.
  SyncedPosition? offeredPosition;

  void offerPosition(SyncedPosition p) {
    if (p.page == _page) return;
    offeredPosition = p;
    notifyListeners();
  }

  /// Opens the offered position (at its ayah when known), or with [open] false just dismisses the offer.
  void takeOfferedPosition({bool open = true}) {
    final p = offeredPosition;
    offeredPosition = null;
    if (p != null && open) {
      final ayah = p.ayah;
      if (ayah != null) {
        goToAyah(ayah, select: false);
      } else {
        goTo(p.page);
      }
    }
    notifyListeners();
  }

  AyahKey? _followed;

  // MARK: Where reading stopped

  /// The ayah last recited or selected, kept across launches with the last page, for "continue reading".
  AyahKey? lastAyah;

  /// Whether that ayah was being recited, to offer "continue listening".
  bool lastListening = false;

  void _remember(AyahKey key, {required bool listening}) {
    lastAyah = key;
    lastListening = listening;
    prefs
      ..setString('lastAyah', '$key')
      ..setBool('lastListening', listening);
  }

  /// The remembered ayah, if it is still on the page reading stopped at (paging on drops it).
  AyahKey? get resumeAyah {
    final key = lastAyah, db = this.db;
    if (key == null) return null;
    final pg = db?.page(key);
    if (pg == null) return key; // ayah positions not loaded yet: trust it
    return visiblePages().contains(pg) || pg == _page ? key : null;
  }

  /// Opens the book where reading stopped, at the remembered ayah, and recites from it when [listen].
  Future<void> resume({required bool listen}) async {
    await ready;
    final key = resumeAyah;
    if (key == null) return;
    goToAyah(key);
    if (listen) audio.play(key);
  }

  final _ready = Completer<void>();

  /// Completes once the ayah database is open.
  Future<void> get ready => _ready.future;

  // MARK: Full screen

  /// The page fills the screen: no app bar, no player and (on phones) no system bars. A tap on the page shows
  /// the controls over it for a few seconds.
  late bool fullScreen;

  /// Controls shown over the page in full screen.
  bool controlsVisible = false;

  void setFullScreen(bool on) {
    fullScreen = on;
    controlsVisible = false;
    prefs.setBool('fullScreen', on);
    applySystemBars();
    notifyListeners();
  }

  /// Hides the status and navigation bars in full screen (Android, iPhone); swiping from an edge shows them briefly.
  void applySystemBars() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    SystemChrome.setEnabledSystemUIMode(fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  void showControls(bool visible) {
    if (controlsVisible == visible) return;
    controlsVisible = visible;
    notifyListeners();
  }

  LoadStatus status = LoadStatus.loading;
  String statusMessage = 'Preparing…';
  GlyphDB? db;
  QuranMeta? meta;

  final text = TextLibrary();
  final UserLibrary library;
  final AudioController audio;
  final pageStore = PageStore();
  final words = PageWords();
  final tajweed = TajweedPages();
  final UpdateChecker updates;

  int _page = 1;
  int get page => _page;

  /// Direction of the last page turn.
  bool turningForward = true;

  ReadingMode mode = ReadingMode.mushaf;
  AyahKey? selected;
  bool showInspector = false;
  InspectorTab inspectorTab = InspectorTab.translation;
  bool showDedication = true;

  late String translationID;
  late String tafsirID;
  late bool dualPage;
  late PageTheme theme;
  late double brightness;

  /// Colours each subject or story on the page: the Quran's ruku' sections (see data/subjects.dart).
  late bool showSubjects;
  late bool swipeEnabled;
  late StudyDisplay studyDisplay;

  /// Whether the reader is showing two-page spreads right now: the setting, if the window or unfolded
  /// screen is wide enough. Set by the reader as it lays out.
  bool effectiveDual = true;

  void update(void Function() change) {
    change();
    prefs
      ..setString('translation', translationID)
      ..setString('tafsir', tafsirID)
      ..setBool('dualPage', dualPage)
      ..setString('theme', theme.name)
      ..setDouble('brightness', brightness)
      ..setBool('swipe', swipeEnabled)
      ..setBool('subjects', showSubjects)
      ..setString('study', studyDisplay.name);
    notifyListeners();
  }

  /// Switches the UI language and moves translation/tafsir to that language's defaults.
  void setLanguage(AppLanguage language) {
    if (language == Localizer.shared.language) return;
    Localizer.shared.value = language;
    final d = Edition.defaults(language);
    update(() {
      translationID = d.$1;
      tafsirID = d.$2;
    });
    text.ensure(translationID);
    reminder.languageChanged();
  }

  /// From the Friday reminder: Surat Al-Kahf, past the opening page.
  Future<void> openKahf() async {
    await ready;
    showDedication = false;
    goToAyah(const AyahKey(18, 1), select: false);
    update(() {});
  }

  /// The iPhone and iPad widget shows the plan as it is now (KhatmahWidget does nothing elsewhere).
  void updateKhatmahWidget() => KhatmahWidget.show(memo, where: (page) {
    final a = firstAyah(page);
    return a == null ? null : '${surahName(a.sura)} ${localDigits(a.ayah)}';
  });

  /// From the khatmah reminder: the next portion's first page.
  Future<void> openKhatmah() async {
    await ready;
    showDedication = false;
    final portion = memo.nextPortion;
    if (portion != null) goTo(portion.$1);
    update(() {});
  }

  Future<void> bootstrap() async {
    status = LoadStatus.loading;
    statusMessage = 'Preparing…';
    notifyListeners();
    try {
      final dbFile = File(p.join(Paths.data.path, 'ayahinfo_1024.db'));
      if (!dbFile.existsSync()) {
        statusMessage = 'Downloading ayah coordinates…';
        notifyListeners();
        await Downloader.fetch(Remote.ayahInfoDB, dbFile);
      }
      db = GlyphDB(dbFile.path);
      audio.db = db;
      status = LoadStatus.ready;
      if (!_ready.isCompleted) _ready.complete();
      updateKhatmahWidget();
      // Sync (when turned on) starts once the book can be opened, so a position from elsewhere can be offered.
      sync.start();
      unawaited(sync.syncNow());
    } catch (e) {
      statusMessage = e.toString();
      status = LoadStatus.failed;
      notifyListeners();
      return;
    }
    notifyListeners();
    try {
      meta = await QuranMeta.load();
    } catch (_) {}
    notifyListeners();
    await text.ensure(Edition.arabic.id);
    await text.ensure(translationID);
    await text.ensure(Edition.arabicSearch.id);
  }

  // MARK: Navigation

  /// Madani mushaf spreads: odd pages on the right, the following even page on the left.
  (int, int?) spreadOf(int page) {
    final right = page.isOdd ? page : page - 1;
    return (right, right + 1 <= Quran.pageCount ? right + 1 : null);
  }

  /// [right, left] for a spread, or the single page.
  List<int> visiblePages({bool? dual}) {
    if (!(dual ?? effectiveDual)) return [_page];
    final (r, l) = spreadOf(_page);
    return [r, ?l];
  }

  void goTo(int newPage) {
    final target = newPage.clamp(1, Quran.pageCount);
    if (target == _page) return;
    turningForward = target > _page;
    _page = target;
    library.lastPage = target;
    notifyListeners();
  }

  void goToAyah(AyahKey key, {bool select = true, bool? dual}) {
    if (select) {
      selected = key;
      _remember(key, listening: false);
    }
    final pg = db?.page(key);
    if (pg != null && !visiblePages(dual: dual).contains(pg)) {
      goTo(pg);
    } else {
      notifyListeners();
    }
  }

  void select(AyahKey? key) {
    selected = key;
    if (key != null) _remember(key, listening: false);
    notifyListeners();
  }

  void turn({required bool forward, bool? dual}) {
    final d = dual ?? effectiveDual;
    final step = d ? 2 : 1;
    final base = d ? spreadOf(_page).$1 : _page;
    goTo(base + (forward ? step : -step));
  }

  // MARK: Lookups

  Surah? surah(int n) => meta?.surahs.where((s) => s.number == n).firstOrNull;

  /// Surah name in the UI language: the Arabic name in Arabic, the transliteration otherwise.
  String surahName(int n) {
    final s = surah(n);
    if (s == null) return '$n';
    return Localizer.shared.language == AppLanguage.arabic ? s.name : s.englishName;
  }

  String surahTitle(int n) => '$n. ${surahName(n)}';

  int startPage(int sura) => db?.page(AyahKey(sura, 1)) ?? 1;

  List<int> get juzStartPages {
    final db = this.db, meta = this.meta;
    if (db == null || meta == null) return const [];
    return [for (final k in meta.juzStarts) ?db.page(k)];
  }

  int juzFor(int page) {
    final starts = juzStartPages;
    var i = 0;
    for (var j = 0; j < starts.length; j++) {
      if (starts[j] <= page) i = j;
    }
    return i + 1;
  }

  List<int> get quarterStartPages {
    final db = this.db, meta = this.meta;
    if (db == null || meta == null) return const [];
    return [for (final k in meta.quarterStarts) ?db.page(k)];
  }

  /// 0-based rub' al-hizb index the page falls in.
  int quarterIndex(int page) {
    final starts = quarterStartPages;
    var i = 0;
    for (var j = 0; j < starts.length; j++) {
      if (starts[j] <= page) i = j;
    }
    return i;
  }

  static String quarterLabel(int index) =>
      tr(const ['Hizb %d', '¼ Hizb %d', '½ Hizb %d', '¾ Hizb %d'][index % 4], [index ~/ 4 + 1]);

  /// Opening words of an ayah, like the original's index snippets.
  String snippet(AyahKey key, {int words = 5}) {
    final t = text.text(Edition.arabic.id, key);
    if (t == null) return '';
    final w = t.split(' ');
    return w.take(words).join(' ') + (w.length > words ? ' …' : '');
  }

  AyahKey? firstAyah(int page) {
    final a = db?.ayahs(page);
    return a == null || a.isEmpty ? null : a.first;
  }

  String pageTitle(int page) {
    final first = firstAyah(page);
    if (first == null) return tr('Page %d', [page]);
    return '${surahTitle(first.sura)} · ${tr('Page %d', [page])}';
  }

  // MARK: Actions

  void showText(InspectorTab tab, AyahKey key) {
    selected = key;
    _remember(key, listening: false);
    inspectorTab = tab;
    showInspector = true;
    notifyListeners();
  }

  /// "Surah Al-Baqara : Verse 255 : Page 42", the original's citation format.
  String citation(AyahKey key) {
    final name = surah(key.sura)?.englishName ?? '${key.sura}';
    return 'Surah $name : Verse ${key.ayah} : Page ${db?.page(key) ?? 0}';
  }

  /// Arabic, the selected translation and the citation, for copying and sharing.
  String shareText(AyahKey key) {
    final parts = <String>[];
    final a = text.text(Edition.arabic.id, key);
    if (a != null) parts.add('$a ﴿${key.ayah}﴾');
    final t = text.text(translationID, key);
    if (t != null) parts.add(t);
    parts.add(citation(key));
    return parts.join('\n\n');
  }

  String arabicWithCitation(AyahKey key) => '${text.text(Edition.arabic.id, key) ?? ''} ﴿${key.ayah}﴾\n${citation(key)}';

  String notesHtml() => library.html(surahTitle, (k) => text.text(Edition.arabic.id, k), pageTitle);
  String notesPlain() => library.plainText(surahTitle, (k) => text.text(Edition.arabic.id, k), pageTitle);
}
