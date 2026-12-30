import Foundation

/// Swift side of tinyasr / tinylid. Every call into the C objects goes through `queue` (they are not thread-safe).
struct Word { let text: String; let start: Double; let end: Double; let join: Bool }

/// Joins words as the library means them: a space before each one unless it has "join" (paragraph breaks do).
func joinWords(_ words: [Word]) -> String {
    var s = ""
    for w in words { s += (s.isEmpty || w.join || s.hasSuffix("\n")) ? w.text : " " + w.text }
    return s.trimmingCharacters(in: .whitespacesAndNewlines)
}

func parseWords(_ any: Any?) -> [Word] {
    (any as? [[String: Any]] ?? []).map {
        Word(text: $0["text"] as? String ?? "", start: $0["start"] as? Double ?? 0,
             end: $0["end"] as? Double ?? 0, join: $0["join"] as? Bool ?? false)
    }
}

func parseJSON(_ p: UnsafePointer<CChar>?) -> Any? {
    guard let p else { return nil }
    return try? JSONSerialization.jsonObject(with: Data(String(cString: p).utf8))
}

/// Speech from the very first sample loses its first word (measured), so every input starts with 0.3 s of silence.
let leadIn = [Float](repeating: 0, count: 4800)

struct OvozError: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

/// Which model pack and language codes to run: "en,ru" in en-ru-uk, "uz-Cyrl" in uz, ...
struct Target: Equatable {
    let pack: String
    let langs: String
    var base: String { Catalog.base(langs.split(separator: ",").first.map(String.init) ?? "") }
}

final class Engine {
    let queue = DispatchQueue(label: "ovoz.asr", qos: .userInitiated)
    private var vad = Data(), para = Data()
    private var lid: OpaquePointer?
    private var loaded: [String: OpaquePointer] = [:]
    private var recent: [String] = []          // least recently used first
    private var inUse: [String: Int] = [:]     // packs reading a file right now: not to be unloaded
    private let maxLoaded = 3                  // ~46 MB of RAM each
    private var threads: UInt32 = 4

    static let modelsDir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ovoz/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// A pack's model file: downloaded, else shipped in the app.
    static func file(_ pack: String) -> URL? {
        let dl = modelsDir.appendingPathComponent(pack + ".tzf")
        if FileManager.default.fileExists(atPath: dl.path) { return dl }
        return Bundle.main.url(forResource: pack, withExtension: "tzf")
    }
    static func isInstalled(_ pack: String) -> Bool { file(pack) != nil }

    /// Loads VAD, paragraphing and language ID. Call on `queue`.
    func setup() throws {
        func res(_ name: String) throws -> Data {
            guard let url = Bundle.main.url(forResource: name, withExtension: nil) else { throw OvozError(L("Ovoz fayllari yetishmayapti. Uni qayta o‘rnating.", "Не хватает файлов Ovoz. Переустановите его.", "Some of Ovoz’s files are missing. Install it again.")) }
            return try Data(contentsOf: url, options: .alwaysMapped)
        }
        vad = try res("silero_vad.onnx")
        para = try res("tinypar.tpar")
        var size = MemoryLayout<UInt32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &threads, &size, nil, 0)
        let l = try res("tinylid.bin")
        lid = l.withUnsafeBytes { tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        guard let lid else { throw OvozError(L("Ovoz fayllari buzilgan. Uni qayta o‘rnating.", "Файлы Ovoz повреждены. Переустановите его.", "Ovoz’s files are damaged. Install it again.")) }
        _ = vad.withUnsafeBytes { tinylid_set_vad(lid, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        tinylid_set_threads(lid, threads)
    }

    /// The loaded models of a pack, loading it (and unloading the least recently used) when needed. Call on `queue`.
    func models(_ pack: String) throws -> OpaquePointer {
        recent.removeAll { $0 == pack }
        recent.append(pack)
        if let m = loaded[pack] { return m }
        guard let url = Engine.file(pack) else {
            recent.removeLast()
            throw OvozError(L("Bu til hali yuklab olinmagan", "Этот язык ещё не скачан", "This language isn’t downloaded yet"))
        }
        let asr = try Data(contentsOf: url, options: .alwaysMapped)
        var err = [CChar](repeating: 0, count: 256)
        let m = asr.withUnsafeBytes { a in vad.withUnsafeBytes { v in
            tinyasr_load(a.bindMemory(to: UInt8.self).baseAddress, a.count,
                         v.bindMemory(to: UInt8.self).baseAddress, v.count, &err, err.count)
        } }
        guard let m else { recent.removeLast(); throw OvozError(L("Til fayli ochilmadi", "Не удалось открыть файл языка", "Can’t open the language file") + ": \(pack), \(String(cString: err))") }
        _ = para.withUnsafeBytes { tinyasr_set_para(m, $0.bindMemory(to: UInt8.self).baseAddress, $0.count, &err, err.count) }
        tinyasr_set_threads(m, threads)
        loaded[pack] = m
        while loaded.count > maxLoaded, let old = recent.first(where: { $0 != pack && loaded[$0] != nil && inUse[$0, default: 0] == 0 }) {
            tinyasr_free(loaded.removeValue(forKey: old))
            recent.removeAll { $0 == old }
        }
        return m
    }

    /// A pack's own language codes, in its order ("en", "uz-Latn", "uz-Cyrl", ...). Call on `queue`.
    func codes(_ pack: String) -> [String] {
        guard let m = try? models(pack) else { return [] }
        return (0..<tinyasr_lang_count(m)).compactMap { tinyasr_lang(m, $0).map { String(cString: $0) } }
    }

    /// The model codes to run for the chosen languages in one pack: each base mapped to its chosen variant.
    func target(pack: String, bases: [String], variants: [String: String]) -> Target {
        let all = codes(pack)
        let langs = bases.compactMap { b in
            variants[b].flatMap { all.contains($0) ? $0 : nil } ?? all.first { Catalog.base($0) == b }
        }
        return Target(pack: pack, langs: langs.joined(separator: ","))
    }

    /// The chosen language heard most likely in pcm (the first 30 s of its speech). Call on `queue`.
    func detect(_ pcm: [Float], among bases: [String]) -> String? {
        guard let lid, !pcm.isEmpty, let first = bases.first else { return bases.first }
        if bases.count == 1 { return first }
        var speech = [Float](repeating: 0, count: pcm.count)
        var n = Int(tinylid_speech(lid, pcm, pcm.count, &speech))
        if n < 8000 { speech = pcm; n = pcm.count }  // under 0.5 s of speech found: hear everything
        let k = Int(tinylid_num_languages(lid))
        var probs = [Float](repeating: 0, count: k), limited = probs
        guard tinylid_predict_parallel(lid, speech, n, 16000, 0, &probs) == 0 else { return first }
        tinylid_restrict(lid, probs, bases.joined(separator: ","), &limited)
        var best: (String, Float) = (first, -1)
        for i in 0..<k {
            let code = Catalog.base(String(cString: tinylid_language(lid, UInt32(i))))
            let b = code == "nb" || code == "nn" ? "no" : code
            if bases.contains(b), limited[i] > best.1 { best = (b, limited[i]) }
        }
        return best.0
    }

    /// Full-context pass over a whole recording. Call on `queue`.
    func transcribe(_ pcm: [Float], _ t: Target) throws -> [Word] { read(try models(t.pack), pcm, t) { _ in true } }

    /// The same for a long recording, on the caller's thread, so dictation goes on meanwhile (the library lets several
    /// sessions share a model). `go` hears the progress and returns false to stop. Never call on `queue`.
    func transcribeFile(_ pcm: [Float], _ t: Target, go: (Float) -> Bool) throws -> [Word] {
        let m = try queue.sync { let m = try models(t.pack); inUse[t.pack, default: 0] += 1; return m }
        defer { queue.sync { inUse[t.pack]! -= 1 } }
        return read(m, pcm, t, go)
    }

    private func read(_ m: OpaquePointer, _ pcm: [Float], _ t: Target, _ go: (Float) -> Bool) -> [Word] {
        guard !pcm.isEmpty else { return [] }
        let padded = leadIn + pcm
        let f = tinyasr_file_new(m, padded, padded.count, t.langs, 0)
        defer { tinyasr_file_free(f) }
        var words: [Word] = []
        let shift = Double(leadIn.count) / 16000
        while let p = tinyasr_file_next(f) {
            words += parseWords(parseJSON(p)).map {
                Word(text: $0.text, start: max(0, $0.start - shift), end: max(0, $0.end - shift), join: $0.join)
            }
            if !go(tinyasr_file_progress(f)) { break }
        }
        return words
    }

    /// Streaming recognition in one target. Call on `queue`.
    func session(_ t: Target) throws -> LiveSession {
        let m = try models(t.pack)
        guard let s = tinyasr_session_new(m, t.langs, nil, nil, 0, 0) else { throw OvozError(L("Nutqni tanish boshlanmadi", "Не удалось начать распознавание", "Can’t start recognition")) }
        let live = LiveSession(s, target: t)
        live.push(leadIn)
        return live
    }
}

/// Streaming recognition: live preview while speaking, final text at finish. Use on Engine.queue only.
final class LiveSession {
    private let s: OpaquePointer
    let target: Target
    private(set) var committed: [Word] = []
    private var partial: [Word] = []

    init(_ s: OpaquePointer, target: Target) { self.s = s; self.target = target }
    deinit { tinyasr_session_free(s) }

    var preview: String { joinWords(committed + partial) }
    /// The model language it currently recognizes in (several languages: it switches by itself).
    var language: String { tinyasr_session_lang(s).map { String(cString: $0) } ?? target.langs }

    func push(_ pcm: [Float]) { apply(tinyasr_session_push(s, pcm, pcm.count)) }

    func finish() -> [Word] {
        apply(tinyasr_session_finish(s))
        return committed
    }

    private func apply(_ p: UnsafePointer<CChar>?) {
        for e in parseJSON(p) as? [[String: Any]] ?? [] {
            switch e["type"] as? String {
            case "commit": committed += parseWords(e["words"]); partial = []
            case "replace": committed = parseWords(e["words"]); partial = []
            case "partial": partial = parseWords(e["open"]) + parseWords(e["tail"])
            default: break
            }
        }
    }
}

/// SubRip subtitles from timed words: a cue ends at a sentence end, past 42 characters, or after 5 s.
func srt(_ words: [Word]) -> String {
    func ts(_ t: Double) -> String {
        let ms = Int((t * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
    var out = "", cue: [Word] = [], n = 0
    func flush() {
        guard let a = cue.first, let b = cue.last else { return }
        n += 1
        out += "\(n)\n\(ts(a.start)) --> \(ts(b.end))\n\(joinWords(cue))\n\n"
        cue = []
    }
    for w in words where !w.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        if let a = cue.first, joinWords(cue + [w]).count > 42 || w.end - a.start > 5 { flush() }
        cue.append(w)
        if let c = w.text.last, ".?!…。？！".contains(c) { flush() }
    }
    flush()
    return out
}

/// Downloads language packs from the tinyasr repository into Engine.modelsDir.
final class Downloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published private(set) var progress: [String: Double] = [:]   // pack → 0...1 while downloading
    @Published private(set) var failed: [String: String] = [:]
    private var tasks: [Int: String] = [:]
    private var unpacking = Set<String>()
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
    var onInstalled: ((String) -> Void)?

    func download(_ pack: String) {
        guard progress[pack] == nil, !Engine.isInstalled(pack) else { return }
        failed[pack] = nil
        progress[pack] = 0
        let t = session.downloadTask(with: Catalog.url(pack + ".tzf"))
        tasks[t.taskIdentifier] = pack
        t.resume()
    }

    /// Only downloaded packs can be removed; the ones shipped in the app stay.
    func remove(_ pack: String) {
        try? FileManager.default.removeItem(at: Engine.modelsDir.appendingPathComponent(pack + ".tzf"))
        objectWillChange.send()
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        guard let pack = tasks[t.taskIdentifier] else { return }
        let total = e > 0 ? Double(e) : Double(Catalog.packs[pack] ?? 1)
        progress[pack] = min(0.99, Double(w) / total)
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo loc: URL) {
        guard let pack = tasks[t.taskIdentifier] else { return }
        let gz = Engine.modelsDir.appendingPathComponent(pack + ".tzf.gz.part")
        try? FileManager.default.removeItem(at: gz)
        do {
            if let http = t.response as? HTTPURLResponse, http.statusCode != 200 { throw OvozError(L("Yuklab bo‘lmadi", "Не удалось скачать", "The download failed") + " (HTTP \(http.statusCode))") }
            try FileManager.default.moveItem(at: loc, to: gz)     // loc is deleted when this returns
        } catch {
            return fail(pack, error)
        }
        unpacking.insert(pack)
        // unpack off the main thread; into a temp file first, so a half-written model is never seen as installed
        DispatchQueue.global(qos: .utility).async {
            let part = Engine.modelsDir.appendingPathComponent(pack + ".tzf.part")
            var failure: Error?
            do {
                FileManager.default.createFile(atPath: part.path, contents: nil)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
                p.arguments = ["-c", gz.path]
                p.standardOutput = try FileHandle(forWritingTo: part)
                try p.run()
                p.waitUntilExit()
                guard p.terminationStatus == 0 else { throw OvozError(L("Yuklangan fayl buzilgan", "Скачанный файл повреждён", "The download was damaged")) }
                let dest = Engine.modelsDir.appendingPathComponent(pack + ".tzf")
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: part, to: dest)
            } catch {
                failure = error
                try? FileManager.default.removeItem(at: part)
            }
            try? FileManager.default.removeItem(at: gz)
            DispatchQueue.main.async {
                self.unpacking.remove(pack)
                if let failure { return self.fail(pack, failure) }
                self.progress[pack] = nil
                self.onInstalled?(pack)
            }
        }
    }

    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError error: Error?) {
        guard let pack = tasks.removeValue(forKey: t.taskIdentifier), !unpacking.contains(pack) else { return }
        if let error { fail(pack, error) } else if failed[pack] == nil { progress[pack] = nil }
    }

    private func fail(_ pack: String, _ error: Error) {
        progress[pack] = nil
        failed[pack] = error.localizedDescription
    }
}
