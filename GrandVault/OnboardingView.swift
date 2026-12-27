import SwiftUI
import AuthenticationServices

/// Landing: full-bleed hero photo with the logo over it, heavy
/// headline, mint sign-in, bonus chips previewing the mechanics.
struct LandingView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSignIn = false
    @State private var showHelp = false

    var body: some View {
        // No .ignoresSafeArea() on the GeometryReader (zeroes the
        // insets, logo lands on the status bar); offset instead.
        GeometryReader { geo in
            let fullHeight = geo.size.height + geo.safeAreaInsets.top
                + geo.safeAreaInsets.bottom
            ZStack(alignment: .top) {
                Theme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        Image("HeroSports")
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: fullHeight * 0.52)
                            .clipped()
                        LinearGradient(
                            colors: [Color.black.opacity(0.55), .clear, Theme.bg],
                            startPoint: .top, endPoint: .bottom)
                        LogoView()
                            .padding(.horizontal, Theme.pagePadding)
                            .padding(.top, geo.safeAreaInsets.top + 14)
                    }
                    .frame(height: fullHeight * 0.52)

                    VStack(alignment: .leading, spacing: 14) {
                        Text(tr("Scan a car. Know what it is, and what it is worth."))
                            .font(Theme.display(31, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(tr("Hold the scanner on a real car. We identify the make and model, and it lands in your garage with its value, rarity and every bonus it earns."))
                            .font(Theme.font(15))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            chip(icon: "trophy.fill", text: tr("World First +50%"), color: Theme.gold)
                            chip(icon: "flame.fill", text: tr("Streaks"), color: Theme.flame)
                        }
                        HStack(spacing: 8) {
                            chip(icon: "target", text: tr("Daily Bounties"), color: Theme.cyan)
                            chip(icon: "gamecontroller.fill", text: tr("Vice bonus +25%"), color: Theme.pink)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 6)

                    Spacer(minLength: 18)

                    VStack(spacing: 10) {
                        // Guest first: the fastest path to a first
                        // real scan. An account only backs up the
                        // garage and can be added later in Settings.
                        PrimaryButton(title: tr("Start scanning — no account needed")) {
                            store.signIn(provider: .guest)
                        }
                        SecondaryButton(title: tr("Sign in")) { showSignIn = true }
                        Button(tr("How it works")) { showHelp = true }
                            .font(Theme.font(15, .bold))
                            .foregroundStyle(Theme.cyan)
                            .frame(height: 44)
                            .buttonStyle(PressButtonStyle())
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, max(geo.safeAreaInsets.bottom, 16))
                }
            }
            .frame(width: geo.size.width, height: fullHeight)
            .offset(y: -geo.safeAreaInsets.top)
        }
        .sheet(isPresented: $showSignIn) {
            SignInSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showHelp) {
            HelpSheet()
                .presentationDragIndicator(.hidden)
        }
    }

    private func chip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(color)
            Text(text)
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 1))
    }
}

/// Sign-in dialog: Apple / Google / email account, or guest.
/// Guest play is full play; an account only backs up the garage.
struct SignInSheet: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var auth: AuthManager
    @Environment(\.dismiss) var dismiss
    @State private var legal: LegalDoc?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        LogoView(compact: true)
                        Spacer()
                        CloseButton { dismiss() }
                    }
                    Text(tr("Open your garage"))
                        .font(Theme.display(24, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    AccountSection()

                    SecondaryButton(title: tr("Continue as guest")) {
                        store.signIn(provider: .guest)
                        dismiss()
                    }
                    Text(tr("Guest garages live on this iPhone. Sign in any time in Settings to back yours up."))
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 24) {
                        Button(tr("Privacy policy")) { legal = .privacy }
                        Button(tr("Terms of service")) { legal = .terms }
                    }
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.cyan)
                    .padding(.top, 4)
                }
                .padding(Theme.pagePadding)
                .padding(.bottom, 24)
            }
        }
        .onChange(of: auth.user) { _, user in
            guard let user else { return }
            let provider: SignInProvider = user.providers.contains("apple") ? .apple
                : user.providers.contains("google") ? .google : .email
            store.signIn(provider: provider)
            dismiss()
        }
        .sheet(item: $legal) { doc in
            LegalSheet(doc: doc)
        }
    }
}

enum LegalDoc: String, Identifiable {
    case privacy, terms
    var id: String { rawValue }
    var title: String { self == .privacy ? tr("Privacy policy") : tr("Terms of service") }
}

struct LegalSheet: View {
    let doc: LegalDoc
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: doc.title) { dismiss() }
                ScrollView {
                    Text(doc == .privacy ? Self.privacyText : Self.termsText)
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 32)
                }
            }
        }
    }

    static var privacyText: String {
        L10n.lang == .ar ? privacyTextAR : privacyTextEN
    }
    static var termsText: String {
        L10n.lang == .ar ? termsTextAR : termsTextEN
    }

    static let privacyTextEN = """
    Grand Vault is a car scanner for real vehicles. This policy explains what the app stores and what it sends.

    What stays on your iPhone
    • Your garage: the vehicles you scan, their estimated values and scan dates.
    • Your scan photos. They are stored privately in the app on your device.
    • Your driver alias (for example Driver-1a2b3c4d5) and referral code.
    • Your scan streak, Daily Bounties progress and bounty credit, and a random per-install device identifier used only for World First claims (below).
    • If you add a Scanner AI key, it is stored in the iOS Keychain on your device only. It is never written into the app, a backup file we control, or any server of ours.

    What is sent, and when
    • By default, the photo you scan is sent to Grand Vault AI (grand-vault-api.abdulrahman-apps.workers.dev), our identification service running a Workers AI vision model, so it can identify the vehicle. The photo is sent for identification only, is processed to produce the result, and is not stored on the server. No alias, account, or location is sent with it.
    • If you add your own Scanner AI key in Settings → Scanner AI, the photo is sent to the endpoint you configured instead of Grand Vault AI. That service's own privacy policy applies to that request. Remove the key at any time to go back to Grand Vault AI.
    • With no connection, identification falls back to an offline body-style estimate that runs entirely on your iPhone and sends nothing anywhere.
    • World First: after a real named vehicle is identified, the app sends its make and model plus the random per-install device identifier to Grand Vault AI (the /claim endpoint) to check whether that vehicle has been claimed before. No photo, alias or location is sent with the claim. Correcting a vehicle to a different make/model sends a new claim the same way.
    • The "Not this vehicle?" correction picker downloads make and model names from the free US NHTSA car database (vpic.nhtsa.dot.gov). No photo or personal data is sent there.
    • Accounts are optional. If you sign in with Apple, Google, or email, Grand Vault stores your account identifier (and email address for email/Google sign-in, or the name/email Apple shares if you choose to share them), a hashed password for email accounts (never the password itself), and a backup of your garage: alias, scanned vehicle records (make, model, values, bonuses, scan dates — not scan photos), streak and bounty credit. The backup restores your garage on a new phone. Delete the account any time in Settings → Delete account, which removes the account and backup from the server.
    • Ads: Grand Vault shows ads through Appodeal (banner on Garage and Leaderboard, an occasional ad after scans) unless you buy Remove Ads. Ad partners may collect device identifiers and ad interaction data to show and measure ads; iOS asks for tracking permission first, and declining still lets you play. No scan photos, garage data or account details are shared with ad partners.

    What we do not do
    • No selling of data. No location is collected; Grand Vault does not ask for your location.
    • No account is required: you can continue as a guest and scan fully.

    Deleting your data
    Delete any scan from its vehicle page, delete local data in Settings, or delete the app to remove your garage, photos, alias and stored key from the device. Signed-in drivers can also delete the account and its server backup in Settings.

    Contact
    Questions about privacy: email squidsaifsupport@gmail.com and mention Grand Vault.
    """

    static let termsTextEN = """
    By using Grand Vault you agree to these terms.

    The scanner
    Grand Vault identifies real vehicles from your camera and estimates their value. Estimates are for entertainment and comparison only; they are not valuations, offers, or financial advice, and they may be wrong. Use the correction option when an identification is wrong.

    Fair play
    • Scan only real vehicles in public places. Photos of screens, prints, toys, scale models, drawings or video games do not count.
    • The same vehicle can be added once per 90 seconds.
    • Do not scan vehicles in a way that endangers you or others, trespasses, or breaks local law. Never use the scanner while driving.
    • Do not attempt to manipulate garage values or the leaderboard.

    Your garage and alias
    Your alias is generated for you and can be edited in Settings. Guest garages live on the device; deleting the app deletes the garage. Signed-in garages are backed up to your account (vehicle records, not scan photos) and restore on a new phone.

    Sharing
    Sharing Grand Vault shares text about your garage, or a trophy card image with your scan photo, vehicle value, rarity and garage total when you choose to share one. There is no referral credit program.

    Bonuses, streaks and bounties
    Garage values include bonus rows where earned: World First (+50% of base value when our service says a make/model was claimed for the first time), Vice bonus (+25%), rarity bonuses, streak bonuses for scanning on consecutive days, and Daily Bounty credit. These are game figures with no cash value; World First is decided by our service and may be unavailable when it cannot be reached, in which case no World First bonus is added.

    Identification
    Scan photos are sent to Grand Vault AI for identification by default, as described in the privacy policy. If you add your own API key in Settings → Scanner AI, photos go to your endpoint instead and you are responsible for that account, its costs and its terms. Make and model names in the correction picker come from the free US NHTSA car database; it covers US-market vehicles broadly, not literally every car, and identification itself is done by a vision model, so results can be wrong.

    Availability
    Features such as live leaderboard rankings (not available yet — the leaderboard shows only your own garage), accounts and ads may change or be unavailable. Remove Ads is a one-time purchase that removes banner and interstitial ads; it can be restored in Settings. The app is provided as-is without warranties of any kind.

    Contact
    Questions: email squidsaifsupport@gmail.com and mention Grand Vault.
    """

    static let privacyTextAR = """
    Grand Vault ماسح شوارع للمركبات الحقيقية. توضح هذه السياسة ما يخزّنه التطبيق وما يرسله.

    ما يبقى على آيفونك
    • مرآبك: المركبات التي تمسحها وقيمها التقديرية وتواريخ مسحها.
    • صور المسح الخاصة بك. تُحفظ بشكل خاص داخل التطبيق على جهازك.
    • اسمك المستعار كسائق (مثل Driver-1a2b3c4d5) ورمز الإحالة.
    • سلسلة أيام المسح، وتقدم المهام اليومية ورصيد المهام، ومعرّف جهاز عشوائي لكل تثبيت يُستخدم فقط لمطالبات «الأول عالميًا» (أدناه).
    • إذا أضفت مفتاح Scanner AI، يُحفظ في Keychain على جهازك فقط. لا يُكتب أبدًا داخل التطبيق أو في ملف نسخ احتياطي نتحكم فيه أو على أي خادم لنا.

    ما يُرسل، ومتى
    • افتراضيًا، تُرسل الصورة التي تمسحها إلى Grand Vault AI ‏(grand-vault-api.abdulrahman-apps.workers.dev)، وهي خدمة التعرف لدينا التي تعمل بنموذج رؤية Workers AI، ليتعرف على المركبة. تُرسل الصورة للتعرف فقط، وتُعالج لإنتاج النتيجة، ولا تُحفظ على الخادم. لا يُرسل معها اسم مستعار أو حساب أو موقع.
    • إذا أضفت مفتاح Scanner AI الخاص بك في الإعدادات ← Scanner AI، تُرسل الصورة إلى النقطة الطرفية التي هيّأتها بدلًا من Grand Vault AI. وتنطبق سياسة خصوصية تلك الخدمة على ذلك الطلب. أزل المفتاح في أي وقت للعودة إلى Grand Vault AI.
    • دون اتصال، يرجع التعرف إلى تقدير دون اتصال بحسب شكل الهيكل يعمل بالكامل على آيفونك ولا يرسل شيئًا إلى أي مكان.
    • الأول عالميًا: بعد التعرف على مركبة حقيقية مسماة، يرسل التطبيق شركتها وطرازها مع معرّف الجهاز العشوائي لكل تثبيت إلى Grand Vault AI ‏(نقطة /claim) للتحقق مما إذا كانت تلك المركبة قد طُولب بها من قبل. لا تُرسل صورة أو اسم مستعار أو موقع مع المطالبة. وتصحيح مركبة إلى شركة/طراز مختلف يرسل مطالبة جديدة بالطريقة نفسها.
    • منتقي التصحيح «ليست هذه المركبة؟» ينزّل أسماء الشركات والطرازات من قاعدة بيانات السيارات الأمريكية المجانية NHTSA ‏(vpic.nhtsa.dot.gov). لا تُرسل صورة أو بيانات شخصية إلى هناك.
    • الحسابات اختيارية. إذا سجلت دخولك عبر Apple أو Google أو البريد الإلكتروني، يخزّن Grand Vault معرّف حسابك (والبريد الإلكتروني لتسجيل الدخول بالبريد/Google، أو الاسم/البريد الذي تشاركه Apple إذا اخترت مشاركتهما)، وكلمة مرور مجزّأة لحسابات البريد (أبدًا كلمة المرور نفسها)، ونسخة احتياطية من مرآبك: الاسم المستعار وسجلات المركبات الممسوحة (الشركة والطراز والقيم والمكافآت وتواريخ المسح — لا صور المسح) والسلسلة ورصيد المهام. تستعيد النسخة الاحتياطية مرآبك على هاتف جديد. احذف الحساب في أي وقت من الإعدادات ← حذف الحساب، ما يزيل الحساب والنسخة الاحتياطية من الخادم.
    • الإعلانات: يعرض Grand Vault إعلانات عبر Appodeal (شريط في المرآب ولوحة الصدارة، وإعلان أحيانًا بعد المسح) ما لم تشترِ إزالة الإعلانات. قد يجمع شركاء الإعلانات معرّفات الجهاز وبيانات التفاعل مع الإعلانات لعرض الإعلانات وقياسها؛ ويطلب iOS إذن التتبع أولًا، والرفض لا يمنعك من اللعب. لا تُشارك صور المسح أو بيانات المرآب أو تفاصيل الحساب مع شركاء الإعلانات.

    ما لا نفعله
    • لا بيع للبيانات. لا يُجمع أي موقع؛ Grand Vault لا يطلب موقعك.
    • لا حاجة إلى حساب: يمكنك المتابعة كضيف والمسح بالكامل.

    حذف بياناتك
    احذف أي مسح من صفحة مركبته، أو احذف البيانات المحلية من الإعدادات، أو احذف التطبيق لإزالة مرآبك وصورك واسمك المستعار والمفتاح المحفوظ من الجهاز. ويمكن للسائقين المسجلين أيضًا حذف الحساب ونسخته الاحتياطية على الخادم من الإعدادات.

    التواصل
    أسئلة حول الخصوصية: راسل squidsaifsupport@gmail.com واذكر Grand Vault.
    """

    static let termsTextAR = """
    باستخدامك Grand Vault فأنت توافق على هذه الشروط.

    الماسح
    يتعرف Grand Vault على المركبات الحقيقية من كاميرتك ويقدّر قيمتها. التقديرات للترفيه والمقارنة فقط؛ ليست تقييمات أو عروضًا أو نصائح مالية، وقد تكون خاطئة. استخدم خيار التصحيح عندما يكون التعرف خاطئًا.

    اللعب العادل
    • امسح المركبات الحقيقية في الأماكن العامة فقط. صور الشاشات والمطبوعات والألعاب والنماذج المصغرة والرسومات وألعاب الفيديو لا تُحتسب.
    • يمكن إضافة المركبة نفسها مرة واحدة كل 90 ثانية.
    • لا تمسح المركبات بطريقة تعرّضك أو تعرّض غيرك للخطر، أو تتعدى على ممتلكات الغير، أو تخالف القانون المحلي. لا تستخدم الماسح أبدًا أثناء القيادة.
    • لا تحاول التلاعب بقيم المرآب أو لوحة الصدارة.

    مرآبك واسمك المستعار
    يُنشأ اسمك المستعار لك ويمكن تعديله في الإعدادات. مرآب الضيف يعيش على الجهاز؛ حذف التطبيق يحذف المرآب. مرآب المسجلين يُحفظ احتياطيًا في حسابك (سجلات المركبات، لا صور المسح) ويُستعاد على هاتف جديد.

    المشاركة
    مشاركة Grand Vault تشارك نصًا عن مرآبك، أو صورة بطاقة كأس فيها صورة مسحك وقيمة المركبة وندرتها وإجمالي مرآبك عندما تختار مشاركتها. لا يوجد برنامج رصيد إحالة.

    المكافآت والسلاسل والمهام
    تشمل قيم المرآب صفوف مكافآت عند استحقاقها: الأول عالميًا (+50% من القيمة الأساسية عندما تقول خدمتنا إن شركة/طرازًا طُولب به لأول مرة)، ومكافأة Vice ‏(+25%)، ومكافآت الندرة، ومكافآت السلسلة للمسح في أيام متتالية، ورصيد المهام اليومية. هذه أرقام لعب بلا قيمة نقدية؛ يقرر خدمتنا «الأول عالميًا» وقد لا يكون متاحًا عندما يتعذر الوصول إليها، وحينها لا تُضاف مكافأة الأول عالميًا.

    التعرف
    تُرسل صور المسح إلى Grand Vault AI للتعرف افتراضيًا، كما هو موضح في سياسة الخصوصية. إذا أضفت مفتاح API الخاص بك في الإعدادات ← Scanner AI، تذهب الصور إلى نقطتك الطرفية بدلًا من ذلك وتكون مسؤولًا عن ذلك الحساب وتكاليفه وشروطه. أسماء الشركات والطرازات في منتقي التصحيح تأتي من قاعدة بيانات السيارات الأمريكية المجانية NHTSA؛ تغطي مركبات السوق الأمريكية على نطاق واسع، لا كل سيارة حرفيًا، والتعرف نفسه يتم بنموذج رؤية، لذا قد تكون النتائج خاطئة.

    التوفر
    قد تتغير ميزات مثل ترتيب لوحة الصدارة المباشر (غير متاح بعد — تعرض لوحة الصدارة مرآبك فقط) والحسابات والإعلانات أو لا تكون متاحة. إزالة الإعلانات عملية شراء لمرة واحدة تزيل الشريط والإعلانات البينية؛ ويمكن استعادتها من الإعدادات. يُقدَّم التطبيق كما هو دون أي ضمانات من أي نوع.

    التواصل
    أسئلة: راسل squidsaifsupport@gmail.com واذكر Grand Vault.
    """
}
