import Foundation
import Combine

/// Everything the user sets. Each value is saved to UserDefaults as soon as it changes.
final class Settings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var languages: [String] { didSet { d.set(languages, forKey: "languages") } }
    @Published var variants: [String: String] { didSet { d.set(variants, forKey: "variants") } }
    @Published var talkKey: TalkKey { didSet { d.set(talkKey.rawValue, forKey: "talkKey") } }
    @Published var toggleCombo: Combo { didSet { d.set(toggleCombo.rawValue, forKey: "toggleCombo") } }
    @Published var pasteLastCombo: Combo { didSet { d.set(pasteLastCombo.rawValue, forKey: "pasteLastCombo") } }
    @Published var micUID: String { didSet { d.set(micUID, forKey: "micUID") } }
    @Published var sounds: Bool { didSet { d.set(sounds, forKey: "sounds") } }
    @Published var muteWhileDictating: Bool { didSet { d.set(muteWhileDictating, forKey: "muteWhileDictating") } }
    @Published var removeFillers: Bool { didSet { d.set(removeFillers, forKey: "removeFillers") } }
    @Published var voiceCommands: Bool { didSet { d.set(voiceCommands, forKey: "voiceCommands") } }
    @Published var smartSpacing: Bool { didSet { d.set(smartSpacing, forKey: "smartSpacing") } }
    @Published var aiPolish: Bool { didSet { d.set(aiPolish, forKey: "aiPolish") } }
    @Published var commandMode: Bool { didSet { d.set(commandMode, forKey: "commandMode") } }
    @Published var restoreClipboard: Bool { didSet { d.set(restoreClipboard, forKey: "restoreClipboard") } }
    @Published var pill: PillMode { didSet { d.set(pill.rawValue, forKey: "pill") } }
    @Published var livePreview: Bool { didSet { d.set(livePreview, forKey: "livePreview") } }
    @Published var styles: [String: String] { didSet { d.set(styles, forKey: "styles") } }
    @Published var appearance: Appearance { didSet { d.set(appearance.rawValue, forKey: "appearance") } }
    @Published var onboarded: Bool { didSet { d.set(onboarded, forKey: "onboarded2") } }

    init() {
        languages = d.stringArray(forKey: "languages") ?? Settings.systemLanguages()
        variants = d.dictionary(forKey: "variants") as? [String: String] ?? [:]
        talkKey = TalkKey(rawValue: d.string(forKey: "talkKey") ?? "") ?? .fn
        toggleCombo = Combo(rawValue: d.string(forKey: "toggleCombo") ?? "") ?? .optionSpace
        pasteLastCombo = Combo(rawValue: d.string(forKey: "pasteLastCombo") ?? "") ?? .ctrlCmdV
        micUID = d.string(forKey: "micUID") ?? ""
        sounds = d.object(forKey: "sounds") as? Bool ?? true
        muteWhileDictating = d.object(forKey: "muteWhileDictating") as? Bool ?? false
        removeFillers = d.object(forKey: "removeFillers") as? Bool ?? true
        voiceCommands = d.object(forKey: "voiceCommands") as? Bool ?? true
        smartSpacing = d.object(forKey: "smartSpacing") as? Bool ?? true
        aiPolish = d.object(forKey: "aiPolish") as? Bool ?? false
        commandMode = d.object(forKey: "commandMode") as? Bool ?? true
        restoreClipboard = d.object(forKey: "restoreClipboard") as? Bool ?? true
        pill = PillMode(rawValue: d.string(forKey: "pill") ?? "") ?? .always
        livePreview = d.object(forKey: "livePreview") as? Bool ?? true
        styles = d.dictionary(forKey: "styles") as? [String: String] ?? [:]
        appearance = Appearance(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        onboarded = d.bool(forKey: "onboarded2")
    }

    func style(for c: AppCategory) -> Style {
        Style(rawValue: styles[c.rawValue] ?? "") ?? (c == .personal ? .casual : .formal)
    }

    /// The Mac's preferred languages that Ovoz can recognize, so nobody has to set this up. English if none.
    static func systemLanguages() -> [String] {
        var out: [String] = []
        for l in Locale.preferredLanguages {
            var code = Catalog.base(l)
            if code == "nb" || code == "nn" { code = "no" }
            if Catalog.language(code) != nil, !out.contains(code) { out.append(code) }
        }
        return out.isEmpty ? ["en"] : out
    }
}

enum PillMode: String, CaseIterable, Identifiable {
    case always, whileDictating
    var id: String { rawValue }
    var title: String { self == .always ? "Always" : "Only while dictating" }
}

/// The key you hold to talk (a modifier on its own, read with an event tap).
enum TalkKey: String, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, rightControl, rightShift
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fn: return "fn / 🌐"
        case .rightOption: return "Right ⌥ Option"
        case .rightCommand: return "Right ⌘ Command"
        case .rightControl: return "Right ⌃ Control"
        case .rightShift: return "Right ⇧ Shift"
        }
    }
    var short: String { ["fn": "fn", "rightOption": "right ⌥", "rightCommand": "right ⌘", "rightControl": "right ⌃", "rightShift": "right ⇧"][rawValue]! }
    var keyCode: Int64 { ["fn": 63, "rightOption": 61, "rightCommand": 54, "rightControl": 62, "rightShift": 60][rawValue]! }
}

/// Key combinations registered as global hotkeys (they work without any permission).
enum Combo: String, CaseIterable, Identifiable {
    case optionSpace, ctrlSpace, ctrlOptionSpace, cmdShiftSpace, ctrlCmdV, ctrlOptionV, cmdShiftV, off
    var id: String { rawValue }
    var title: String {
        ["optionSpace": "⌥ Space", "ctrlSpace": "⌃ Space", "ctrlOptionSpace": "⌃⌥ Space", "cmdShiftSpace": "⇧⌘ Space",
         "ctrlCmdV": "⌃⌘ V", "ctrlOptionV": "⌃⌥ V", "cmdShiftV": "⇧⌘ V", "off": "Off"][rawValue]!
    }
    static let toggles: [Combo] = [.optionSpace, .ctrlSpace, .ctrlOptionSpace, .cmdShiftSpace, .off]
    static let pastes: [Combo] = [.ctrlCmdV, .ctrlOptionV, .cmdShiftV, .off]
}

// MARK: - Library: history, dictionary, snippets, notes (JSON files in Application Support)

struct HistoryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var text: String
    var raw: String
    var language: String
    var app: String
    var duration: Double       // seconds of speech
    var words: Int { text.split { $0.isWhitespace }.count }
}

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var text: String
    var title: String { text.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces).nonEmpty ?? "New note" }
}

extension String { var nonEmpty: String? { isEmpty ? nil : self } }

final class Library: ObservableObject {
    @Published var history: [HistoryEntry] = [] { didSet { save("history", history) } }
    @Published var dictionary: [DictionaryEntry] = [] { didSet { save("dictionary", dictionary) } }
    @Published var snippets: [Snippet] = [] { didSet { save("snippets", snippets) } }
    @Published var notes: [Note] = [] { didSet { save("notes", notes) } }
    private var loading = true
    private let io = DispatchQueue(label: "ovoz.library")   // serial: saves land in order, the newest last

    static let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ovoz")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    init() {
        history = load("history") ?? []
        dictionary = load("dictionary") ?? []
        snippets = load("snippets") ?? []
        notes = load("notes") ?? []
        // transcripts from Ovoz 1 (plain strings in UserDefaults)
        if history.isEmpty, let old = UserDefaults.standard.stringArray(forKey: "history") {
            history = old.map { HistoryEntry(text: $0, raw: $0, language: "", app: "", duration: 0) }
        }
        loading = false
    }

    func add(_ e: HistoryEntry) {
        history.insert(e, at: 0)
        if history.count > 5000 { history.removeLast(history.count - 5000) }
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: Library.dir.appendingPathComponent(name + ".json")) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ name: String, _ value: T) {
        guard !loading else { return }
        let url = Library.dir.appendingPathComponent(name + ".json")
        io.async {
            if let data = try? JSONEncoder().encode(value) { try? data.write(to: url, options: .atomic) }
        }
    }

    // MARK: stats

    var totalWords: Int { history.reduce(0) { $0 + $1.words } }

    /// Words per minute of speaking, over dictations that have a duration.
    var wordsPerMinute: Int {
        let timed = history.filter { $0.duration > 1 }
        let mins = timed.reduce(0) { $0 + $1.duration } / 60
        return mins > 0 ? Int(Double(timed.reduce(0) { $0 + $1.words }) / mins) : 0
    }

    /// Days in a row with at least one dictation, counting back from today (or yesterday).
    var streak: Int {
        let cal = Calendar.current
        let days = Set(history.map { cal.startOfDay(for: $0.date) })
        var day = cal.startOfDay(for: Date())
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while days.contains(day) { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return n
    }

    /// Minutes saved against typing at 40 words per minute.
    var minutesSaved: Int {
        let typing = Double(totalWords) / 40
        let speaking = history.reduce(0) { $0 + $1.duration } / 60
        return max(0, Int(typing - speaking))
    }
}
