import Foundation

/// tinyasr model packs (one file serves several languages) and the languages users pick from.
/// Pinned to the commit the bundled library was built from: model files must match its version.
enum Catalog {
    static let commit = "fcb04d3b46fde69a6f73461a75567f94d613f0f9"
    static func url(_ file: String) -> URL {
        URL(string: "https://github.com/dkaraush/tinyasr/raw/\(commit)/models/\(file).gz")!
    }

    /// Model pack name → download size in bytes (gzipped).
    static let packs: [String: Int] = [
        "am": 36730123, "ar": 31288207, "be": 36771925, "bg-sr-hr-bs-sl-mk": 36792926, "bn": 35834382,
        "el": 35845004, "en-es-it-pt": 32201841, "en-fa": 30111631, "en-km": 30127841, "en-ru-uk": 33400935,
        "fa": 35815700, "fr-de": 32274593, "gu-bn-pa-si-or-as": 38290793, "he": 37799563, "hi-mr-ur": 31845599,
        "hu-fi-et": 37774766, "id-ms": 31307751, "ja": 38764152, "ka-hy": 36813389, "kk-ky": 37766871,
        "ko": 37771646, "ku": 36787172, "lt-lv": 36807639, "mn": 36715471, "my": 35838550,
        "nl-sv-no-da-is-af": 38278216, "pl-cs-sk": 31813790, "ro-sq": 36809390, "ta-te-kn-ml": 38749394,
        "tg": 36742404, "th-lo": 36804890, "tk": 36778359, "tr-az": 31313514, "tt-ba": 37754690,
        "uz": 34192850, "vi": 36794081, "yue": 39728127, "zh": 37248441,
    ]
    /// Files every install needs (shipped in the app bundle).
    static let support = ["silero_vad.onnx", "tinypar.tpar", "tinylid.bin"]

    struct Language: Identifiable, Hashable {
        let code: String      // base code, as tinylid reports it
        let name: String      // English name
        let native: String    // own name
        let pack: String
        var id: String { code }
    }

    /// Base language → the pack that serves it best (its own pack when it has one; English from en-ru-uk).
    static let languages: [Language] = [
        ("en", "English", "English", "en-ru-uk"), ("ru", "Russian", "Русский", "en-ru-uk"),
        ("uk", "Ukrainian", "Українська", "en-ru-uk"), ("uz", "Uzbek", "O‘zbek", "uz"),
        ("es", "Spanish", "Español", "en-es-it-pt"), ("it", "Italian", "Italiano", "en-es-it-pt"),
        ("pt", "Portuguese", "Português", "en-es-it-pt"), ("fr", "French", "Français", "fr-de"),
        ("de", "German", "Deutsch", "fr-de"), ("zh", "Chinese", "中文", "zh"), ("yue", "Cantonese", "粵語", "yue"),
        ("ja", "Japanese", "日本語", "ja"), ("ko", "Korean", "한국어", "ko"), ("ar", "Arabic", "العربية", "ar"),
        ("fa", "Persian", "فارسی", "fa"), ("he", "Hebrew", "עברית", "he"), ("tr", "Turkish", "Türkçe", "tr-az"),
        ("az", "Azerbaijani", "Azərbaycan", "tr-az"), ("kk", "Kazakh", "Қазақ", "kk-ky"), ("ky", "Kyrgyz", "Кыргыз", "kk-ky"),
        ("tg", "Tajik", "Тоҷикӣ", "tg"), ("tk", "Turkmen", "Türkmen", "tk"), ("tt", "Tatar", "Татар", "tt-ba"),
        ("ba", "Bashkir", "Башҡорт", "tt-ba"), ("mn", "Mongolian", "Монгол", "mn"), ("be", "Belarusian", "Беларуская", "be"),
        ("hi", "Hindi", "हिन्दी", "hi-mr-ur"), ("mr", "Marathi", "मराठी", "hi-mr-ur"), ("ur", "Urdu", "اردو", "hi-mr-ur"),
        ("bn", "Bengali", "বাংলা", "bn"), ("pa", "Punjabi", "ਪੰਜਾਬੀ", "gu-bn-pa-si-or-as"), ("gu", "Gujarati", "ગુજરાતી", "gu-bn-pa-si-or-as"),
        ("si", "Sinhala", "සිංහල", "gu-bn-pa-si-or-as"), ("or", "Odia", "ଓଡ଼ିଆ", "gu-bn-pa-si-or-as"), ("as", "Assamese", "অসমীয়া", "gu-bn-pa-si-or-as"),
        ("ta", "Tamil", "தமிழ்", "ta-te-kn-ml"), ("te", "Telugu", "తెలుగు", "ta-te-kn-ml"), ("kn", "Kannada", "ಕನ್ನಡ", "ta-te-kn-ml"),
        ("ml", "Malayalam", "മലയാളം", "ta-te-kn-ml"), ("th", "Thai", "ไทย", "th-lo"), ("lo", "Lao", "ລາວ", "th-lo"),
        ("vi", "Vietnamese", "Tiếng Việt", "vi"), ("id", "Indonesian", "Bahasa Indonesia", "id-ms"), ("ms", "Malay", "Bahasa Melayu", "id-ms"),
        ("km", "Khmer", "ខ្មែរ", "en-km"), ("my", "Burmese", "မြန်မာ", "my"), ("am", "Amharic", "አማርኛ", "am"),
        ("pl", "Polish", "Polski", "pl-cs-sk"), ("cs", "Czech", "Čeština", "pl-cs-sk"), ("sk", "Slovak", "Slovenčina", "pl-cs-sk"),
        ("ro", "Romanian", "Română", "ro-sq"), ("sq", "Albanian", "Shqip", "ro-sq"), ("nl", "Dutch", "Nederlands", "nl-sv-no-da-is-af"),
        ("af", "Afrikaans", "Afrikaans", "nl-sv-no-da-is-af"), ("sv", "Swedish", "Svenska", "nl-sv-no-da-is-af"),
        ("da", "Danish", "Dansk", "nl-sv-no-da-is-af"), ("no", "Norwegian", "Norsk", "nl-sv-no-da-is-af"),
        ("is", "Icelandic", "Íslenska", "nl-sv-no-da-is-af"), ("hu", "Hungarian", "Magyar", "hu-fi-et"),
        ("fi", "Finnish", "Suomi", "hu-fi-et"), ("et", "Estonian", "Eesti", "hu-fi-et"), ("lt", "Lithuanian", "Lietuvių", "lt-lv"),
        ("lv", "Latvian", "Latviešu", "lt-lv"), ("el", "Greek", "Ελληνικά", "el"), ("ka", "Georgian", "ქართული", "ka-hy"),
        ("hy", "Armenian", "Հայերեն", "ka-hy"), ("ku", "Kurdish", "Kurdî", "ku"), ("sr", "Serbian", "Српски", "bg-sr-hr-bs-sl-mk"),
        ("bg", "Bulgarian", "Български", "bg-sr-hr-bs-sl-mk"), ("hr", "Croatian", "Hrvatski", "bg-sr-hr-bs-sl-mk"),
        ("bs", "Bosnian", "Bosanski", "bg-sr-hr-bs-sl-mk"), ("sl", "Slovenian", "Slovenščina", "bg-sr-hr-bs-sl-mk"),
        ("mk", "Macedonian", "Македонски", "bg-sr-hr-bs-sl-mk"),
    ].map { Language(code: $0.0, name: $0.1, native: $0.2, pack: $0.3) }

    static func language(_ code: String) -> Language? { languages.first { $0.code == code } }

    /// Base of a model's language code: "uz-Latn" → "uz", "ku-Sorani" → "ku".
    static func base(_ code: String) -> String {
        String(code.lowercased().split(separator: "-").first ?? "")
    }
}
