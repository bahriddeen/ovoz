import Foundation

/// Turns what the recognizer heard into what gets typed. Pure functions: no UI, no state (see Tests/selftest.swift).

enum Style: String, Codable, CaseIterable, Identifiable {
    case formal, casual, veryCasual
    var id: String { rawValue }
}

/// Where the text goes decides its style.
enum AppCategory: String, Codable, CaseIterable, Identifiable {
    case personal, work, email, other
    var id: String { rawValue }

    static func of(bundleID: String?) -> AppCategory {
        let id = (bundleID ?? "").lowercased()
        let personal = ["com.apple.mobilesms", "net.whatsapp", "whatsapp", "telegram", "org.whispersystems.signal",
                        "com.hnc.discord", "discord", "com.facebook.archon", "messenger", "viber", "instagram"]
        let work = ["com.tinyspeck.slackmacgap", "com.microsoft.teams", "us.zoom.xos", "chat.google", "com.electron.lark", "mattermost"]
        let email = ["com.apple.mail", "com.microsoft.outlook", "com.readdle.smartemail", "it.bloop.airmail",
                     "com.mimestream.mimestream", "com.superhuman", "com.readdle.spark"]
        if personal.contains(where: id.contains) { return .personal }
        if work.contains(where: id.contains) { return .work }
        if email.contains(where: id.contains) { return .email }
        return .other
    }
}

struct DictionaryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var word: String            // how it must be written: "Ovoz", "Toshkent", "GPT-5"
    var heardAs: String = ""    // optional: what the recognizer writes instead ("ovos"); empty = only fix the case
}

struct Snippet: Codable, Identifiable, Hashable {
    var id = UUID()
    var trigger: String         // what you say: "my email"
    var text: String            // what gets typed
}

struct Pipeline {
    var dictionary: [DictionaryEntry] = []
    var snippets: [Snippet] = []
    var style: Style = .formal
    var removeFillers = true
    var voiceCommands = true

    /// raw: recognizer text. lang: base language code.
    func process(_ raw: String, lang: String) -> String { finish(clean(raw, lang: lang), lang: lang) }

    /// Step 1: voice commands and fillers. The optional AI polish runs between the two steps,
    /// so it can't undo the user's dictionary, snippets or style.
    func clean(_ raw: String, lang: String) -> String {
        var s = lang == "uz" ? Pipeline.uzbekLatin(raw) : raw
        if voiceCommands { s = Pipeline.applyCommands(s, lang: lang) }
        if removeFillers { s = Pipeline.removeFillers(s, lang: lang) }
        return Pipeline.tidy(s)
    }

    /// Step 2: dictionary, snippets, style.
    func finish(_ text: String, lang: String) -> String {
        var s = Pipeline.applyDictionary(text, dictionary, lang: lang)
        s = Pipeline.applySnippets(s, snippets)
        s = Pipeline.applyStyle(s, style)
        return Pipeline.tidy(s)
    }

    // MARK: voice commands

    static let newLine = ["new line", "next line", "новая строка", "с новой строки", "yangi qator", "янги қатор"]
    static let newParagraph = ["new paragraph", "новый абзац", "yangi xatboshi", "yangi abzats", "янги хатбоши", "янги абзац"]
    static let scratch = ["scratch that", "delete that", "зачеркни это", "удали это", "buni o‘chir", "буни ўчир"]

    static func applyCommands(_ text: String, lang: String) -> String {
        var s = text
        for (phrases, out) in [(newParagraph, "\n\n"), (newLine, "\n")] {
            for p in phrases {
                // the recognizer punctuates commands like words: "…today. New line. Thanks" → "…today.\nThanks"
                // keep the sentence's own ".", drop a "," that only led into the command
                s = replace(s, ",?[ \\t]*" + phrase(p) + "[,.;:!?]?[ \\t]*", with: out)
            }
        }
        for p in scratch {
            // drop the sentence before the command, and the command
            s = replace(s, "(?:^|(?<=[.!?…\\n]))[^.!?…\\n]*[.!?…]?\\s*" + phrase(p) + "[,.;:!?]?", with: "")
        }
        return capitalizeAfterBreaks(s)
    }

    /// The Uzbek model sometimes writes Turkish letters ("uç"); Uzbek Latin spells them ch, sh, g‘.
    static func uzbekLatin(_ s: String) -> String {
        var t = s
        for (a, b) in [("ç", "ch"), ("Ç", "Ch"), ("ş", "sh"), ("Ş", "Sh"), ("ğ", "g‘"), ("Ğ", "G‘")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    }

    // MARK: fillers

    static let fillers: [String: [String]] = [
        "*": ["um+", "umm+", "uh+", "uhm+", "erm+", "hmm+", "mm+", "mhm+"],
        "en": ["er+", "ah+"],
        "ru": ["э+", "ээ+", "эм+", "мм+", "хм+", "ммм+"],
        "uk": ["е+", "ее+", "мм+", "хм+"],
        "uz": ["e+", "ee+", "ээ+", "мм+", "hm+"],
    ]

    static func removeFillers(_ text: String, lang: String) -> String {
        let list = (fillers["*"] ?? []) + (fillers[lang] ?? [])
        let alt = list.joined(separator: "|")
        // a filler with the commas the recognizer put around it: "So, um, I think" → "So, I think"
        var s = replace(text, "(?i)(?<![\\p{L}\\p{N}'’-])(?:\(alt))(?![\\p{L}\\p{N}'’-])[,.…]*", with: "")
        s = replace(s, ",\\s*(?=[,.!?…])", with: "")          // "So, , I" / "word, ." left behind
        s = replace(s, "(^|[.!?…]\\s+|\\n)\\s*,\\s*", with: "$1")
        return capitalizeSentences(s)
    }

    // MARK: dictionary & snippets

    /// Endings an Uzbek word takes ("Toshkentdan", "Dilnozaning"), in both scripts. Not -lik and -cha: they make a new,
    /// small-letter word ("toshkentlik").
    private static let endings = "(?:lar|ning|niki|ni|gacha|kacha|qacha|ga|ka|qa|dagi|dan|da|imiz|ingiz|im|ing|si|i|miz|ngiz|m|ng|man|san|siz|dir|mi"
        + "|лар|нинг|ники|ни|гача|кача|қача|га|ка|қа|даги|дан|да|имиз|ингиз|им|инг|си|и|миз|нгиз|м|нг|ман|сан|сиз|дир|ми)"

    static func applyDictionary(_ text: String, _ entries: [DictionaryEntry], lang: String) -> String {
        var s = text
        for e in entries where !e.word.trimmingCharacters(in: .whitespaces).isEmpty {
            let word = e.word.trimmingCharacters(in: .whitespaces)
            let heard = e.heardAs.trimmingCharacters(in: .whitespaces)
            for p in heard.isEmpty ? [word] : [heard, word] {
                let ends = lang == "uz" && p.count > 3 ? "(\(endings){0,4})" : "()"      // short words would match by accident
                s = replace(s, phrase(p, then: ends), with: NSRegularExpression.escapedTemplate(for: word) + "$1")
            }
        }
        return s
    }

    static func applySnippets(_ text: String, _ snippets: [Snippet]) -> String {
        var s = text
        for sn in snippets where !sn.trigger.trimmingCharacters(in: .whitespaces).isEmpty {
            let t = NSRegularExpression.escapedTemplate(for: sn.text)
            // the whole dictation is the trigger: type the snippet exactly, without the recognizer's "." or caps
            if norm(s) == norm(sn.trigger) { return sn.text }
            s = replace(s, phrase(sn.trigger.trimmingCharacters(in: .whitespaces)) + "(?:[.!?](?=\\s*$))?", with: t)
        }
        return s
    }

    // MARK: style

    static func applyStyle(_ text: String, _ style: Style) -> String {
        switch style {
        case .formal:
            return text
        case .casual:
            return replace(text, "(?<![.])\\.\\s*$", with: "")
        case .veryCasual:
            // sentence starts first: without full stops nothing tells where a sentence begins
            let s = mapSentenceStarts(text) { w in
                // keep "I", acronyms ("NASA") and names written in the middle of words ("iPhone") as they are
                guard w != "I", !w.hasPrefix("I'"), !w.hasPrefix("I’"), w.dropFirst().allSatisfy({ !$0.isUppercase }) else { return w }
                return w.prefix(1).lowercased() + w.dropFirst()
            }
            return replace(s, "(?<![.])\\.(?=\\s|$)", with: "")     // full stops (keeps "..." and decimals)
        }
    }

    // MARK: fitting into the text around the cursor

    /// before: the text left of the cursor (nil: unknown). Adds a space after a word, and continues a
    /// sentence in lowercase when the cursor is in the middle of one.
    static func fit(_ text: String, after before: String?, style: Style) -> String {
        guard let before, !before.isEmpty, !text.isEmpty else { return text }
        var t = text
        let last = before.last!
        let prevVisible = before.trimmingCharacters(in: .whitespaces).last
        if let p = prevVisible, !".!?…:\n".contains(p), let first = t.first, first.isUppercase, style != .formal || p == "," {
            let word = t.prefix { $0.isLetter || $0 == "'" || $0 == "’" }
            if word != "I", !word.hasPrefix("I'"), !word.hasPrefix("I’"), word.dropFirst().allSatisfy({ !$0.isUppercase }) {
                t = t.prefix(1).lowercased() + t.dropFirst()
            }
        }
        if !last.isWhitespace, !last.isNewline, let f = t.first, !",.;:!?)]}…".contains(f), !"([{\"'“‘/-".contains(last) {
            t = " " + t
        }
        return t
    }

    // MARK: comparing two texts

    enum Piece: Equatable { case same(String), gone(String), new(String) }

    /// Word by word, what turned one text into another: "um, hi" → "Hi" is gone "um,", gone "hi", new "Hi".
    static func compare(_ old: String, _ new: String) -> [Piece] {
        let a = old.split(whereSeparator: \.isWhitespace).map(String.init), b = new.split(whereSeparator: \.isWhitespace).map(String.init)
        var gone = Set<Int>(), added = Set<Int>()
        for c in b.difference(from: a) {
            switch c {
            case let .remove(i, _, _): gone.insert(i)
            case let .insert(i, _, _): added.insert(i)
            }
        }
        var out: [Piece] = [], i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, gone.contains(i) { out.append(.gone(a[i])); i += 1 }
            else if j < b.count, added.contains(j) { out.append(.new(b[j])); j += 1 }
            else { out.append(.same(b[j])); i += 1; j += 1 }
        }
        return out
    }

    /// Words the user corrected by hand, as entries for the dictionary: up to three words replaced by up to three.
    /// A word whose capitals alone changed needs no "heard as". An Uzbek case ending both share is left out
    /// ("tashkentga" → "Toshkentga" teaches "Toshkent"), except -da, which many names end in (Umida).
    static func corrections(from old: String, to new: String, lang: String) -> [DictionaryEntry] {
        var out: [DictionaryEntry] = [], gone: [String] = [], added: [String] = []
        func bare(_ w: [String]) -> String { w.joined(separator: " ").trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }
        for p in compare(old, new) + [.same("")] {
            switch p {
            case .gone(let w): gone.append(w)
            case .new(let w): added.append(w)
            case .same:
                var was = bare(gone), now = bare(added)
                if lang == "uz", let e = ["ning", "dan", "ni", "ga", "lar", "нинг", "дан", "ни", "га", "лар"].first(where: { was.hasSuffix($0) && now.hasSuffix($0) }),
                   was.count > e.count + 3, now.count > e.count + 3 { was.removeLast(e.count); now.removeLast(e.count) }
                if (1...3).contains(gone.count), (1...3).contains(added.count), now.count > 1, was != now, !was.isEmpty {
                    out.append(DictionaryEntry(word: now, heardAs: was.lowercased() == now.lowercased() ? "" : was))
                }
                gone = []; added = []
            }
        }
        return out
    }

    // MARK: helpers

    /// A phrase as a regex that matches it as whole words, any spacing, any kind of apostrophe (o' = o‘ = oʻ).
    static func phrase(_ p: String, then ends: String = "") -> String {
        let words = p.split(separator: " ").map { replace(NSRegularExpression.escapedPattern(for: String($0)), "['‘’ʻʼ`]", with: "['‘’ʻʼ`]") }
        return "(?i)(?<![\\p{L}\\p{N}])" + words.joined(separator: "\\s+") + ends + "(?![\\p{L}\\p{N}])"
    }

    static func replace(_ s: String, _ pattern: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        return re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    static func norm(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }.split(separator: " ").joined(separator: " ")
    }

    /// Applies f to the first word of the text and of every sentence.
    static func mapSentenceStarts(_ s: String, _ f: (String) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: "(^\\s*|[.!?…]\\s+|\\n\\s*)([\\p{L}][\\p{L}'’]*)") else { return s }
        var out = s
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            guard let r = Range(m.range(at: 2), in: out) else { continue }
            out.replaceSubrange(r, with: f(String(out[r])))
        }
        return out
    }

    static func capitalizeSentences(_ s: String) -> String {
        mapSentenceStarts(s) { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    static func capitalizeAfterBreaks(_ s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "(^|\\n)(\\p{Ll})") else { return s }
        var out = s
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            if let r = Range(m.range(at: 2), in: out) { out.replaceSubrange(r, with: out[r].uppercased()) }
        }
        return out
    }

    /// Spaces and line breaks the steps above leave behind.
    static func tidy(_ s: String) -> String {
        var t = replace(s, "[ \\t]+", with: " ")
        t = replace(t, " *\\n *", with: "\n")
        t = replace(t, "\\n{3,}", with: "\n\n")
        t = replace(t, " ([,.;:!?…])", with: "$1")
        return t.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: " "))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
