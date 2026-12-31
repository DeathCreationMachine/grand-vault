import SwiftUI

// MARK: - In-app language (next version)
//
// Same pattern as Gift for a Stranger: an in-code EN/AR table, no
// .lproj/.xcstrings. The default is `.system`, so an Arabic iPhone
// gets Arabic + RTL on first launch; Settings can override to
// Arabic or English. Switching is instant: the app root observes
// LanguageStore and rebuilds with the new layout direction.
//
// Car make/model/trim names, Vice fictional names and rival aliases
// intentionally stay Latin — they are names, not UI copy. Stored
// values (category, rarity tier, colour, source note, bounty title)
// stay English in the garage JSON; only their display is translated
// here, so no saved data or backend contract changes.

enum Lang: String {
    case ar
    case en

    var layoutDirection: LayoutDirection {
        self == .ar ? .rightToLeft : .leftToRight
    }
}

enum LanguagePref: String, CaseIterable, Identifiable {
    case system
    case arabic
    case english

    var id: String { rawValue }

    var resolved: Lang {
        switch self {
        case .arabic: return .ar
        case .english: return .en
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("ar") ? .ar : .en
        }
    }
}

/// Single source of truth for the language preference. The app root
/// observes `shared`; non-view code (auth, identification,
/// monetization, notifications) reads the current language through
/// `tr`/`trf` at message-creation time.
final class LanguageStore: ObservableObject {
    static let shared = LanguageStore()

    @Published var pref: LanguagePref {
        didSet { UserDefaults.standard.set(pref.rawValue, forKey: "languagePref") }
    }

    init() {
        pref = LanguagePref(
            rawValue: UserDefaults.standard.string(forKey: "languagePref") ?? ""
        ) ?? .system
    }

    var lang: Lang { pref.resolved }
}

enum L10n {
    static var lang: Lang { LanguageStore.shared.lang }

    /// Translate a UI string keyed by its English copy. Unknown keys
    /// (make/model names, server text) pass through unchanged.
    static func tr(_ en: String) -> String {
        lang == .ar ? (ar[en] ?? en) : en
    }

    /// Translate a template with `%@` placeholders, filled in order.
    /// Both languages carry the same placeholders (checked statically).
    static func trf(_ en: String, _ args: String...) -> String {
        var result = tr(en)
        for arg in args {
            if let range = result.range(of: "%@") {
                result.replaceSubrange(range, with: arg)
            }
        }
        return result
    }

    /// Letter-spacing breaks Arabic letter joining, so tracked Latin
    /// headlines drop their tracking in Arabic.
    static func tracking(_ value: CGFloat) -> CGFloat {
        lang == .ar ? 0 : value
    }

    /// Stored source notes are English; translate the known ones for
    /// display, including the two composed fallback prefixes. Any
    /// other note (e.g. raw server text) shows as stored.
    static func sourceNote(_ note: String) -> String {
        if lang == .en { return note }
        if let translated = ar[note] { return translated }
        let offline = "Offline body-style estimate — connect to identify the exact car, or tap Not this vehicle? to pick it."
        if note.hasSuffix(offline) {
            let prefix = String(note.dropLast(offline.count))
            if prefix == "Could not reach Grand Vault AI. " {
                return tr("Could not reach Grand Vault AI.") + " " + tr(offline)
            }
            if prefix.hasPrefix("Your Scanner AI failed (") && prefix.hasSuffix(") ") {
                let detail = String(prefix.dropFirst("Your Scanner AI failed (".count).dropLast(2))
                return trf("Your Scanner AI failed (%@)", detail) + " " + tr(offline)
            }
        }
        return note
    }

    // MARK: Arabic table (key = English copy)

    static let ar: [String: String] = [
        // Tabs / general
        "Scanner": "الماسح",
        "Garage": "المرآب",
        "Leaderboard": "لوحة الصدارة",
        "Settings": "الإعدادات",
        "Close": "إغلاق",
        "Cancel": "إلغاء",
        "OK": "حسنًا",
        "Save": "حفظ",
        "Edit": "تعديل",
        "Share": "مشاركة",
        "All": "الكل",
        "Try again": "حاول مجددًا",
        "Working…": "جارٍ العمل…",
        "Driver": "سائق",
        "Guest driver": "سائق ضيف",
        "Category": "الفئة",
        "Status": "الحالة",
        "In your garage": "في مرآبك",
        "Garage value": "قيمة المرآب",
        "Language": "اللغة",
        "System": "النظام",
        "Arabic": "العربية",
        "English": "الإنجليزية",
        "Follows your iPhone language unless you choose one here.":
            "يتبع لغة الآيفون ما لم تختر لغة هنا.",

        // Landing / sign-in
        "Scan a car. Know what it is, and what it is worth.":
            "امسح سيارة. اعرف ما هي، وكم تساوي.",
        "World First +50%": "الأول عالميًا +50%",
        "Streaks": "سلاسل الأيام",
        "Daily Bounties": "مهام يومية",
        "Vice bonus +25%": "مكافأة Vice +25%",
        "Sign in": "تسجيل الدخول",
        "How it works": "كيف يعمل؟",
        "Open your garage": "افتح مرآبك",
        "Continue as guest": "المتابعة كضيف",
        "Guest garages live on this iPhone. Sign in any time in Settings to back yours up.":
            "مرآب الضيف محفوظ على هذا الآيفون. سجّل دخولك في أي وقت من الإعدادات لحفظ نسخة احتياطية.",
        "Privacy policy": "سياسة الخصوصية",
        "Terms of service": "شروط الخدمة",

        // Scanner
        "Camera unavailable": "الكاميرا غير متاحة",
        "Grand Vault needs camera access to scan real vehicles. Allow camera access in Settings to scan.":
            "يحتاج Grand Vault إلى إذن الكاميرا لمسح المركبات الحقيقية. اسمح بالوصول إلى الكاميرا من الإعدادات للمسح.",
        "Not a real vehicle": "ليست مركبة حقيقية",
        "Already scanned": "تم مسحها من قبل",
        "Fair play: the same vehicle can be added once per 90 seconds, and that photo looks like the scan you just added. Try again in %@s, or scan a different vehicle.":
            "لعب عادل: يمكن إضافة المركبة نفسها مرة واحدة كل 90 ثانية، ويبدو أن هذه الصورة هي نفس المسح الذي أضفته للتو. حاول مجددًا بعد %@ ثانية، أو امسح مركبة أخرى.",
        "Scan failed": "فشل المسح",
        "Allow camera access in Settings to scan":
            "اسمح بالوصول إلى الكاميرا من الإعدادات للمسح",
        "Settings, %@ day streak": "الإعدادات، سلسلة %@ يوم",
        "Share your garage": "شارك مرآبك",
        "Daily Bounties, %@ of 3 complete": "المهام اليومية، أُنجز %@ من 3",
        "Frame the whole vehicle": "اجعل المركبة كاملة داخل الإطار",
        "Added to garage": "أُضيفت إلى المرآب",
        "Dismiss result": "إغلاق النتيجة",
        "Not this vehicle?": "ليست هذه المركبة؟",
        "Collapse result": "طيّ النتيجة",
        "Tap to retry": "اضغط للمحاولة مجددًا",
        "Hold to scan": "اضغط مطولًا للمسح",
        "The camera could not capture a photo. Try again.":
            "تعذّر على الكاميرا التقاط صورة. حاول مجددًا.",
        "Corrected by you.": "صحّحتها أنت.",

        // Score breakdown / streak / rarity
        "Base Value": "القيمة الأساسية",
        "World First": "الأول عالميًا",
        "Vice bonus": "مكافأة Vice",
        "+%@ Vice bonus": "+%@ مكافأة Vice",
        "%@ Rarity": "ندرة %@",
        "%@ rarity": "ندرة %@",
        "Streak bonus": "مكافأة السلسلة",
        "%@-DAY STREAK!": "سلسلة %@ يوم!",
        "1 more day to +%@%": "يوم واحد آخر حتى +%@%",
        "%@ more days to +%@%": "%@ أيام أخرى حتى +%@%",
        "Max streak bonus +10%": "أقصى مكافأة سلسلة +10%",
        "Rare": "نادر",
        "Epic": "ملحمي",
        "Legendary": "أسطوري",
        "Common": "عادي",

        // Daily Bounties
        "Three bounties a day. Each one you complete adds +$1,000 bounty credit to your garage total.":
            "ثلاث مهام في اليوم. كل مهمة تنجزها تضيف +$1,000 رصيد مهام إلى إجمالي مرآبك.",
        "Bounty credit": "رصيد المهام",
        "included in total": "مشمول في الإجمالي",
        "Scan an SUV": "امسح سيارة SUV",
        "Scan a red car": "امسح سيارة حمراء",
        "Scan a car worth $50K+ base": "امسح سيارة قيمتها الأساسية $50K أو أكثر",
        "Scan a Vice vehicle": "امسح مركبة Vice",
        "Scan 2 cars today": "امسح سيارتين اليوم",
        "Scan a coupe or sports car": "امسح سيارة كوبيه أو رياضية",
        "Scan a white car": "امسح سيارة بيضاء",
        "Scan a sedan": "امسح سيارة سيدان",
        "Scan a muscle car": "امسح سيارة عضلات",
        "Daily Bounties are up": "المهام اليومية جاهزة",
        "Three new bounties today. Scan a car and claim the credit.":
            "ثلاث مهام جديدة اليوم. امسح سيارة واكسب الرصيد.",

        // Correction picker
        "Pick the correct vehicle. Your photo and scan date stay the same.":
            "اختر المركبة الصحيحة. ستبقى صورتك وتاريخ المسح كما هما.",
        "Search make or model": "ابحث عن الشركة أو الطراز",
        "Search model": "ابحث عن الطراز",
        "Quick picks": "اختيارات سريعة",
        "All makes": "كل الشركات",
        "No makes match that search.": "لا توجد شركات مطابقة لهذا البحث.",
        "Could not load the full car database. Showing bundled makes — check your connection and reopen to search every make.":
            "تعذّر تحميل قاعدة بيانات السيارات الكاملة. نعرض الشركات المدمجة — تحقق من اتصالك وأعد الفتح للبحث في كل الشركات.",
        "Loading the free NHTSA car database…": "جارٍ تحميل قاعدة بيانات NHTSA المجانية للسيارات…",
        "Search to browse every make in the free NHTSA car database, then pick the model.":
            "ابحث لتصفح كل الشركات في قاعدة بيانات NHTSA المجانية للسيارات، ثم اختر الطراز.",
        "Loading models…": "جارٍ تحميل الطرازات…",
        "Could not load models for this make. Check your connection and try again.":
            "تعذّر تحميل طرازات هذه الشركة. تحقق من اتصالك وحاول مجددًا.",
        "No models are listed for this make in the database. Go back and try another make, or use a quick pick.":
            "لا توجد طرازات مدرجة لهذه الشركة في قاعدة البيانات. ارجع وجرّب شركة أخرى، أو استخدم اختيارًا سريعًا.",
        "No models match that search.": "لا توجد طرازات مطابقة لهذا البحث.",

        // Help
        "Scan a real vehicle": "امسح مركبة حقيقية",
        "Point the camera at a real vehicle in public, frame the whole vehicle, then press and hold the mint scan button for 1 second to lock. The percentage under the button tracks the lock and identification.":
            "وجّه الكاميرا نحو مركبة حقيقية في مكان عام، واجعلها كاملة داخل الإطار، ثم اضغط مطولًا على زر المسح الأخضر لمدة ثانية واحدة للتثبيت. النسبة أسفل الزر تتابع التثبيت والتعرف.",
        "We estimate the value": "نقدّر القيمة",
        "The scan photo is sent to Grand Vault AI, which identifies the make, model and trim and estimates the base value. If the identification is wrong, tap Not this vehicle? on the result card and pick the right one.":
            "تُرسل صورة المسح إلى Grand Vault AI ليتعرف على الشركة والطراز والفئة ويقدّر القيمة الأساسية. إذا كان التعرف خاطئًا، اضغط «ليست هذه المركبة؟» في بطاقة النتيجة واختر الصحيحة.",
        "Bonuses stack on the base value": "المكافآت تُضاف إلى القيمة الأساسية",
        "World First: +50% if nobody has claimed that make and model before. Vice bonus: +25% when the car matches a Vice vehicle. Rarity: Rare +$2,500, Epic +$7,500, Legendary +$15,000, based on base value. The result card shows every row you earned; tap it to collapse or expand.":
            "الأول عالميًا: +50% إذا لم يسبق لأحد المطالبة بهذه الشركة والطراز. مكافأة Vice: +25% عندما تطابق السيارة مركبة Vice. الندرة: نادر +$2,500، ملحمي +$7,500، أسطوري +$15,000، بحسب القيمة الأساسية. تعرض بطاقة النتيجة كل صف كسبته؛ اضغطها لطيّها أو توسيعها.",
        "Keep your streak alive": "حافظ على سلسلتك",
        "Scan on consecutive days to build a streak. At 3 days every scan earns +2% of base value, 7 days +5%, and 14 days +10%. Miss a day and the streak resets.":
            "امسح في أيام متتالية لبناء سلسلة. عند 3 أيام يكسب كل مسح +2% من القيمة الأساسية، وعند 7 أيام +5%، وعند 14 يومًا +10%. إذا فاتك يوم، تبدأ السلسلة من جديد.",
        "Camera only": "الكاميرا فقط",
        "Three bounties rotate every day — tap the Daily Bounties pill on the scanner. Each completed bounty adds +$1,000 bounty credit to your garage total.":
            "تتبدل ثلاث مهام كل يوم — اضغط زر المهام اليومية في الماسح. كل مهمة منجزة تضيف +$1,000 رصيد مهام إلى إجمالي مرآبك.",
        "Fair play": "اللعب العادل",
        "The same vehicle can be added once per 90 seconds. Screens, prints, toys and scale models do not count — only real vehicles in public. Never scan while driving.":
            "يمكن إضافة المركبة نفسها مرة واحدة كل 90 ثانية. الشاشات والمطبوعات والألعاب والنماذج المصغرة لا تُحتسب — المركبات الحقيقية في الأماكن العامة فقط. لا تمسح أبدًا أثناء القيادة.",

        // Garage / Vice catalog
        "Vice Vehicles": "مركبات Vice",
        "Start scanning": "ابدأ المسح",
        "%@ (%@)": "%@ (%@)",
        "Not found yet": "لم تُوجد بعد",
        "Scan a %@ to add this Vice vehicle to your garage with a +25% bonus.":
            "امسح %@ لإضافة مركبة Vice هذه إلى مرآبك مع مكافأة +25%.",

        // Vehicle detail
        "Typical specs for this vehicle — estimates, not exact trim data.":
            "مواصفات معتادة لهذه المركبة — تقديرات، وليست بيانات دقيقة للفئة.",
        "Curb weight": "الوزن",
        "%@ kg": "%@ كجم",
        "Power": "القوة",
        "%@ hp": "%@ حصان",
        "Torque": "العزم",
        "%@ Nm": "%@ نيوتن·متر",
        "0–100 km/h": "0–100 كم/ساعة",
        "Top speed": "السرعة القصوى",
        "%@ km/h": "%@ كم/ساعة",
        "Seats": "المقاعد",
        "Vice vehicle · +25% bonus": "مركبة Vice · مكافأة +25%",
        "Value breakdown": "تفصيل القيمة",
        "Vehicle value": "قيمة المركبة",
        "Back to garage": "عودة إلى المرآب",
        "Delete this scan": "حذف هذا المسح",
        "Delete this scan?": "حذف هذا المسح؟",
        "Delete scan": "حذف المسح",
        "The vehicle and its photo will be removed from your garage.":
            "ستُزال المركبة وصورتها من مرآبك.",

        // Leaderboard
        "Scan your first vehicle": "امسح أول مركبة لك",
        "Share Grand Vault with a friend and compare garages.":
            "شارك Grand Vault مع صديق وقارنا المرآبين.",

        // Settings
        "Delete your account?": "حذف حسابك؟",
        "Delete account": "حذف الحساب",
        "This removes your account, its sign-ins and your garage backup from the server. This cannot be undone. Your garage on this iPhone stays unless you delete local data below.":
            "يزيل هذا حسابك ووسائل تسجيل دخوله ونسخة مرآبك الاحتياطية من الخادم. لا يمكن التراجع عن هذا. يبقى مرآبك على هذا الآيفون ما لم تحذف البيانات المحلية بالأسفل.",
        "Delete local data?": "حذف البيانات المحلية؟",
        "Delete local data": "حذف البيانات المحلية",
        "This deletes your garage, scan photos, alias, streak and Scanner AI key from this iPhone. If you are signed in, your server backup is not deleted by this.":
            "يحذف هذا مرآبك وصور المسح واسمك المستعار وسلسلتك ومفتاح Scanner AI من هذا الآيفون. إذا كنت مسجلًا دخولك، فلن تُحذف نسختك الاحتياطية على الخادم بهذا.",
        "Driver alias": "الاسم المستعار للسائق",
        "Scans": "المسحات",
        "Streak": "السلسلة",
        "Includes +%@ bounty credit": "يشمل +%@ رصيد مهام",
        "Share Grand Vault": "مشاركة Grand Vault",
        "Ads": "الإعلانات",
        "Ads removed. Thanks for supporting Grand Vault.":
            "أُزيلت الإعلانات. شكرًا لدعمك Grand Vault.",
        "Grand Vault is free with a small banner on Garage and Leaderboard and an occasional ad after scans. Remove them forever with one purchase — no subscription.":
            "Grand Vault مجاني مع شريط إعلاني صغير في المرآب ولوحة الصدارة وإعلان أحيانًا بعد المسح. أزلها للأبد بعملية شراء واحدة — بلا اشتراك.",
        "Remove Ads — %@": "إزالة الإعلانات — %@",
        "Restore purchases": "استعادة المشتريات",
        "Scanner AI": "Scanner AI",
        "Your API key is saved. Your endpoint is used instead of Grand Vault AI":
            "مفتاح API الخاص بك محفوظ. تُستخدم نقطتك الطرفية بدلًا من Grand Vault AI",
        "Optional: use your own API key instead of Grand Vault AI":
            "اختياري: استخدم مفتاح API الخاص بك بدلًا من Grand Vault AI",
        "Preferences": "التفضيلات",
        "Haptics": "الاهتزازات",
        "Ticks and thumps while scanning": "نبضات خفيفة أثناء المسح",
        "Daily Bounties reminder": "تذكير المهام اليومية",
        "One evening reminder when new bounties are up":
            "تذكير مسائي واحد عند توفر مهام جديدة",
        "About": "حول التطبيق",
        "Questions or problems? Email squidsaifsupport@gmail.com and mention Grand Vault.":
            "أسئلة أو مشاكل؟ راسل squidsaifsupport@gmail.com واذكر Grand Vault.",
        "Version %@": "الإصدار %@",
        "Your data": "بياناتك",
        "Account": "الحساب",
        "Signed in as %@": "مسجل الدخول باسم %@",
        "%@. Your garage, alias, streak and bounty credit are backed up and restore on a new phone. Scan photos stay on this iPhone.":
            "%@. مرآبك واسمك المستعار وسلسلتك ورصيد مهامك محفوظة احتياطيًا وتُستعاد على هاتف جديد. صور المسح تبقى على هذا الآيفون.",
        "Sign out": "تسجيل الخروج",
        "You are playing as a guest. Scanning works fully without an account — sign in only to back up your garage and restore it on a new phone.":
            "تلعب كضيف. المسح يعمل بالكامل دون حساب — سجّل دخولك فقط لحفظ مرآبك احتياطيًا واستعادته على هاتف جديد.",
        "Continue with Google": "المتابعة مع Google",
        "Create account with email": "إنشاء حساب بالبريد الإلكتروني",
        "Sign in with email": "تسجيل الدخول بالبريد الإلكتروني",
        "Email": "البريد الإلكتروني",
        "Password": "كلمة المرور",
        "Create account": "إنشاء حساب",
        "Already have an account? Sign in": "لديك حساب؟ سجّل الدخول",
        "New here? Create an account": "جديد هنا؟ أنشئ حسابًا",
        "By default, each scan photo is sent to Grand Vault AI to identify the vehicle; it is used for identification only and is not stored. If you add your own OpenAI-compatible API key, the photo goes to your endpoint instead. With no connection, the scanner falls back to an offline body-style estimate.":
            "افتراضيًا، تُرسل كل صورة مسح إلى Grand Vault AI للتعرف على المركبة؛ وتُستخدم للتعرف فقط ولا تُحفظ. إذا أضفت مفتاح API متوافقًا مع OpenAI خاصًا بك، تذهب الصورة إلى نقطتك الطرفية بدلًا من ذلك. ودون اتصال، يرجع الماسح إلى تقدير دون اتصال بحسب شكل الهيكل.",
        "API key": "مفتاح API",
        "Key saved in Keychain — paste to replace":
            "المفتاح محفوظ في Keychain — الصق لاستبداله",
        "Endpoint": "النقطة الطرفية",
        "Model": "النموذج",
        "Your key is stored only in this iPhone's Keychain. It is never included in the app or sent anywhere except the endpoint above. Usage is billed to your own account with that provider.":
            "يُحفظ مفتاحك فقط في Keychain على هذا الآيفون. لا يُضمّن أبدًا في التطبيق ولا يُرسل إلى أي مكان عدا النقطة الطرفية أعلاه. تُحتسب تكلفة الاستخدام على حسابك لدى ذلك المزود.",
        "Saved. Your endpoint will be used for identification.":
            "تم الحفظ. ستُستخدم نقطتك الطرفية للتعرف.",
        "Saved. Grand Vault AI will be used — add a key to use your own endpoint instead.":
            "تم الحفظ. سيُستخدم Grand Vault AI — أضف مفتاحًا لاستخدام نقطتك الطرفية بدلًا من ذلك.",
        "Remove saved key": "إزالة المفتاح المحفوظ",
        "Key removed. Identification is back to Grand Vault AI.":
            "أُزيل المفتاح. عاد التعرف إلى Grand Vault AI.",

        // Account / auth messages
        "Apple sign-in linked": "تسجيل دخول Apple مرتبط",
        "Google sign-in linked": "تسجيل دخول Google مرتبط",
        "Email account linked": "حساب البريد الإلكتروني مرتبط",
        "Signed in": "مسجل الدخول",
        "Signed in with %@": "مسجل الدخول عبر %@",
        "Email or password is incorrect.": "البريد الإلكتروني أو كلمة المرور غير صحيحة.",
        "That email already has an account. Sign in instead.":
            "هذا البريد لديه حساب بالفعل. سجّل الدخول بدلًا من ذلك.",
        "Enter a valid email and a password of at least 8 characters.":
            "أدخل بريدًا إلكترونيًا صالحًا وكلمة مرور من 8 أحرف على الأقل.",
        "Too many attempts. Wait a minute and try again.":
            "محاولات كثيرة جدًا. انتظر دقيقة وحاول مجددًا.",
        "Google sign-in is not set up yet.": "تسجيل الدخول عبر Google غير مهيأ بعد.",
        "Your session expired. Sign in again.": "انتهت جلستك. سجّل الدخول مجددًا.",
        "Sign-in failed. Try again in a moment.": "فشل تسجيل الدخول. حاول مجددًا بعد لحظة.",
        "Could not reach the server. Check your connection.":
            "تعذّر الوصول إلى الخادم. تحقق من اتصالك.",
        "Apple sign-in failed. Try again.": "فشل تسجيل الدخول عبر Apple. حاول مجددًا.",
        "Google sign-in failed. Try again.": "فشل تسجيل الدخول عبر Google. حاول مجددًا.",

        // Monetization messages
        "Remove Ads is not available yet. Try again in a moment.":
            "إزالة الإعلانات غير متاحة بعد. حاول مجددًا بعد لحظة.",
        "Purchase could not be verified.": "تعذّر التحقق من عملية الشراء.",
        "Purchase is pending approval.": "عملية الشراء بانتظار الموافقة.",
        "Purchase failed. You have not been charged.":
            "فشلت عملية الشراء. لم تُخصم منك أي تكلفة.",
        "Purchases restored. Ads are off.": "استُعيدت المشتريات. الإعلانات متوقفة.",
        "No previous purchases found for this Apple Account.":
            "لم يُعثر على مشتريات سابقة لحساب Apple هذا.",
        "Restore failed. Try again in a moment.": "فشلت الاستعادة. حاول مجددًا بعد لحظة.",

        // Identification messages / source notes
        "No vehicle was recognised. Frame the whole vehicle and try again.":
            "لم يتم التعرف على أي مركبة. اجعل المركبة كاملة داخل الإطار وحاول مجددًا.",
        "Offline body-style estimate — connect to identify the exact car, or tap Not this vehicle? to pick it.":
            "تقدير دون اتصال بحسب شكل الهيكل — اتصل للتعرف على السيارة الدقيقة، أو اضغط «ليست هذه المركبة؟» لاختيارها.",
        "Scanner AI endpoint is not a valid URL.":
            "النقطة الطرفية لـ Scanner AI ليست رابطًا صالحًا.",
        "Could not prepare the photo for Scanner AI.":
            "تعذّر تجهيز الصورة لـ Scanner AI.",
        "Scanner AI request failed (HTTP %@). Check the key, endpoint and model in Settings → Scanner AI.":
            "فشل طلب Scanner AI (HTTP %@). تحقق من المفتاح والنقطة الطرفية والنموذج في الإعدادات ← Scanner AI.",
        "Scanner AI returned an unreadable response.": "أعاد Scanner AI ردًا غير قابل للقراءة.",
        "Scanner AI returned invalid JSON.": "أعاد Scanner AI بيانات JSON غير صالحة.",
        "That does not look like a real vehicle. Screens, prints, toys and models do not count — scan a real vehicle in public.":
            "لا يبدو هذا مركبة حقيقية. الشاشات والمطبوعات والألعاب والنماذج لا تُحتسب — امسح مركبة حقيقية في مكان عام.",
        "Scanner AI could not identify this vehicle.":
            "تعذّر على Scanner AI التعرف على هذه المركبة.",
        "Identified by your Scanner AI — tap Not this vehicle? to correct it.":
            "تعرّف عليها Scanner AI الخاص بك — اضغط «ليست هذه المركبة؟» لتصحيحها.",
        "Your Scanner AI failed (%@)": "فشل Scanner AI الخاص بك (%@)",
        "Could not reach Grand Vault AI.": "تعذّر الوصول إلى Grand Vault AI.",
        "Could not prepare the photo for identification.":
            "تعذّر تجهيز الصورة للتعرف.",
        "Grand Vault AI is unreachable.": "تعذّر الوصول إلى Grand Vault AI.",
        "Grand Vault AI returned an unreadable response.":
            "أعاد Grand Vault AI ردًا غير قابل للقراءة.",
        "Grand Vault AI is rate limited right now.":
            "Grand Vault AI مقيّد المعدل حاليًا.",
        "Grand Vault AI request failed (HTTP %@).": "فشل طلب Grand Vault AI (HTTP %@).",
        "Grand Vault AI returned invalid JSON.": "أعاد Grand Vault AI بيانات JSON غير صالحة.",
        "Grand Vault AI could not identify this vehicle.":
            "تعذّر على Grand Vault AI التعرف على هذه المركبة.",
        "Identified by Grand Vault AI — tap Not this vehicle? to correct it.":
            "تعرّف عليها Grand Vault AI — اضغط «ليست هذه المركبة؟» لتصحيحها.",
        "Empty make list.": "قائمة الشركات فارغة.",
        "Car database request failed.": "فشل طلب قاعدة بيانات السيارات.",


        // 1.2: trophy share, first scan, collection, honest leaderboard
        "CAR SCANNER": "ماسح السيارات",
        "Start scanning — no account needed": "ابدأ المسح — دون حساب",
        "Hold the scanner on a real car. We identify the make and model, and it lands in your garage with its value, rarity and every bonus it earns.":
            "وجّه الماسح نحو سيارة حقيقية وثبّته عليها. نتعرّف على الشركة والطراز، وتدخل مرآبك مع قيمتها وندرتها وكل مكافأة تستحقها.",
        "Your first scan": "مسحك الأول",
        "Dismiss guide": "إغلاق الدليل",
        "Point the camera at a real car near you. We identify the make and model and add its value to your garage.":
            "وجّه الكاميرا نحو سيارة حقيقية قريبة منك. نتعرّف على الشركة والطراز ونضيف قيمتها إلى مرآبك.",
        "Frame the whole car, side or three-quarter view, inside the brackets.":
            "اجعل السيارة كاملة داخل الإطار، من الجانب أو بزاوية ثلاثية.",
        "Good light helps: avoid glare, deep shadow and shooting into the sun.":
            "الإضاءة الجيدة تساعد: تجنّب الوهج والظل العميق والتصوير عكس الشمس.",
        "Press and hold the mint scan button for 1 second to lock.":
            "اضغط مطولًا على زر المسح الأخضر لمدة ثانية واحدة للتثبيت.",
        "Share trophy card": "مشاركة بطاقة الكأس",
        "Your scan photo, value and garage total — ready to post anywhere.":
            "صورة مسحك وقيمتها وإجمالي مرآبك — جاهزة للنشر في أي مكان.",
        "My garage": "مرآبي",
        "World First — first to claim this car": "الأول عالميًا — أول من طالب بهذه السيارة",
        "Scanned with Grand Vault: Car Scanner · AI value estimate":
            "مُسحت بواسطة Grand Vault: ماسح السيارات · تقدير قيمة بالذكاء الاصطناعي",
        "I scanned a %@ worth %@ with Grand Vault: Car Scanner. My garage is worth %@.":
            "مسحت %@ قيمتها %@ بواسطة Grand Vault: ماسح السيارات. قيمة مرآبي %@.",
        "Identify and collect real cars with Grand Vault: Car Scanner. My garage is worth %@.":
            "تعرّف على السيارات الحقيقية واجمعها مع Grand Vault: ماسح السيارات. قيمة مرآبي %@.",
        "Bounties %@/3": "المهام %@/3",
        "Collection": "المجموعة",
        "%@ scans · %@ models": "%@ مسحات · %@ طرازات",
        "Vice Vehicles catalog": "كتالوج مركبات Vice",
        "%@/%@ found": "وُجد %@/%@",
        "%@ World First claim(s) held": "لديك %@ مطالبة «الأول عالميًا»",
        "Your garage is empty": "مرآبك فارغ",
        "Scan a real car with your camera and it lands here with its photo, value and rarity. No account needed.":
            "امسح سيارة حقيقية بكاميرتك وستصل إلى هنا مع صورتها وقيمتها وندرتها. دون حاجة إلى حساب.",
        "Your garage": "مرآبك",
        "Models": "الطرازات",
        "You hold %@ World First claim(s)": "لديك %@ مطالبة «الأول عالميًا»",
        "No World First claims yet": "لا مطالبات «الأول عالميًا» بعد",
        "Be the first driver anywhere to scan a make and model and you claim it for +50% value. Claims are checked by our service when you scan — scan a car nobody has claimed to take yours.":
            "كن أول سائق في أي مكان يمسح شركة وطرازًا وطالب بهما مقابل +50% قيمة. تتحقق خدمتنا من المطالبات عند المسح — امسح سيارة لم يطالب بها أحد لتأخذ مطالبتك.",
        "Be the first on the board": "كن الأول على اللوحة",
        "Your garage is empty, so there is nothing to rank yet. Scan your first real car — its value starts your garage, and if nobody has claimed that make and model, the World First is yours.":
            "مرآبك فارغ، لذا لا شيء لترتيبه بعد. امسح أول سيارة حقيقية — قيمتها تبدأ مرآبك، وإذا لم يطالب أحد بتلك الشركة والطراز، فالأول عالميًا لك.",
        "Live rankings are not here yet, so there are no rival drivers and no rank to show — we will not invent them. Everything above is your real garage. When rankings launch, your garage value is what will place you.":
            "الترتيب المباشر غير متاح بعد، لذا لا يوجد سائقون منافسون ولا ترتيب لعرضه — لن نخترعهم. كل ما في الأعلى هو مرآبك الحقيقي. وعند إطلاق الترتيب، قيمة مرآبك هي ما سيحدد مكانك.",
        "%@ of 3 complete today": "أُنجز %@ من 3 اليوم",
        "Earned today": "المكتسب اليوم",
        "%@ still to earn today": "%@ ما زالت للكسب اليوم",
        "All of today's credit earned": "اكتُسب كل رصيد اليوم",
        "Bounty credit earned so far: +%@": "رصيد المهام المكتسب حتى الآن: +%@",
        "Complete": "مكتملة",
        "Complete · +%@ credited to your garage": "مكتملة · أُضيف +%@ إلى مرآبك",
        "%@ of %@ · scan to earn +%@": "%@ من %@ · امسح لتكسب +%@",
        "credit": "رصيد",
        "Only real camera scans today count. Credit is added once per bounty per day, stays in your garage total, and never expires.":
            "تُحتسب مسحات الكاميرا الحقيقية اليوم فقط. يُضاف الرصيد مرة واحدة لكل مهمة في اليوم، ويبقى ضمن إجمالي مرآبك، ولا تنتهي صلاحيته أبدًا.",
        "New bounties in %@h %@m, at midnight local time.":
            "مهام جديدة بعد %@ ساعة و%@ دقيقة، عند منتصف الليل بالتوقيت المحلي.",
        "New bounties in %@m, at midnight local time.":
            "مهام جديدة بعد %@ دقيقة، عند منتصف الليل بالتوقيت المحلي.",
        "Share your trophy": "شارك كأسك",
        "After a scan, tap Share trophy card to post your scan photo, value and rarity. Live rankings are not here yet, so the leaderboard shows only your real garage — no invented rivals. World First claims are checked by our service when you scan.":
            "بعد المسح، اضغط «مشاركة بطاقة الكأس» لنشر صورة مسحك وقيمتها وندرتها. الترتيب المباشر غير متاح بعد، لذا تعرض لوحة الصدارة مرآبك الحقيقي فقط — دون منافسين مخترعين. تتحقق خدمتنا من مطالبات «الأول عالميًا» عند المسح.",
        "Every scan is a real vehicle in front of your camera — there is no photo-library or demo scanning, and your garage starts honestly empty until your first real scan.":
            "كل مسح هو مركبة حقيقية أمام كاميرتك — لا يوجد مسح من مكتبة الصور أو مسح تجريبي، ويبدأ مرآبك فارغًا بصدق حتى أول مسح حقيقي.",

        // Categories (stored English, displayed translated)
        "Coupes": "كوبيه",
        "Muscle": "عضلات",
        "Sports": "رياضية",
        "Super": "خارقة",
        "SUVs": "SUV",
        "Sedans": "سيدان",
        "Compacts": "مدمجة",
        "Motorcycles": "دراجات نارية",
        "Off-Road": "طرق وعرة",
        "Vans": "فانات",
        "Utility": "بيك أب / نفعية",
        "Emergency": "طوارئ",
        "Service": "خدمة",
        "Industrial": "صناعية",
        "Other": "أخرى",

        // Offline estimate names (stored as model, displayed translated)
        "Coupe (estimate)": "كوبيه (تقدير)",
        "Muscle car (estimate)": "سيارة عضلات (تقدير)",
        "Sports car (estimate)": "سيارة رياضية (تقدير)",
        "Supercar (estimate)": "سيارة خارقة (تقدير)",
        "SUV (estimate)": "SUV (تقدير)",
        "Sedan (estimate)": "سيدان (تقدير)",
        "Compact car (estimate)": "سيارة مدمجة (تقدير)",
        "Motorcycle (estimate)": "دراجة نارية (تقدير)",
        "Off-road vehicle (estimate)": "مركبة طرق وعرة (تقدير)",
        "Van (estimate)": "فان (تقدير)",
        "Pickup / utility vehicle (estimate)": "بيك أب / مركبة نفعية (تقدير)",
        "Emergency vehicle (estimate)": "مركبة طوارئ (تقدير)",
        "Service vehicle (estimate)": "مركبة خدمة (تقدير)",
        "Industrial vehicle (estimate)": "مركبة صناعية (تقدير)",
        "Vehicle (estimate)": "مركبة (تقدير)",

        // Colours (AI/offline names; unknown colours pass through)
        "Unknown": "غير معروف",
        "Black": "أسود",
        "White": "أبيض",
        "Grey": "رمادي",
        "Gray": "رمادي",
        "Silver": "فضي",
        "Red": "أحمر",
        "Orange": "برتقالي",
        "Green": "أخضر",
        "Blue": "أزرق",
        "Yellow": "أصفر",
        "Brown": "بني",
        "Gold": "ذهبي",
        "Beige": "بيج",
        "Purple": "بنفسجي",
        "Pink": "وردي",
        // Couch challenge / Pro / honest stats
        "Guess today's real car from its shape. Practice points only.": "خمّن سيارة اليوم الحقيقية من شكلها. نقاط تدريب فقط.",
        "Low sports car": "سيارة رياضية منخفضة",
        "2-door coupe": "كوبيه بابين",
        "Long-hood muscle": "عضلات بغطاء طويل",
        "4-door sedan": "سيدان 4 أبواب",
        "Hatchback": "هاتشباك",
        "Tall SUV": "SUV مرتفعة",
        "Boxy 4x4": "دفع رباعي صندوقي",
        "One-box van": "فان صندوق واحد",
        "Pickup truck": "بيك أب",
        "Patrol SUV": "SUV دورية",
        "Box truck": "شاحنة صندوق",
        "Motorcycle": "دراجة نارية",
        "Work machine": "آلة عمل",
        "Aircraft": "طائرة",
        "American": "أمريكية",
        "German": "ألمانية",
        "Japanese": "يابانية",
        "Korean": "كورية",
        "Italian": "إيطالية",
        "British": "بريطانية",
        "French": "فرنسية",
        "Swedish": "سويدية",
        "Global": "عالمية",
        "Correct — it was the %@. +100 couch points. New car tomorrow.": "صحيح — كانت %@. ‎+100 نقطة أريكة. سيارة جديدة غدًا.",
        "It was the %@. New car tomorrow — scan a real one to grow your garage.": "كانت %@. سيارة جديدة غدًا — امسح سيارة حقيقية لتكبير مرآبك.",
        "Real garage only · couch points never counted": "المرآب الحقيقي فقط · نقاط الأريكة لا تُحسب أبدًا",
        "First to scan a make and model claims it for +50% value.": "أول من يمسح شركة وطرازًا يطالب به بقيمة ‎+50%.",
        "Scan your first real car to start your garage.": "امسح أول سيارة حقيقية لبدء مرآبك.",
        "Live rankings coming soon — no fake rivals, ever.": "التصنيفات الحية قريبًا — لا منافسين وهميين أبدًا.",
        "Compare garages with a friend": "قارن المرائب مع صديق",
        "Daily couch challenge": "تحدي الأريكة اليومي",
        "Guess today's real car from its photo. Practice points only.": "خمّن سيارة اليوم الحقيقية من صورتها. نقاط تدريبية فقط.",
        "Photo: %@ · Wikimedia Commons": "الصورة: %@ · ويكيميديا كومنز",
        "%@ pts": "%@ نقطة",
        "No camera needed. Guess today's car from the silhouette and clues — practice points only, they never add garage value.":
            "بدون كاميرا. خمّن سيارة اليوم من الشكل والتلميحات — نقاط تدريب فقط، لا تضيف أبدًا إلى قيمة المرآب.",
        "%@ seats": "%@ مقاعد",
        "%@ hp": "%@ حصان",
        "Under $30K": "أقل من $30K",
        "$120K+": "$120K+",
        "Correct — it was the %@ (%@). +100 couch points. New car tomorrow.":
            "صحيح — كانت %@ (%@). ‎+100 نقطة أريكة. سيارة جديدة غدًا.",
        "It was the %@ (%@). New car tomorrow — scan a real one to grow your garage.":
            "كانت %@ (%@). سيارة جديدة غدًا — امسح سيارة حقيقية لتكبير مرآبك.",
        "Couch record: %@/%@ correct": "سجل الأريكة: %@/%@ صحيح",
        "I %@ today's Grand Vault couch challenge. What car is this? Scan real cars and build your garage.":
            "لقد %@ تحدي أريكة Grand Vault اليوم. ما هذه السيارة؟ امسح سيارات حقيقية وابنِ مرآبك.",
        "solved": "حللت",
        "played": "لعبت",
        "Vehicles scanned": "المركبات الممسوحة",
        "Best scan": "أفضل مسح",
        "Vice Vehicles found": "مركبات Vice المكتشفة",
        "Every number here is your real garage. Couch-challenge points are practice only and are never counted.":
            "كل رقم هنا هو مرآبك الحقيقي. نقاط تحدي الأريكة للتدريب فقط ولا تُحسب أبدًا.",
        "Vice vehicle +25%": "مركبة Vice ‎+25%",
        "%@-day streak": "سلسلة %@ أيام",
        "Real camera scan": "مسح كاميرا حقيقي",
        "What car is this? Scanned with Grand Vault: Car Scanner · AI value estimate":
            "ما هذه السيارة؟ مُسحت بـ Grand Vault: ماسح السيارات · تقدير قيمة بالذكاء الاصطناعي",
        "Grand Vault Pro is coming soon — it is not for sale yet.":
            "Grand Vault Pro قادم قريبًا — غير معروض للبيع بعد.",
        "Welcome to Grand Vault Pro. Ads are off.": "مرحبًا بك في Grand Vault Pro. الإعلانات متوقفة.",
        "Pro is active. Ads are off — thanks for supporting Grand Vault.":
            "Pro مفعّل. الإعلانات متوقفة — شكرًا لدعمك Grand Vault.",
        "No ads, couch-challenge history and stats, and collection themes. Scanning stays free for everyone — Pro never sells garage value or scan power.":
            "بدون إعلانات، مع سجل وإحصاءات تحدي الأريكة وسمات المجموعة. المسح يبقى مجانيًا للجميع — Pro لا يبيع أبدًا قيمة مرآب أو قوة مسح.",
        "Monthly": "شهري",
        "Yearly": "سنوي",
        "per month": "شهريًا",
        "per year · best value": "سنويًا · أفضل قيمة",
        "Start Grand Vault Pro": "ابدأ Grand Vault Pro",
        "Coming soon — not for sale yet": "قادم قريبًا — غير معروض للبيع بعد",
        "Cancel anytime in your Apple Account subscriptions. Remove Ads owners keep ads off forever either way.":
            "ألغِ في أي وقت من اشتراكات حساب Apple. مالكو إزالة الإعلانات تبقى إعلاناتهم متوقفة للأبد في كل الأحوال.",
        "Grand Vault is free with a small banner on Garage and Leaderboard and an occasional ad after scans. Remove them forever with one purchase.":
            "Grand Vault مجاني مع شريط صغير في المرآب ولوحة الصدارة وإعلان أحيانًا بعد المسح. أزلها للأبد بشراء واحد.",
    ]
}

/// Shorthand used across views and message-producing code.
func tr(_ en: String) -> String { L10n.tr(en) }
func trf(_ en: String, _ args: String...) -> String {
    // Variadic forwarding needs the array form below.
    L10n.trf(en, args)
}

extension L10n {
    static func trf(_ en: String, _ args: [String]) -> String {
        var result = tr(en)
        for arg in args {
            if let range = result.range(of: "%@") {
                result.replaceSubrange(range, with: arg)
            }
        }
        return result
    }
}
