import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en", turkish = "tr", chineseSimplified = "zh-Hans", spanish = "es",
         hindi = "hi", arabic = "ar", french = "fr"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .english: return "English"
        case .turkish: return "Türkçe"
        case .chineseSimplified: return "简体中文"
        case .spanish: return "Español"
        case .hindi: return "हिन्दी"
        case .arabic: return "العربية"
        case .french: return "Français"
        }
    }

    public var isRightToLeft: Bool { self == .arabic }

    /// `stored` if it is a valid rawValue; otherwise the first supported language in `preferred`; otherwise .english.
    public static func resolve(stored: String?, preferred: [String]) -> AppLanguage {
        if let stored, let language = AppLanguage(rawValue: stored) { return language }
        for tag in preferred {
            if tag.hasPrefix("zh") { return .chineseSimplified }
            let code = tag.split(separator: "-").first.map(String.init) ?? tag
            if let language = AppLanguage(rawValue: code) { return language }
        }
        return .english
    }
}

public enum L10nKey: String, CaseIterable, Sendable {
    case title, muteAll, settings, systemVolume, sectionPlaying, sectionRecent, sectionAdjusted, emptyState,
         permissionHint, openSettings, launchAtLogin, quit, mute, unmute, language, systemLanguage,
         systemSounds, secondsAgo, minutesAgo, percent
}

public struct Strings: Equatable, Sendable {
    public let language: AppLanguage

    public init(_ language: AppLanguage) { self.language = language }

    public func text(_ key: L10nKey) -> String {
        Self.table[language]?[key] ?? Self.table[.english]![key]!
    }

    public func timeAgo(from stoppedAt: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(stoppedAt)))
        return seconds < 60
            ? String(format: text(.secondsAgo), seconds)
            : String(format: text(.minutesAgo), seconds / 60)
    }

    public func percent(_ volume: Double) -> String {
        String(format: text(.percent), Int((volume * 100).rounded()))
    }

    private static let table: [AppLanguage: [L10nKey: String]] = [
        .english: [
            .title: "Sounds",
            .muteAll: "Mute all",
            .settings: "Settings",
            .systemVolume: "System volume",
            .sectionPlaying: "Playing now",
            .sectionRecent: "Recent",
            .sectionAdjusted: "Adjusted",
            .emptyState: "No app is playing sound right now",
            .permissionHint: "If an adjusted app has gone silent, the System Audio Recording permission is needed.",
            .openSettings: "Open Settings",
            .launchAtLogin: "Launch at login",
            .quit: "Quit",
            .mute: "Mute",
            .unmute: "Unmute",
            .language: "Language",
            .systemLanguage: "System language",
            .systemSounds: "System sounds",
            .secondsAgo: "%ds ago",
            .minutesAgo: "%d min ago",
            .percent: "%d%%",
        ],
        .turkish: [
            .title: "Sesler",
            .muteAll: "Hepsini sustur",
            .settings: "Ayarlar",
            .systemVolume: "Sistem sesi",
            .sectionPlaying: "Şu an çalıyor",
            .sectionRecent: "Az önce",
            .sectionAdjusted: "Ayarlı",
            .emptyState: "Şu an ses çıkaran uygulama yok",
            .permissionHint: "Kısılan uygulamadan ses gelmiyorsa Sistem Ses Kaydı izni gerekir.",
            .openSettings: "Ayarları aç",
            .launchAtLogin: "Açılışta başlat",
            .quit: "Çıkış",
            .mute: "Sustur",
            .unmute: "Sesi aç",
            .language: "Dil",
            .systemLanguage: "Sistem dili",
            .systemSounds: "Sistem sesleri",
            .secondsAgo: "%d sn önce",
            .minutesAgo: "%d dk önce",
            .percent: "%%%d",
        ],
        .chineseSimplified: [
            .title: "声音",
            .muteAll: "全部静音",
            .settings: "设置",
            .systemVolume: "系统音量",
            .sectionPlaying: "正在播放",
            .sectionRecent: "最近",
            .sectionAdjusted: "已调整",
            .emptyState: "当前没有应用在播放声音",
            .permissionHint: "如果调整过的应用没有声音，需要授予系统音频录制权限。",
            .openSettings: "打开设置",
            .launchAtLogin: "登录时启动",
            .quit: "退出",
            .mute: "静音",
            .unmute: "取消静音",
            .language: "语言",
            .systemLanguage: "系统语言",
            .systemSounds: "系统声音",
            .secondsAgo: "%d 秒前",
            .minutesAgo: "%d 分钟前",
            .percent: "%d%%",
        ],
        .spanish: [
            .title: "Sonidos",
            .muteAll: "Silenciar todo",
            .settings: "Ajustes",
            .systemVolume: "Volumen del sistema",
            .sectionPlaying: "Reproduciendo ahora",
            .sectionRecent: "Recientes",
            .sectionAdjusted: "Ajustadas",
            .emptyState: "Ninguna app está reproduciendo sonido ahora",
            .permissionHint: "Si una app ajustada se queda sin sonido, hace falta el permiso de grabación de audio del sistema.",
            .openSettings: "Abrir Ajustes",
            .launchAtLogin: "Abrir al iniciar sesión",
            .quit: "Salir",
            .mute: "Silenciar",
            .unmute: "Activar sonido",
            .language: "Idioma",
            .systemLanguage: "Idioma del sistema",
            .systemSounds: "Sonidos del sistema",
            .secondsAgo: "hace %d s",
            .minutesAgo: "hace %d min",
            .percent: "%d\u{00A0}%%",
        ],
        .hindi: [
            .title: "ध्वनियाँ",
            .muteAll: "सभी म्यूट करें",
            .settings: "सेटिंग्स",
            .systemVolume: "सिस्टम वॉल्यूम",
            .sectionPlaying: "अभी चल रहा है",
            .sectionRecent: "हाल ही में",
            .sectionAdjusted: "समायोजित",
            .emptyState: "अभी कोई ऐप ध्वनि नहीं चला रहा है",
            .permissionHint: "यदि समायोजित ऐप से आवाज़ नहीं आ रही है, तो सिस्टम ऑडियो रिकॉर्डिंग की अनुमति आवश्यक है।",
            .openSettings: "सेटिंग्स खोलें",
            .launchAtLogin: "लॉगिन पर शुरू करें",
            .quit: "बंद करें",
            .mute: "म्यूट करें",
            .unmute: "अनम्यूट करें",
            .language: "भाषा",
            .systemLanguage: "सिस्टम भाषा",
            .systemSounds: "सिस्टम ध्वनियाँ",
            .secondsAgo: "%d सेकंड पहले",
            .minutesAgo: "%d मिनट पहले",
            .percent: "%d%%",
        ],
        .arabic: [
            .title: "الأصوات",
            .muteAll: "كتم الكل",
            .settings: "الإعدادات",
            .systemVolume: "مستوى صوت النظام",
            .sectionPlaying: "يعمل الآن",
            .sectionRecent: "مؤخرًا",
            .sectionAdjusted: "معدَّلة",
            .emptyState: "لا يوجد تطبيق يصدر صوتًا الآن",
            .permissionHint: "إذا لم يصدر صوت من تطبيق معدَّل، فيلزم إذن تسجيل صوت النظام.",
            .openSettings: "فتح الإعدادات",
            .launchAtLogin: "التشغيل عند تسجيل الدخول",
            .quit: "إنهاء",
            .mute: "كتم",
            .unmute: "إلغاء الكتم",
            .language: "اللغة",
            .systemLanguage: "لغة النظام",
            .systemSounds: "أصوات النظام",
            .secondsAgo: "قبل %d ث",
            .minutesAgo: "قبل %d د",
            .percent: "%d%%",
        ],
        .french: [
            .title: "Sons",
            .muteAll: "Tout couper",
            .settings: "Réglages",
            .systemVolume: "Volume du système",
            .sectionPlaying: "En lecture",
            .sectionRecent: "Récents",
            .sectionAdjusted: "Ajustées",
            .emptyState: "Aucune app ne joue de son pour le moment",
            .permissionHint: "Si une app ajustée n’émet plus de son, l’autorisation d’enregistrement audio du système est nécessaire.",
            .openSettings: "Ouvrir Réglages",
            .launchAtLogin: "Ouvrir à la connexion",
            .quit: "Quitter",
            .mute: "Couper le son",
            .unmute: "Rétablir le son",
            .language: "Langue",
            .systemLanguage: "Langue du système",
            .systemSounds: "Sons du système",
            .secondsAgo: "il y a %d s",
            .minutesAgo: "il y a %d min",
            .percent: "%d\u{00A0}%%",
        ],
    ]
}
