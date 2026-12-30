import Foundation

/// The languages of Ovoz's own interface (what it listens for is separate: Settings.languages).
enum Tongue: String, CaseIterable, Identifiable {
    case uz, ru, en
    var id: String { rawValue }
    var name: String { ["uz": "O‘zbekcha", "ru": "Русский", "en": "English"][rawValue]! }
    var locale: Locale { Locale(identifier: ["uz": "uz_Latn_UZ", "ru": "ru_RU", "en": "en_GB"][rawValue]!) }

    static var current = Tongue.uz

    /// Uzbek for a Mac that is in Uzbekistan or knows Uzbek; else the first of its languages Ovoz speaks. macOS itself
    /// has no Uzbek interface, so its language alone says nothing about an Uzbek speaker.
    static func ofThisMac(_ preferred: [String] = Locale.preferredLanguages, region: String? = Locale.current.region?.identifier) -> Tongue {
        let codes = preferred.map(Catalog.base)
        if codes.contains("uz") || region == "UZ" { return .uz }
        return codes.lazy.compactMap(Tongue.init).first ?? .en
    }
}

/// A text of the interface. All three languages stand side by side where the text is used, so none can be forgotten.
func L(_ uz: String, _ ru: String, _ en: String) -> String {
    switch Tongue.current {
    case .uz: return uz
    case .ru: return ru
    case .en: return en
    }
}

/// What System Settings calls things: that's in the Mac's language, which may not be Ovoz's (macOS has no Uzbek).
enum MacWords {
    private static let russian = Locale.preferredLanguages.map(Catalog.base).first { $0 != "uz" } == "ru"
    static let settings = russian ? "Системные настройки" : "System Settings"
    static let microphone = russian ? "Микрофон" : "Microphone"
    /// macOS 27 renamed the list.
    static let accessibility = ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 27, minorVersion: 0, patchVersion: 0))
        ? (russian ? "Управление устройством и доступ к данным" : "Device Control and Data Access") : (russian ? "Универсальный доступ" : "Accessibility")
    static let pressGlobe = russian ? "Нажатие клавиши 🌐" : "Press 🌐 key to"
    static let nothing = russian ? "действие не требуется" : "Do Nothing"
}

/// "812 ta so‘z", "812 слов", "812 words": a number with its noun. ru: the forms for 1, 2 and 5.
func count(_ n: Int, _ uz: String, _ ru: (String, String, String), _ en: (String, String)) -> String {
    let form: String
    switch Tongue.current {
    case .uz: form = uz
    case .en: form = n == 1 ? en.0 : en.1
    case .ru:
        let t = n % 100, o = n % 10
        form = o == 1 && t != 11 ? ru.0 : (2...4).contains(o) && !(12...14).contains(t) ? ru.1 : ru.2
    }
    return n.formatted(.number.locale(Tongue.current.locale)) + "\u{00A0}" + form
}

func words(_ n: Int) -> String { count(n, "ta so‘z", ("слово", "слова", "слов"), ("word", "words")) }

extension Date {
    /// "Bugun", "Kecha", else the date in the interface language.
    var dayName: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return L("Bugun", "Сегодня", "Today") }
        if cal.isDateInYesterday(self) { return L("Kecha", "Вчера", "Yesterday") }
        let sameYear = cal.isDate(self, equalTo: Date(), toGranularity: .year)
        let s = sameYear ? written("EEEEdMMMM") : Tongue.current == .uz ? written(format: "yyyy'-yil' d-MMMM") : written("dMMMMyyyy")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    var clock: String { written("Hmm") }
    func written(_ template: String = "", format: String? = nil) -> String {
        let f = DateFormatter()
        f.locale = Tongue.current.locale
        if let format { f.dateFormat = format } else { f.setLocalizedDateFormatFromTemplate(template) }
        return f.string(from: self)
    }
}

extension String {
    /// Every place a search finds: in any case, "е" for "ё", and any apostrophe for the one in "o‘" (keyboards type ').
    func places(of search: String) -> [NSRange] {
        func plain(_ s: String) -> NSString { String(decoding: s.utf16.map { [0x2018, 0x2019, 0x2BB, 0x2BC, 0x60].contains($0) ? 0x27 : $0 }, as: UTF16.self) as NSString }
        let mine = plain(self), q = plain(search) as String
        var out: [NSRange] = [], from = 0
        while from < mine.length {
            let r = mine.range(of: q, options: [.caseInsensitive, .diacriticInsensitive], range: NSRange(location: from, length: mine.length - from))
            if r.length == 0 { break }
            out.append(r)
            from = NSMaxRange(r)
        }
        return out
    }
    func has(_ search: String) -> Bool { !places(of: search).isEmpty }
}

/// "0:42", "12:05", "1:02:33"
func clock(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded()))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}
