import Foundation
import Observation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", french = "fr", arabic = "ar"
    var id: String { rawValue }
    /// Each language names itself, so the toggle is readable whatever is selected.
    var nativeName: String {
        switch self {
        case .english: "English"
        case .french: "Français"
        case .arabic: "العربية"
        }
    }
    var layoutDirection: LayoutDirection { self == .arabic ? .rightToLeft : .leftToRight }
}

/// App-wide UI language. Views that call `tr` read `language`, so switching re-renders them.
@Observable
final class Localizer {
    static let shared = Localizer()

    var language: AppLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "")
        ?? AppLanguage(rawValue: Locale.current.language.languageCode?.identifier ?? "") ?? .english {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
}

extension View {
    /// Lays the view out right-to-left when the UI language is Arabic.
    func appLayoutDirection() -> some View {
        environment(\.layoutDirection, Localizer.shared.language.layoutDirection)
    }
}

/// Translates an English UI string; unknown strings fall back to English.
func tr(_ english: String) -> String {
    switch Localizer.shared.language {
    case .english: english
    case .french: Strings.table[english]?.fr ?? english
    case .arabic: Strings.table[english]?.ar ?? english
    }
}

/// Translates a format string (keys use %@ / %d) and fills it in.
func tr(_ format: String, _ args: CVarArg...) -> String {
    String(format: tr(format), arguments: args)
}

private enum Strings {
    static let table: [String: (fr: String, ar: String)] = [
        // Reading modes, tabs, themes
        "Mushaf": ("Mushaf", "المصحف"),
        "Translation & Tafsir": ("Traduction et tafsir", "الترجمة والتفسير"),
        "Translation": ("Traduction", "الترجمة"),
        "Tafsir": ("Tafsir", "التفسير"),
        "Note": ("Note", "ملاحظة"),
        "Notes": ("Notes", "الملاحظات"),
        "Surahs": ("Sourates", "السور"),
        "Juz": ("Juz", "الأجزاء"),
        "Search": ("Recherche", "بحث"),
        "Marks": ("Signets", "العلامات"),
        "Page": ("Page", "الصفحة"),
        "Date": ("Date", "التاريخ"),
        "Classic": ("Classique", "كلاسيكي"),
        "Coloured": ("Couleur", "ملوّن"),
        "Night": ("Nuit", "ليلي"),
        "Arabic": ("Arabe", "العربية"),
        "Both": ("Les deux", "كلاهما"),
        "Language": ("Langue", "اللغة"),

        // Toolbar, navigation, menus
        "Next page": ("Page suivante", "الصفحة التالية"),
        "Previous page": ("Page précédente", "الصفحة السابقة"),
        "Next Page": ("Page suivante", "الصفحة التالية"),
        "Previous Page": ("Page précédente", "الصفحة السابقة"),
        "Go to page (1–604)": ("Aller à la page (1–604)", "انتقل إلى الصفحة (١–٦٠٤)"),
        "Mode": ("Mode", "الوضع"),
        "Reading Mode": ("Mode de lecture", "وضع القراءة"),
        "Two-page spread": ("Double page", "صفحتان متقابلتان"),
        "Two-Page Spread": ("Double page", "صفحتان متقابلتان"),
        "Bookmark this page": ("Marquer cette page", "ضع علامة على هذه الصفحة"),
        "Bookmark This Page": ("Marquer cette page", "ضع علامة على هذه الصفحة"),
        "Remove Bookmark": ("Retirer le signet", "إزالة العلامة"),
        "Translation, tafsir and notes": ("Traduction, tafsir et notes", "الترجمة والتفسير والملاحظات"),
        "Page appearance": ("Apparence des pages", "مظهر الصفحات"),
        "Pages": ("Pages", "الصفحات"),
        "Brightness": ("Luminosité", "السطوع"),
        "Swipe to turn pages": ("Balayer pour tourner les pages", "اسحب لقلب الصفحات"),
        "Swipe to Turn Pages": ("Balayer pour tourner les pages", "اسحب لقلب الصفحات"),
        "Subjects": ("Thèmes", "المواضيع"),
        "Page Theme": ("Thème des pages", "نمط الصفحات"),
        "Navigate": ("Navigation", "التنقل"),
        "Recitation": ("Récitation", "التلاوة"),
        "Mushaf Help": ("Aide de Mushaf", "مساعدة المصحف"),
        "About This Sadaqa Jariyah": ("À propos de cette sadaqa jariya", "عن هذه الصدقة الجارية"),
        "Export Notes & Bookmarks as HTML…": ("Exporter notes et signets en HTML…", "تصدير الملاحظات والعلامات بصيغة HTML…"),
        "Export Notes & Bookmarks as JSON…": ("Exporter notes et signets en JSON…", "تصدير الملاحظات والعلامات بصيغة JSON…"),
        "Email Notes & Bookmarks…": ("Envoyer notes et signets par e-mail…", "إرسال الملاحظات والعلامات بالبريد…"),
        "Import Notes & Bookmarks…": ("Importer notes et signets…", "استيراد الملاحظات والعلامات…"),
        "Download All Pages for Offline Reading": ("Télécharger toutes les pages (hors ligne)", "تنزيل كل الصفحات للقراءة دون اتصال"),
        "Downloading pages for offline use…": ("Téléchargement des pages…", "جارٍ تنزيل الصفحات…"),
        "There are no notes or bookmarks to export": ("Aucune note ni signet à exporter", "لا توجد ملاحظات أو علامات للتصدير"),

        // Status
        "Preparing…": ("Préparation…", "جارٍ التحضير…"),
        "Downloading ayah coordinates…": ("Téléchargement des positions des versets…", "جارٍ تنزيل مواضع الآيات…"),
        "Couldn't load the mushaf": ("Impossible de charger le mushaf", "تعذّر تحميل المصحف"),
        "Try Again": ("Réessayer", "أعد المحاولة"),
        "Retry": ("Réessayer", "أعد المحاولة"),
        "Loading surah list…": ("Chargement des sourates…", "جارٍ تحميل السور…"),
        "Loading index…": ("Chargement de l'index…", "جارٍ تحميل الفهرس…"),
        "Downloading %@…": ("Téléchargement : %@…", "جارٍ تنزيل %@…"),

        // Ayah menu
        "Play From Here": ("Lire à partir d'ici", "التلاوة من هنا"),
        "Play This Ayah Only": ("Lire ce verset seulement", "تلاوة هذه الآية فقط"),
        "Memorisation Range": ("Plage de mémorisation", "نطاق الحفظ"),
        "Set as Range Start": ("Définir comme début", "تعيين كبداية النطاق"),
        "Set as Range End": ("Définir comme fin", "تعيين كنهاية النطاق"),
        "Play Range": ("Lire la plage", "تلاوة النطاق"),
        "Add Note…": ("Ajouter une note…", "إضافة ملاحظة…"),
        "Edit Note…": ("Modifier la note…", "تعديل الملاحظة…"),
        "Copy Arabic Text": ("Copier le texte arabe", "نسخ النص العربي"),
        "Copy Arabic text": ("Copier le texte arabe", "نسخ النص العربي"),
        "Copy with Translation": ("Copier avec la traduction", "نسخ مع الترجمة"),
        "Share…": ("Partager…", "مشاركة…"),
        "Share this ayah": ("Partager ce verset", "مشاركة هذه الآية"),
        "Remove Page Bookmark": ("Retirer le signet de la page", "إزالة علامة الصفحة"),
        "Bookmark Page %d": ("Marquer la page %d", "ضع علامة على الصفحة %d"),
        "%@ — Ayah %d": ("%@ — Verset %d", "%@ — الآية %d"),

        // Audio
        "Play": ("Lecture", "تشغيل"),
        "Pause": ("Pause", "إيقاف مؤقت"),
        "Stop": ("Arrêt", "إيقاف"),
        "Next ayah": ("Verset suivant", "الآية التالية"),
        "Previous ayah": ("Verset précédent", "الآية السابقة"),
        "Next Ayah": ("Verset suivant", "الآية التالية"),
        "Previous Ayah": ("Verset précédent", "الآية السابقة"),
        "Double-click an ayah to recite": ("Double-cliquez sur un verset pour l'écouter", "انقر مرتين على آية لتلاوتها"),
        "Reciter": ("Récitateur", "القارئ"),
        "Reciter, scope and repeat": ("Récitateur, étendue et répétition", "القارئ والنطاق والتكرار"),
        "This ayah": ("Ce verset", "هذه الآية"),
        "To end of surah": ("Jusqu'à la fin de la sourate", "حتى نهاية السورة"),
        "Continue through Quran": ("Continuer dans le Coran", "متابعة في القرآن"),
        "Repeat each ayah": ("Répéter chaque verset", "تكرار كل آية"),
        "Repeat selection": ("Répéter la sélection", "تكرار التحديد"),
        "Once": ("Une fois", "مرة"),
        "Play To — choose a stopping point": ("Lire jusqu'à — choisir un point d'arrêt", "التلاوة إلى — اختر نقطة التوقف"),
        "From": ("De", "من"),
        "To": ("À", "إلى"),
        "Play Selection": ("Lire la sélection", "تلاوة التحديد"),
        "Play the memorisation range": ("Lire la plage de mémorisation", "تلاوة نطاق الحفظ"),
        "Range %@–%@": ("Plage %@–%@", "النطاق %@–%@"),
        "Ayah %d": ("Verset %d", "الآية %d"),
        "Recite this ayah": ("Réciter ce verset", "تلاوة هذه الآية"),

        // Inspector & study mode
        "No Ayah Selected": ("Aucun verset sélectionné", "لم تُحدَّد آية"),
        "Click an ayah on the page to see its translation, tafsir and your notes.":
            ("Cliquez sur un verset pour voir sa traduction, son tafsir et vos notes.",
             "انقر على آية في الصفحة لعرض ترجمتها وتفسيرها وملاحظاتك."),
        "Source": ("Source", "المصدر"),
        "Show": ("Afficher", "عرض"),
        "Saved %@": ("Enregistré %@", "حُفظت %@"),
        "Commentary for ayahs %@ is under %@.": ("Le commentaire des versets %@ se trouve sous %@.", "تفسير الآيات %@ مذكور عند الآية %@."),
        "Makki": ("Mecquoise", "مكية"),
        "Madani": ("Médinoise", "مدنية"),
        "%d verses": ("%d versets", "%d آية"),

        // Sidebar
        "Surah name or number": ("Nom ou numéro de sourate", "اسم السورة أو رقمها"),
        "Arabic or translation text": ("Texte arabe ou traduction", "نص عربي أو ترجمة"),
        "Search the Arabic text (without needing diacritics) or the %@ translation.":
            ("Cherchez dans le texte arabe (sans voyelles) ou la traduction %@.",
             "ابحث في النص العربي (دون الحاجة إلى التشكيل) أو في ترجمة %@."),
        "Searching…": ("Recherche…", "جارٍ البحث…"),
        "No results": ("Aucun résultat", "لا نتائج"),
        "%@ results": ("%@ résultats", "%@ نتيجة"),
        "Show more results…": ("Plus de résultats…", "عرض المزيد من النتائج…"),
        "Tap the tassel at the top of a page to bookmark it.": ("Touchez le ruban en haut d'une page pour la marquer.", "انقر الشريط أعلى الصفحة لوضع علامة عليها."),
        "Sort by": ("Trier par", "ترتيب حسب"),
        "Rename…": ("Renommer…", "إعادة تسمية…"),
        "Rename Bookmark": ("Renommer le signet", "إعادة تسمية العلامة"),
        "Title": ("Titre", "العنوان"),
        "Save": ("Enregistrer", "حفظ"),
        "Cancel": ("Annuler", "إلغاء"),
        "Right-click an ayah and choose Add Note.": ("Clic droit sur un verset, puis « Ajouter une note ».", "انقر بزر الفأرة الأيمن على آية واختر «إضافة ملاحظة»."),
        "Delete Note": ("Supprimer la note", "حذف الملاحظة"),
        "Page %d": ("Page %d", "الصفحة %d"),
        "Juz' %d": ("Juz' %d", "الجزء %d"),
        "Hizb %d": ("Hizb %d", "الحزب %d"),
        "¼ Hizb %d": ("¼ Hizb %d", "ربع الحزب %d"),
        "½ Hizb %d": ("½ Hizb %d", "نصف الحزب %d"),
        "¾ Hizb %d": ("¾ Hizb %d", "ثلاثة أرباع الحزب %d"),
        "Remove bookmark": ("Retirer le signet", "إزالة العلامة"),
        "Tap the tassel to bookmark this page": ("Touchez le ruban pour marquer cette page", "انقر الشريط لوضع علامة على هذه الصفحة"),

        // Help
        "Using Mushaf": ("Utiliser Mushaf", "استخدام المصحف"),
        "Done": ("OK", "تم"),
        "Click an ayah to select it and see its translation, tafsir and note. Double-click to recite from it.":
            ("Cliquez sur un verset pour voir sa traduction, son tafsir et sa note. Double-cliquez pour lancer la récitation.",
             "انقر على آية لتحديدها وعرض ترجمتها وتفسيرها وملاحظتها، وانقر مرتين لبدء التلاوة منها."),
        "Right-click an ayah for the menu: play, memorisation range, translation, tafsir, note, copy and share.":
            ("Clic droit sur un verset pour le menu : lecture, plage de mémorisation, traduction, tafsir, note, copie et partage.",
             "انقر بزر الفأرة الأيمن على آية لفتح القائمة: التلاوة ونطاق الحفظ والترجمة والتفسير والملاحظة والنسخ والمشاركة."),
        "Tap the tassel at the top of a page to bookmark it. Tap it again to remove the bookmark.":
            ("Touchez le ruban en haut d'une page pour la marquer, et touchez-le à nouveau pour retirer le signet.",
             "انقر الشريط أعلى الصفحة لوضع علامة عليها، وانقره مرة أخرى لإزالتها."),
        "Use the ← → keys, the toolbar arrows, a two-finger swipe, or click and drag the page with the mouse to turn pages. Swiping can be turned off under Page Appearance.":
            ("Utilisez les touches ← →, les flèches de la barre d'outils, un balayage à deux doigts, ou cliquez-glissez la page avec la souris. Le balayage se désactive dans Apparence des pages.",
             "استخدم مفتاحي ← → أو أسهم شريط الأدوات أو السحب بإصبعين، أو انقر واسحب الصفحة بالفأرة لقلب الصفحات. يمكن إيقاف السحب من «مظهر الصفحات»."),
        "Drag the slider below the page to jump anywhere; it shows the surah, juz' and hizb.":
            ("Faites glisser le curseur sous la page pour aller n'importe où ; il indique la sourate, le juz' et le hizb.",
             "اسحب المؤشر أسفل الصفحة للانتقال إلى أي موضع؛ ويعرض السورة والجزء والحزب."),
        "In the recitation options, repeat each ayah or the whole selection (up to ∞) and pick a stopping point with Play To.":
            ("Dans les options de récitation, répétez chaque verset ou toute la sélection (jusqu'à ∞) et choisissez un point d'arrêt.",
             "من خيارات التلاوة كرّر كل آية أو التحديد كاملًا (حتى ∞) واختر نقطة التوقف."),
        "Notes appear as yellow tabs in the page margin. Export them with your bookmarks from the File menu, as HTML, JSON or by email.":
            ("Les notes apparaissent en onglets jaunes dans la marge. Exportez-les avec vos signets depuis le menu Fichier (HTML, JSON ou e-mail).",
             "تظهر الملاحظات كعلامات صفراء في هامش الصفحة. صدّرها مع العلامات من قائمة «ملف» بصيغة HTML أو JSON أو بالبريد."),
        "The Search tab finds words in the Arabic text, with or without diacritics, or in the translation.":
            ("L'onglet Recherche trouve des mots dans le texte arabe, avec ou sans voyelles, ou dans la traduction.",
             "يبحث تبويب «بحث» عن الكلمات في النص العربي بالتشكيل أو بدونه، أو في الترجمة."),
        "Links like mushaf://ayah/2/255 or mushaf://page/50 open the app at that place.":
            ("Les liens comme mushaf://ayah/2/255 ou mushaf://page/50 ouvrent l'app à cet endroit.",
             "الروابط مثل mushaf://ayah/2/255 أو mushaf://page/50 تفتح التطبيق عند ذلك الموضع."),

        // Pages: install or read online
        "Mushaf Pages": ("Pages du mushaf", "صفحات المصحف"),
        "Download all 604 pages (about %d MB) from GitHub to read offline, or read online: each page loads as you open it.":
            ("Téléchargez les 604 pages (environ %d Mo) depuis GitHub pour lire hors ligne, ou lisez en ligne : chaque page se charge à l'ouverture.",
             "نزّل الصفحات الـ٦٠٤ (نحو %d ميغابايت) من GitHub للقراءة دون اتصال، أو اقرأ عبر الإنترنت: تُحمَّل كل صفحة عند فتحها."),
        "Read Online": ("Lire en ligne", "القراءة عبر الإنترنت"),
        "Download (%d MB)": ("Télécharger (%d Mo)", "تنزيل (%d ميغابايت)"),
        "Downloading pages… %d%%": ("Téléchargement des pages… %d %%", "جارٍ تنزيل الصفحات… %d٪"),
        "You can keep reading online while the pages download.": ("Vous pouvez continuer à lire en ligne pendant le téléchargement.", "يمكنك متابعة القراءة عبر الإنترنت أثناء التنزيل."),
        "Cancel Download": ("Annuler le téléchargement", "إلغاء التنزيل"),
        "Continue Reading": ("Continuer la lecture", "متابعة القراءة"),
        "Installing pages…": ("Installation des pages…", "جارٍ تثبيت الصفحات…"),
        "All pages are installed. The mushaf now works offline.": ("Toutes les pages sont installées. Le mushaf fonctionne hors ligne.", "ثُبّتت كل الصفحات، ويعمل المصحف الآن دون اتصال."),
        "Remove Downloaded Pages": ("Supprimer les pages téléchargées", "حذف الصفحات المنزّلة"),
        "Download Pages for Offline Reading…": ("Télécharger les pages pour lire hors ligne…", "تنزيل الصفحات للقراءة دون اتصال…"),
        "Installed": ("Installées", "مثبّتة"),
        "Remove": ("Supprimer", "حذف"),
        "Online": ("En ligne", "عبر الإنترنت"),
        "Download": ("Télécharger", "تنزيل"),

        // Dedication page
        "Begin Reading": ("Commencer la lecture", "ابدأ القراءة"),

        // Continue where reading stopped
        "Continue Listening": ("Continuer l'écoute", "متابعة الاستماع"),
        "Start from the Beginning": ("Commencer depuis le début", "البدء من البداية"),

        // Ayah cards and update notifications
        "Share as Image": ("Partager en image", "مشاركة كصورة"),
        "Share as Image…": ("Partager en image…", "مشاركة كصورة…"),
        "Emerald": ("Émeraude", "زمردي"),
        "Parchment": ("Parchemin", "رقّ"),
        "Translation on the card": ("Traduction sur la carte", "الترجمة على البطاقة"),
        "Copy Image": ("Copier l'image", "نسخ الصورة"),
        "Save Image…": ("Enregistrer l'image…", "حفظ الصورة…"),
        "Check for Updates…": ("Rechercher des mises à jour…", "التحقق من التحديثات…"),
        "Download Mushaf": ("Télécharger Mushaf", "تحميل المصحف"),
        "Android (APK)": ("Android (APK)", "أندرويد (APK)"),
        "Google Play": ("Google Play", "جوجل بلاي"),
        "Windows (installer)": ("Windows (installateur)", "ويندوز (مثبّت)"),
        "Windows (portable)": ("Windows (portable)", "ويندوز (نسخة محمولة)"),
        "macOS": ("macOS", "ماك"),
        "iPhone & iPad": ("iPhone et iPad", "آيفون وآيباد"),
        "Web reader": ("Lecteur web", "القارئ على الويب"),
        "All releases on GitHub": ("Toutes les versions sur GitHub", "جميع الإصدارات على GitHub"),
        "Mushaf %@ is available. You have %@.": ("Mushaf %@ est disponible. Vous avez la version %@.", "يتوفر المصحف %@، ولديك الإصدار %@."),
        "Quran Reader HD %@ is available. You have %@.": ("Quran Reader HD %@ est disponible. Vous avez la version %@.", "يتوفر Quran Reader HD %@، ولديك الإصدار %@."),
        "Download Update": ("Télécharger la mise à jour", "تنزيل التحديث"),
        "Later": ("Plus tard", "لاحقًا"),
        "Skip This Version": ("Ignorer cette version", "تخطّي هذا الإصدار"),
        "You have the latest version": ("Vous avez la dernière version", "لديك أحدث إصدار"),
        "Version %@": ("Version %@", "الإصدار %@"),
        "Couldn't check for updates": ("Impossible de vérifier les mises à jour", "تعذّر التحقق من التحديثات"),
        // Apple TV
        "Juz %d": ("Juz %d", "الجزء %d"),
        "Night mode": ("Mode nuit", "الوضع الليلي"),
        "Recite from this page": ("Réciter depuis cette page", "التلاوة من هذه الصفحة"),
        "Stop recitation": ("Arrêter la récitation", "إيقاف التلاوة"),
        "Loading…": ("Chargement…", "جارٍ التحميل…"),
        "Couldn't load the Mushaf. Check the connection.": ("Impossible de charger le Mushaf. Vérifiez la connexion.", "تعذّر تحميل المصحف. تحقّق من الاتصال."),
        "Swipe to turn pages · Play/Pause to recite · Click for the menu": (
            "Balayez pour tourner les pages · Lecture/Pause pour réciter · Cliquez pour le menu",
            "اسحب لتقليب الصفحات · زر التشغيل للتلاوة · اضغط لفتح القائمة"),
        "Settings": ("Réglages", "الإعدادات"),
        // The Friday reminder
        "Reminders": ("Rappels", "التذكيرات"),
        "Surat Al-Kahf on Fridays": ("Sourate Al-Kahf le vendredi", "سورة الكهف يوم الجمعة"),
        "Time": ("Heure", "الوقت"),
        "Friday: Surat Al-Kahf": ("Vendredi : sourate Al-Kahf", "الجمعة: سورة الكهف"),
        "“Whoever reads Surat Al-Kahf on Friday will have a light shining for them between the two Fridays.”": (
            "« Celui qui lit la sourate Al-Kahf le vendredi, une lumière brillera pour lui entre les deux vendredis. »",
            "«مَن قرأ سورة الكهف في يوم الجمعة أضاء له من النور ما بين الجمعتين»"),
        // Sync between devices (same words as the Flutter app)
        "Sync between devices": ("Synchronisation entre appareils", "المزامنة بين الأجهزة"),
        "Off": ("Désactivée", "متوقفة"),
        "On": ("Activée", "مفعّلة"),
        "Syncing…": ("Synchronisation…", "جارٍ المزامنة…"),
        "Synced just now": ("Synchronisé à l'instant", "تمت المزامنة الآن"),
        "Synced %d min ago": ("Synchronisé il y a %d min", "تمت المزامنة قبل %d دقيقة"),
        "Enter the six words exactly as your other device shows them": ("Saisissez les six mots tels que votre autre appareil les affiche", "أدخل الكلمات الست كما يعرضها جهازك الآخر"),
        "Turn off sync?": ("Désactiver la synchronisation ?", "إيقاف المزامنة؟"),
        "This device keeps its bookmarks, notes and settings. To also remove the synced copy from the server, choose Turn Off and Erase: other devices using this code then stop syncing too.": ("Cet appareil garde ses signets, notes et réglages. Pour supprimer aussi la copie synchronisée du serveur, choisissez Désactiver et effacer : les autres appareils utilisant ce code cessent alors aussi de se synchroniser.", "يحتفظ هذا الجهاز بعلاماته وملاحظاته وإعداداته. لحذف النسخة المزامنة من الخادم أيضًا، اختر إيقاف وحذف: عندها تتوقف الأجهزة الأخرى التي تستخدم هذا الرمز عن المزامنة أيضًا."),
        "Could not reach the sync server": ("Impossible de joindre le serveur de synchronisation", "تعذّر الوصول إلى خادم المزامنة"),
        "Your sync code": ("Votre code de synchronisation", "رمز المزامنة الخاص بك"),
        "Keep the code private: anyone who has it can see your synced notes and bookmarks.": ("Gardez ce code pour vous : toute personne qui le connaît peut voir vos notes et signets synchronisés.", "احتفظ بالرمز لنفسك: كل من يعرفه يمكنه رؤية ملاحظاتك وعلاماتك المزامنة."),
        "Turn Off and Erase": ("Désactiver et effacer", "إيقاف وحذف"),
        "Turn Off": ("Désactiver", "إيقاف"),
        "Copy": ("Copier", "نسخ"),
        "Sync Now": ("Synchroniser", "زامن الآن"),
        "Enter the sync code shown on your other device.": ("Saisissez le code de synchronisation affiché sur votre autre appareil.", "أدخل رمز المزامنة الظاهر على جهازك الآخر."),
        "six words": ("six mots", "ست كلمات"),
        "Back": ("Retour", "رجوع"),
        "Sync": ("Synchroniser", "مزامنة"),
        "Keep your bookmarks, notes, reading position and settings the same on your phone, tablet and computer.": ("Gardez les mêmes signets, notes, position de lecture et réglages sur votre téléphone, votre tablette et votre ordinateur.", "اجعل علاماتك وملاحظاتك وموضع قراءتك وإعداداتك نفسها على هاتفك وجهازك اللوحي وحاسوبك."),
        "No account: a private six-word code links your devices.": ("Aucun compte : un code privé de six mots relie vos appareils.", "بلا حساب: رمز خاص من ست كلمات يربط أجهزتك."),
        "Encrypted on your device: the server cannot read your notes.": ("Chiffré sur votre appareil : le serveur ne peut pas lire vos notes.", "مشفّرة على جهازك: لا يستطيع الخادم قراءة ملاحظاتك."),
        "Off until you turn it on, and you can turn it off at any time.": ("Désactivée tant que vous ne l'activez pas, et vous pouvez l'arrêter à tout moment.", "متوقفة حتى تفعّلها، ويمكنك إيقافها في أي وقت."),
        "I Have a Code": ("J'ai un code", "لديّ رمز"),
        "Start Sync": ("Activer la synchronisation", "ابدأ المزامنة"),
        "Your other device is on page %d": ("Votre autre appareil est à la page %d", "جهازك الآخر عند الصفحة %d"),
        "Go": ("Ouvrir", "انتقل"),
        "Dismiss": ("Ignorer", "إخفاء"),
        "Sync is not available yet": ("La synchronisation n'est pas encore disponible", "المزامنة غير متاحة بعد"),
        "The server did not answer": ("Le serveur n'a pas répondu", "لم يستجب الخادم"),
        "The synced data could not be read": ("Les données synchronisées sont illisibles", "تعذّرت قراءة البيانات المزامنة"),
        "Other devices kept changing the data; will try again": ("Les autres appareils modifiaient les données ; nouvel essai bientôt", "كانت الأجهزة الأخرى تغيّر البيانات؛ ستتم المحاولة مجددًا"),
        "Sync Between Devices…": ("Synchronisation entre appareils…", "المزامنة بين الأجهزة…"),
        "Manage": ("Gérer", "إدارة"),
        "Set Up": ("Configurer", "إعداد"),
        "To sync another device, choose Sync between devices there (in Settings on a phone, tablet or Apple TV, in the File menu on a Mac), then I Have a Code, and enter these six words.": ("Pour synchroniser un autre appareil, choisissez-y Synchronisation entre appareils (dans les Réglages sur un téléphone, une tablette ou une Apple TV, dans le menu Fichier sur un Mac), puis J'ai un code, et saisissez ces six mots.", "لمزامنة جهاز آخر، اختر فيه المزامنة بين الأجهزة (من الإعدادات على الهاتف أو الجهاز اللوحي أو Apple TV، ومن قائمة ملف على الماك)، ثم لديّ رمز، وأدخل هذه الكلمات الست."),
        "Zoom In": ("Zoom avant", "تكبير"),
        "Zoom Out": ("Zoom arrière", "تصغير"),
        "Actual Size": ("Taille réelle", "الحجم الفعلي"),
        // Memorisation (Memorise.swift)
        "Memorise": ("Mémoriser", "الحفظ"),
        "Memorisation": ("Mémorisation", "الحفظ"),
        "Not yet": ("Pas encore", "لم أبدأ"),
        "Revising": ("En révision", "قيد المراجعة"),
        "Memorised": ("Mémorisée", "محفوظة"),
        "To revise today": ("À réviser aujourd'hui", "مراجعة اليوم"),
        "Revised": ("Révisée", "تمت المراجعة"),
        "Surahs memorised": ("Sourates mémorisées", "السور المحفوظة"),
        "Khatmah plan": ("Plan de khatmah", "خطة الختمة"),
        "Day %d of %d": ("Jour %d sur %d", "اليوم %d من %d"),
        "%d pages a day": ("%d pages par jour", "%d صفحة يوميًا"),
        "Read pages %d to %d": ("Lire les pages %d à %d", "اقرأ الصفحات من %d إلى %d"),
        "Today's portion is read": ("Portion du jour lue", "قرأت ورد اليوم"),
        "Stop the plan": ("Arrêter le plan", "إيقاف الخطة"),
        "Khatmah complete, may Allah accept it.": ("Khatmah terminée, qu'Allah l'accepte.", "تمت الختمة، تقبّل الله منك."),
        "Finish the Quran in %d days": ("Finir le Coran en %d jours", "اختم القرآن في %d يومًا"),
        "The name of Allah in black": ("Le nom d'Allah en noir", "لفظ الجلالة بالأسود"),
        "Hide the words": ("Masquer les mots", "إخفاء الكلمات"),
        "Reveal the next word": ("Afficher le mot suivant", "إظهار الكلمة التالية"),
        "Show the whole page": ("Afficher toute la page", "إظهار الصفحة كاملة"),
        "Hide them all again": ("Tout masquer à nouveau", "إخفاء الكل من جديد"),
        "First word as a hint": ("Premier mot en indice", "الكلمة الأولى للتلميح"),
        "Dim the other verses while reciting": ("Estomper les autres versets pendant la récitation", "تعتيم الآيات الأخرى أثناء التلاوة"),
        "Mark mistakes": ("Marquer les erreurs", "تحديد الأخطاء"),
        "Clear the mistakes on these pages": ("Effacer les erreurs de ces pages", "مسح أخطاء هذه الصفحات"),
        "Record my recitation": ("Enregistrer ma récitation", "تسجيل تلاوتي"),
        "Stop recording": ("Arrêter l'enregistrement", "إيقاف التسجيل"),
        "Compare with the reciter": ("Comparer avec le récitateur", "المقارنة مع القارئ"),
        "Surahs Memorised and Khatmah…": ("Sourates mémorisées et khatmah…", "السور المحفوظة والختمة…"),
        "Surahs memorised and khatmah": ("Sourates mémorisées et khatmah", "السور المحفوظة والختمة"),
        "Click: reveal the next word · ◀ ▶ turn the pages": ("Clic : mot suivant · ◀ ▶ tourner les pages", "انقر: الكلمة التالية · ◀ ▶ تقليب الصفحات"),
    ]
}
