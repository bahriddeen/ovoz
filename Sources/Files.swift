import Foundation

/// Turns recordings into text, one after another. Dictation keeps working meanwhile.
final class Files: ObservableObject {
    struct Job: Identifiable, Equatable {
        let id = UUID()
        let url: URL
        var progress = 0.0
        var error: String?
    }
    @Published private(set) var jobs: [Job] = []
    var onDone: ((Transcript) -> Void)?
    private let asr: Engine, library: Library, settings: Settings
    private let queue = DispatchQueue(label: "ovoz.files", qos: .userInitiated)
    private let lock = NSLock()
    private var dropped = Set<UUID>()
    private var chain: Task<Void, Never>?
    /// What's spoken in the recordings, or nil to let Ovoz hear it. Here and not on the page, so every way to add one follows it.
    var language: String? {
        get { spoken.flatMap { settings.languages.contains($0) ? $0 : nil } }
        set { spoken = newValue }
    }
    @Published private var spoken: String?

    init(asr: Engine, library: Library, settings: Settings) { self.asr = asr; self.library = library; self.settings = settings }

    func add(_ urls: [URL]) {
        let language = language
        for url in urls {
            let job = Job(url: url)
            jobs.append(job)
            chain = Task { @MainActor [chain] in
                await chain?.value
                await self.run(job, language)
            }
        }
    }

    /// Stops a recording that's being read or waiting, or clears one that failed.
    func drop(_ id: UUID) {
        lock.withLock { _ = dropped.insert(id) }
        jobs.removeAll { $0.id == id }
    }
    private func isDropped(_ id: UUID) -> Bool { lock.withLock { dropped.contains(id) } }

    @MainActor private func run(_ job: Job, _ language: String?) async {
        guard !isDropped(job.id) else { return }
        do {
            let langs = settings.languages.filter { Catalog.language($0).map { Engine.isInstalled($0.pack) } ?? false }
            guard let first = langs.first else { throw OvozError(L("Avval til tanlang", "Сначала выберите язык", "Choose a language first")) }
            let variants = settings.variants
            let pcm = try await decodeAudio(job.url)
            let (lang, words): (String, [Word]) = try await withCheckedThrowingContinuation { done in
                queue.async { [self] in
                    done.resume(with: Result {
                        // five minutes are plenty to tell the language, even after a long musical opening
                        let lang = language ?? asr.queue.sync { asr.detect(Array(pcm.prefix(16000 * 300)), among: langs) } ?? first
                        guard let pack = Catalog.language(lang)?.pack else { throw OvozError(lang) }
                        let target = asr.queue.sync { asr.target(pack: pack, bases: [lang], variants: variants) }
                        return (lang, try asr.transcribeFile(pcm, target) { p in
                            DispatchQueue.main.async { if let i = self.jobs.firstIndex(where: { $0.id == job.id }) { self.jobs[i].progress = Double(p) } }
                            return !self.isDropped(job.id)
                        })
                    })
                }
            }
            guard !isDropped(job.id) else { return }
            let text = joinWords(words)
            guard !text.isEmpty else { throw OvozError(L("Bu yozuvda gap topilmadi", "В этой записи нет речи", "There’s no speech in this recording")) }
            var t = Transcript(path: job.url.path, language: lang, seconds: Double(pcm.count) / 16000, text: text, srt: srt(words), saved: false)
            t.saved = Files.save(t)
            jobs.removeAll { $0.id == job.id }
            library.files.insert(t, at: 0)
            onDone?(t)
        } catch {
            // the system's own words ("Operation Stopped") say nothing about what to do
            let said = error as? OvozError ?? OvozError(L("Bu faylni ochib bo‘lmadi. Audio yoki video fayl tanlang.", "Не удалось открыть этот файл. Выберите аудио или видео.", "Can’t open this file. Choose audio or video."))
            if let i = jobs.firstIndex(where: { $0.id == job.id }) { jobs[i].error = said.localizedDescription }
        }
    }

    /// Writes "talk.txt" and "talk.srt" next to "talk.mp4", or "talk 2.txt"... when there is one: never over a file.
    static func save(_ t: Transcript) -> Bool {
        let base = URL(fileURLWithPath: t.path).deletingPathExtension()
        func free(_ ext: String) -> URL {
            var url = base.appendingPathExtension(ext), n = 2
            while FileManager.default.fileExists(atPath: url.path) { url = URL(fileURLWithPath: "\(base.path) \(n)").appendingPathExtension(ext); n += 1 }
            return url
        }
        do {
            try t.text.write(to: free("txt"), atomically: true, encoding: .utf8)
            try t.srt.write(to: free("srt"), atomically: true, encoding: .utf8)
            return true
        } catch { return false }
    }
}
