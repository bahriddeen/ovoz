import Foundation
import Combine

/// Everything the user sets. Each value is saved to UserDefaults as soon as it changes.
final class Settings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var tongue: Tongue { didSet { d.set(tongue.rawValue, forKey: "tongue"); Tongue.current = tongue } }
    @Published var languages: [String] { didSet { d.set(languages, forKey: "languages") } }
    @Published var only: String? { didSet { d.set(only, forKey: "onlyLanguage") } }   // listen for this one, not all of them
    @Published var variants: [String: String] { didSet { d.set(variants, forKey: "variants") } }
    @Published var talkKey: TalkKey { didSet { d.set(talkKey.rawValue, forKey: "talkKey") } }
    @Published var toggleKeys: Shortcut? { didSet { d.set(toggleKeys?.stored ?? "off", forKey: "toggleCombo") } }
    @Published var pasteKeys: Shortcut? { didSet { d.set(pasteKeys?.stored ?? "off", forKey: "pasteLastCombo") } }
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
    @Published var appKinds: [String: String] { didSet { d.set(appKinds, forKey: "appKinds") } }   // bundle ID → AppCategory
    @Published var appearance: Appearance { didSet { d.set(appearance.rawValue, forKey: "appearance") } }
    @Published var keep: Keep { didSet { d.set(keep.rawValue, forKey: "keepHistory") } }
    @Published var onboarded: Bool { didSet { d.set(onboarded, forKey: "onboarded2") } }

    init() {
        tongue = Tongue(rawValue: d.string(forKey: "tongue") ?? "") ?? .ofThisMac()
        languages = d.stringArray(forKey: "languages") ?? Settings.systemLanguages()
        only = d.string(forKey: "onlyLanguage")
        variants = d.dictionary(forKey: "variants") as? [String: String] ?? [:]
        talkKey = TalkKey(rawValue: d.string(forKey: "talkKey") ?? "") ?? .fn
        toggleKeys = Shortcut.load(d.string(forKey: "toggleCombo"), or: Shortcut(key: 49, mods: Shortcut.option, name: "space"))
        pasteKeys = Shortcut.load(d.string(forKey: "pasteLastCombo"), or: Shortcut(key: 9, mods: Shortcut.control | Shortcut.command, name: "V"))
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
        appKinds = d.dictionary(forKey: "appKinds") as? [String: String] ?? [:]
        appearance = Appearance(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        keep = Keep(rawValue: d.integer(forKey: "keepHistory")) ?? .forever
        onboarded = d.bool(forKey: "onboarded2")
        Tongue.current = tongue
    }

    func style(for c: AppCategory) -> Style {
        Style(rawValue: styles[c.rawValue] ?? "") ?? (c == .personal ? .casual : .formal)
    }

    /// What to listen for: all chosen languages, or the one picked for now.
    var listening: [String] { only.flatMap { languages.contains($0) ? [$0] : nil } ?? languages }

    /// Where the user put the app, else where Ovoz thinks it belongs.
    func category(of bundleID: String?) -> AppCategory {
        AppCategory(rawValue: appKinds[bundleID ?? ""] ?? "") ?? AppCategory.of(bundleID: bundleID)
    }

    /// The Mac's preferred languages that Ovoz can recognize, plus Uzbek on a Mac in Uzbekistan. English if none.
    static func systemLanguages() -> [String] {
        var out: [String] = []
        for l in Locale.preferredLanguages {
            var code = Catalog.base(l)
            if code == "nb" || code == "nn" { code = "no" }
            if Catalog.language(code) != nil, !out.contains(code) { out.append(code) }
        }
        if Tongue.ofThisMac() == .uz, !out.contains("uz") { out.insert("uz", at: 0) }
        return out.isEmpty ? ["en"] : out
    }
}

enum PillMode: String, CaseIterable { case always, whileDictating }

/// How long history texts stay on the Mac, in days (0: for good, -1: not at all).
enum Keep: Int, CaseIterable { case forever = 0, month = 30, week = 7, never = -1 }

/// The key you hold to talk (a modifier on its own, read with an event tap).
enum TalkKey: String, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, rightControl, rightShift
    var id: String { rawValue }
    /// As printed on the keyboard: its symbol and its word.
    var symbol: String { ["fn": "fn", "rightOption": "⌥", "rightCommand": "⌘", "rightControl": "⌃", "rightShift": "⇧"][rawValue]! }
    var printed: String { ["fn": "fn", "rightOption": "option", "rightCommand": "command", "rightControl": "control", "rightShift": "shift"][rawValue]! }
    /// Short name for running text: "fn", "o‘ng ⌘"
    var short: String { self == .fn ? "fn" : L("o‘ng ", "правый ", "right ") + symbol }
    var keyCode: Int64 { ["fn": 63, "rightOption": 61, "rightCommand": 54, "rightControl": 62, "rightShift": 60][rawValue]! }
}

/// A key combination that works in every app (a global hotkey: needs no permission). Modifiers are Carbon's.
struct Shortcut: Equatable {
    var key: Int
    var mods: Int
    var name: String                // the last key as printed: "V", "space"
    static let command = 256, shift = 512, option = 2048, control = 4096

    var caps: [String] {
        [(Shortcut.control, "⌃"), (Shortcut.option, "⌥"), (Shortcut.shift, "⇧"), (Shortcut.command, "⌘")].filter { mods & $0.0 != 0 }.map(\.1) + [name]
    }
    var stored: String { "\(key):\(mods):\(name)" }

    /// nil means switched off. Understands the names Ovoz 1.0 saved.
    static func load(_ s: String?, or standard: Shortcut) -> Shortcut? {
        guard let s else { return standard }
        if s == "off" { return nil }
        let old: [String: (Int, Int, String)] = [
            "optionSpace": (49, option, "space"), "ctrlSpace": (49, control, "space"), "ctrlOptionSpace": (49, control | option, "space"),
            "cmdShiftSpace": (49, command | shift, "space"), "ctrlCmdV": (9, control | command, "V"), "ctrlOptionV": (9, control | option, "V"),
            "cmdShiftV": (9, command | shift, "V")]
        if let o = old[s] { return Shortcut(key: o.0, mods: o.1, name: o.2) }
        let p = s.split(separator: ":", maxSplits: 2).map(String.init)
        guard p.count == 3, let k = Int(p[0]), let m = Int(p[1]) else { return standard }
        return Shortcut(key: k, mods: m, name: p[2])
    }
}

// MARK: - Library: history, dictionary, snippets, notes, transcripts (JSON files in Application Support)

struct HistoryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var text: String
    var raw: String
    var language: String
    var app: String
    var bundle: String?        // since 1.1
    var duration: Double       // seconds of speech
    var words: Int { text.split { $0.isWhitespace }.count }
}

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var text: String
    /// The first line is the title, the rest the body.
    var title: String {
        get { String(text.prefix { $0 != "\n" }) }
        set { text = newValue.replacingOccurrences(of: "\n", with: " ") + (body.isEmpty ? "" : "\n" + body) }
    }
    var body: String {
        get { text.firstIndex(of: "\n").map { String(text[text.index(after: $0)...]) } ?? "" }
        set { text = title + (newValue.isEmpty ? "" : "\n" + newValue) }
    }
}

/// A recording that was turned into text.
struct Transcript: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var path: String
    var language: String
    var seconds: Double
    var text: String
    var srt: String
    var saved: Bool            // .txt and .srt were written next to the recording
    var name: String { (path as NSString).lastPathComponent }
}

/// What was dictated in one day: only numbers, so they can stay when the texts don't.
struct Day: Codable, Equatable {
    var words = 0
    var timed = 0              // words of dictations whose length is known...
    var seconds = 0.0          // ...and that length
}

extension String { var nonEmpty: String? { isEmpty ? nil : self } }

final class Library: ObservableObject {
    @Published var history: [HistoryEntry] = [] { didSet { save("history", history) } }
    @Published var dictionary: [DictionaryEntry] = [] { didSet { save("dictionary", dictionary) } }
    @Published var snippets: [Snippet] = [] { didSet { save("snippets", snippets) } }
    @Published var notes: [Note] = [] { didSet { save("notes", notes) } }
    @Published var files: [Transcript] = [] { didSet { save("files", files) } }
    @Published private(set) var days: [String: Day] = [:] { didSet { save("days", days) } }
    private(set) var last: String?          // the last dictation, kept in memory even when history is off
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
        files = load("files") ?? []
        // transcripts from the first Ovoz (plain strings in UserDefaults)
        if history.isEmpty, let old = UserDefaults.standard.stringArray(forKey: "history") {
            history = old.map { HistoryEntry(text: $0, raw: $0, language: "", app: "", duration: 0) }
        }
        last = history.first?.text
        let counted: [String: Day]? = load("days")
        loading = false
        days = counted ?? history.reduce(into: [:]) { Library.tally($1, in: &$0) }   // first start of 1.1: count what's there
    }

    func add(_ e: HistoryEntry, keep: Keep) {
        last = e.text
        Library.tally(e, in: &days)
        if keep != .never { history.insert(e, at: 0) }
        prune(keep)
    }

    /// Drops texts older than the user wants to keep.
    /// shortcut: each dictation rewrites the whole history file (0.14 s in the background for 50 000 texts), a database when that gets slow
    func prune(_ keep: Keep) { if expired(keep) > 0 { history.removeAll { Library.isExpired($0, keep) } } }
    /// How many texts that would delete.
    func expired(_ keep: Keep) -> Int { history.lazy.filter { Library.isExpired($0, keep) }.count }
    private static func isExpired(_ e: HistoryEntry, _ keep: Keep) -> Bool {
        keep == .never || keep != .forever && e.date < Date().addingTimeInterval(-Double(keep.rawValue) * 86400)
    }

    func forgetAll() {
        history = []
        files = []
        days = [:]
        last = nil
        UserDefaults.standard.removeObject(forKey: "history")
    }

    /// Waits for the writes under way, so quitting right after a change loses nothing.
    func flush() { io.sync {} }

    private func load<T: Decodable>(_ name: String) -> T? {
        let url = Library.dir.appendingPathComponent(name + ".json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(T.self, from: data) { return value }
        // unreadable: set aside, or the next save would write over it
        try? FileManager.default.moveItem(at: url, to: Library.dir.appendingPathComponent("\(name) damaged \(Int(Date().timeIntervalSince1970)).json"))
        return nil
    }

    private func save<T: Encodable>(_ name: String, _ value: T) {
        guard !loading else { return }
        let url = Library.dir.appendingPathComponent(name + ".json")
        io.async {
            if let data = try? JSONEncoder().encode(value) { try? data.write(to: url, options: .atomic) }
        }
    }

    // MARK: numbers

    static func key(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private static func tally(_ e: HistoryEntry, in days: inout [String: Day]) {
        var d = days[key(e.date)] ?? Day()
        d.words += e.words
        if e.duration > 1 { d.timed += e.words; d.seconds += e.duration }
        days[key(e.date)] = d
    }

    /// The last n days, oldest first, silent ones included.
    func recent(_ n: Int) -> [(date: Date, day: Day)] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        return (0..<max(0, n)).reversed().map { back in
            let d = cal.date(byAdding: .day, value: -back, to: today)!
            return (d, days[Library.key(d)] ?? Day())
        }
    }

    var totalWords: Int { days.values.reduce(0) { $0 + $1.words } }

    /// Minutes saved against typing the same words at 40 a minute.
    static func minutesSaved(_ d: [Day]) -> Int {
        max(0, Int(Double(d.reduce(0) { $0 + $1.timed }) / 40 - d.reduce(0) { $0 + $1.seconds } / 60))
    }

    /// Words a minute while speaking.
    static func pace(_ d: [Day]) -> Int {
        let s = d.reduce(0) { $0 + $1.seconds }
        return s > 0 ? Int(Double(d.reduce(0) { $0 + $1.timed }) / s * 60) : 0
    }

    /// Days in a row with at least one dictation, counting back from today (or yesterday).
    var streak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: Date()), n = 0
        if days[Library.key(day)] == nil { day = cal.date(byAdding: .day, value: -1, to: day)! }
        while days[Library.key(day)] != nil { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return n
    }
}
