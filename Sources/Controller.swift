import AppKit
import AVFoundation
import Combine
import ServiceManagement
import UniformTypeIdentifiers

/// The dictation state machine: keys → recording → recognition → clean-up → text in the app you're in.
final class Controller: NSObject, ObservableObject, NSApplicationDelegate, NSMenuDelegate {
    let settings = Settings()
    let library = Library()
    let license = License()
    let downloader = Downloader()
    let asr = Engine()
    let recorder = Recorder()
    let voice = Voice()
    private(set) lazy var files = Files(asr: asr, library: library, settings: settings)
    private(set) lazy var pill = PillWindow(voice)
    let talk = TalkKeyMonitor()
    var item: NSStatusItem!
    private var bag = Set<AnyCancellable>()
    @Published var ready = false
    @Published var setupError: String?
    @Published var toggleTaken = false      // another app owns the shortcut
    @Published var pasteTaken = false

    enum Kind: Equatable { case hold, handsFree, command }
    enum Phase: Equatable { case idle, recording(Kind), working }
    @Published private(set) var phase = Phase.idle { didSet { updateIcon() } }
    @Published private(set) var talking = false      // shown to the user: a recording that's clearly not just a tap

    // the current recording; samples, live and checkAt belong to asr.queue
    private var samples: [Float] = []
    private var live: LiveSession?
    private var checkAt = 0                         // listen for the language again when this many samples are in
    private var heard = (language: "", since: Date())
    private var chosen: [String] = []
    private var startedAt = Date(), pressAt = Date(), lastTapUp = Date.distantPast
    private var appID: String?, appName = ""
    private var selection = ""
    private var unmute: (() -> Void)?
    private var revealWork: DispatchWorkItem?

    // MARK: launch

    func applicationDidFinishLaunching(_ n: Notification) {
        Theme.loadFont()
        library.prune(settings.keep)
        buildMainMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        updateIcon()

        pill.model.onTap = { [weak self] in self?.start(.handsFree) }
        pill.model.onStop = { [weak self] in self?.stop() }
        pill.model.onCancel = { [weak self] in self?.cancel() }

        talk.onDown = { [weak self] control in self?.talkDown(control: control) }
        talk.onUp = { [weak self] in self?.talkUp() }
        talk.onChord = { [weak self] in self?.chord() }

        settings.$talkKey.sink { [weak self] k in
            self?.talk.key = k
            self?.pill.model.key = k
        }.store(in: &bag)
        settings.$appearance.sink { NSApp.appearance = $0.ns }.store(in: &bag)
        settings.$tongue.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.buildMainMenu() } }.store(in: &bag)
        settings.$toggleKeys.combineLatest(settings.$pasteKeys).sink { [weak self] toggle, paste in
            Hotkeys.shared.unregister(.pasteLast)       // both together: one may have just given up the keys the other wants
            self?.toggleTaken = !Hotkeys.shared.register(.toggle, toggle) { self?.toggle() }
            self?.pasteTaken = !Hotkeys.shared.register(.pasteLast, paste) { self?.pasteLast() }
        }.store(in: &bag)
        settings.$keep.dropFirst().sink { [weak self] k in self?.library.prune(k) }.store(in: &bag)
        files.onDone = { [weak self] t in
            guard let self, self.phase == .idle, !NSApp.isActive else { return }
            self.pill.set(.done(L("Matn tayyor: ", "Текст готов: ", "Transcribed: ") + t.name), hideAfter: 2.5)
        }
        license.$active.removeDuplicates().dropFirst().filter { !$0 }.receive(on: DispatchQueue.main).sink { [weak self] _ in
            if self?.phase == .idle { self?.showLicense() }
        }.store(in: &bag)
        settings.$pill.sink { [weak self] p in
            self?.pill.model.showIdle = p == .always
            DispatchQueue.main.async { self?.pill.refreshVisibility() }
        }.store(in: &bag)
        // whatever languages are chosen get downloaded: nothing to set up by hand
        settings.$languages.sink { [weak self] langs in
            for l in langs { if let p = Catalog.language(l)?.pack { self?.downloader.download(p) } }
        }.store(in: &bag)
        downloader.onInstalled = { [weak self] pack in self?.warm(pack) }

        asr.queue.async {
            do {
                try self.asr.setup()
                DispatchQueue.main.async { self.ready = true }
            } catch {
                DispatchQueue.main.async { self.setupError = error.localizedDescription }
            }
        }
        if let first = settings.languages.first, let p = Catalog.language(first)?.pack { warm(p) }

        #if SNAPSHOT
        if let dir = ProcessInfo.processInfo.environment["OVOZ_SNAPSHOT"] { return Snapshot.run(self, to: dir) }
        #endif
        if settings.onboarded {
            talk.start()
            if !license.active { showLicense() }
        } else {
            showOnboarding()
        }
        license.watch()
    }

    /// Loads a pack ahead of time so the first dictation doesn't wait for it.
    func warm(_ pack: String) { asr.queue.async { _ = try? self.asr.models(pack) } }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showHub()
        return false
    }

    func updateIcon() {
        item?.button?.image = Mark.menuBar(active: phase != .idle)
        item?.button?.appearsDisabled = false
        item?.button?.toolTip = "Ovoz"
    }

    // MARK: keys

    func talkDown(control: Bool) {
        let now = Date()
        if case .recording(let k) = phase {
            if k == .handsFree { stop() }      // in hands-free, a press of the talk key finishes
            return
        }
        guard phase == .idle else { return }
        if now.timeIntervalSince(lastTapUp) < 0.4 {
            start(.handsFree)                  // second tap of a double tap
            return
        }
        pressAt = now
        start(control && settings.commandMode ? .command : .hold)
    }

    func talkUp() {
        guard case .recording(let k) = phase, k != .handsFree else { return }
        if Date().timeIntervalSince(pressAt) < 0.3 {
            // a tap, not a hold: maybe the first half of a double tap
            cancel(quiet: true)
            lastTapUp = Date()
        } else {
            stop()
        }
    }

    /// fn+arrow, ⌥+letter...: the user is using the key for something else.
    private func chord() {
        guard case .recording(let k) = phase, k != .handsFree, Date().timeIntervalSince(pressAt) < 1 else { return }
        cancel(quiet: true)
    }

    @objc func toggle() {
        switch phase {
        case .idle: start(.handsFree)
        case .recording: stop()
        case .working: break
        }
    }

    // MARK: recording

    func start(_ kind: Kind) {
        guard phase == .idle else { return }
        guard license.active else {
            // holding the key is also how people use fn for other things, so only a clear request opens the window
            return kind == .handsFree ? showLicense() : flash(L("Ovoz’ga kalit kerak", "Для Ovoz нужен ключ", "Ovoz needs a key"))
        }
        guard ready else { return flash(setupError ?? L("Ovoz ishga tushyapti…", "Ovoz запускается…", "Ovoz is starting…")) }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            return flash(L("Mikrofonga ruxsat bering: ", "Разрешите микрофон: ", "Allow the microphone: ") + MacWords.settings + " → " + MacWords.microphone)
        }
        chosen = settings.listening.filter { Catalog.language($0).map { Engine.isInstalled($0.pack) } ?? false }
        guard let first = chosen.first, let pack = Catalog.language(first)?.pack else {
            showLanguages()
            return flash(downloader.progress.isEmpty ? L("Avval til tanlang", "Сначала выберите язык", "Choose a language first")
                : L("Til hali yuklanyapti…", "Язык ещё скачивается…", "Your language is still downloading…"))
        }
        let front = NSWorkspace.shared.frontmostApplication
        appID = front?.bundleIdentifier
        appName = front?.localizedName ?? ""
        selection = ""

        let bases = chosen.filter { Catalog.language($0)?.pack == pack }
        let variants = settings.variants
        var failure: String?
        asr.queue.sync {
            samples = []
            checkAt = 24000
            do { live = try asr.session(asr.target(pack: pack, bases: bases, variants: variants)) }
            catch { failure = error.localizedDescription; live = nil }
        }
        if let failure { return flash(failure) }

        do {
            try recorder.start(deviceUID: settings.micUID.isEmpty ? nil : settings.micUID) { [weak self] pcm, rms in
                self?.audio(pcm, rms)
            }
        } catch {
            return flash(error.localizedDescription)
        }
        startedAt = Date()
        phase = .recording(kind)
        pill.model.preview = ""
        pill.model.language = ""
        heard = ("", Date())
        Hotkeys.shared.register(.cancel, key: 53, mods: 0) { [weak self] in self?.cancel() }   // esc

        // a hold shows itself only once it's clearly a hold, so a quick tap of fn doesn't flash anything
        let reveal = DispatchWorkItem { [weak self] in
            guard let self, case .recording = self.phase else { return }
            self.talking = true
            self.pill.set(.listening(handsFree: kind == .handsFree, command: kind == .command))
            if self.settings.sounds { Sound.start.play() }
            if self.settings.muteWhileDictating { self.unmute = AudioDevices.muteOutput() }
            // read only once it's clearly a hold, so a quick tap never sends ⌘C to the app
            if kind == .command { self.selection = Inserter.selectedText() }
        }
        revealWork = reveal
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .hold || kind == .command ? 0.3 : 0), execute: reveal)
    }

    /// Audio thread → asr.queue: keep the samples, stream them, and check the language after 1.5 s and, surer, after 4 s.
    private func audio(_ pcm: [Float], _ rms: Float) {
        asr.queue.async { [self] in
            samples += pcm
            live?.push(pcm)
            if samples.count >= checkAt {
                checkAt = checkAt == 24000 ? 64000 : .max
                switchLanguageIfNeeded()
            }
            let preview = live?.preview ?? "", sure = live.map { joinWords($0.committed).count } ?? 0
            let lang = checkAt > 24000 ? live.map { Catalog.base($0.language) } ?? "" : ""
            DispatchQueue.main.async {
                guard case .recording = self.phase else { return }
                if self.settings.livePreview { self.pill.model.preview = preview; self.pill.model.sure = min(sure, preview.count) }
                // named once it has held for half a second: at first the recognizer wavers
                if lang != self.heard.language { self.heard = (lang, Date()) }
                else if self.chosen.count > 1, !lang.isEmpty, Date().timeIntervalSince(self.heard.since) > 0.5 { self.pill.model.language = lang }
            }
        }
        DispatchQueue.main.async { if case .recording = self.phase { self.voice.hear(rms) } }
    }

    /// Several language packs chosen: the live session started in the first one's. When language ID hears another,
    /// restart streaming in that pack with everything heard so far. On asr.queue.
    private func switchLanguageIfNeeded() {
        guard let target = targetFor(samples), target.pack != live?.target.pack else { return }
        if let s = try? asr.session(target) {
            s.push(samples)
            live = s
        }
    }

    /// The target for audio among the chosen languages (only differs from the first pack's when several packs are chosen).
    private func targetFor(_ pcm: [Float]) -> Target? {
        let packs = Set(chosen.compactMap { Catalog.language($0)?.pack })
        guard packs.count > 1, let lang = asr.detect(pcm, among: chosen), let pack = Catalog.language(lang)?.pack else { return nil }
        let bases = chosen.filter { Catalog.language($0)?.pack == pack }
        return asr.target(pack: pack, bases: [lang] + bases.filter { $0 != lang }, variants: settings.variants)
    }

    private func endRecording() {
        revealWork?.cancel()
        recorder.stop()
        voice.hush()
        talking = false
        Hotkeys.shared.unregister(.cancel)
        unmute?()
        unmute = nil
    }

    func cancel(quiet: Bool = false) {
        guard case .recording = phase else { return }
        endRecording()
        asr.queue.async { self.live = nil; self.samples = [] }
        phase = .idle
        if quiet {
            pill.set(.idle)
        } else {
            if settings.sounds { Sound.cancel.play() }
            pill.set(.message(L("Bekor qilindi", "Отменено", "Cancelled")), hideAfter: 0.8)
        }
    }

    func stop() {
        guard case .recording(let kind) = phase else { return }
        endRecording()
        let duration = Date().timeIntervalSince(startedAt)
        phase = .working
        pill.set(.working)
        if settings.sounds { Sound.stop.play() }
        asr.queue.async { [self] in
            var words: [Word] = []
            var lang = live?.target.base ?? "en"
            var error: String?
            // final language check on the whole recording; re-run the full pass when the stream was in the wrong pack
            if let t = targetFor(samples), t.pack != live?.target.pack {
                lang = t.base
                do { words = try asr.transcribe(samples, t) } catch let e { error = e.localizedDescription }
            } else if let l = live {
                words = l.finish()
                lang = Catalog.base(l.language)
            }
            live = nil
            samples = []
            let raw = joinWords(words)
            DispatchQueue.main.async {
                if let error { return self.finish(message: error) }
                Task { @MainActor in await self.deliver(raw, lang: lang, kind: kind, duration: duration) }
            }
        }
    }

    // MARK: text out

    @MainActor
    private func deliver(_ raw: String, lang: String, kind: Kind, duration: Double) async {
        guard !raw.isEmpty else { return finish(message: L("Hech narsa eshitilmadi", "Ничего не слышно", "Didn’t catch that")) }
        let style = settings.style(for: settings.category(of: appID))
        let p = Pipeline(dictionary: library.dictionary, snippets: library.snippets, style: style,
                         removeFillers: settings.removeFillers, voiceCommands: settings.voiceCommands)

        if kind == .command {
            let instruction = p.clean(raw, lang: lang)
            do {
                let out = try await AI.command(instruction, selection: selection)
                Inserter.insert(out, restoreClipboard: settings.restoreClipboard)
                library.add(HistoryEntry(text: out, raw: "⌘ " + instruction, language: lang, app: appName, bundle: appID, duration: duration), keep: settings.keep)
                return finish(done: selection.isEmpty ? L("Yozildi", "Написано", "Written") : L("O‘zgartirildi", "Изменено", "Edited"))
            } catch {
                return finish(message: error.localizedDescription)
            }
        }

        var text = p.clean(raw, lang: lang)
        if settings.aiPolish, let polished = await AI.polish(text, lang: lang) { text = polished }
        text = p.finish(text, lang: lang)
        guard !text.isEmpty else { return finish(message: L("Hech narsa eshitilmadi", "Ничего не слышно", "Didn’t catch that")) }
        library.add(HistoryEntry(text: text, raw: raw, language: lang, app: appName, bundle: appID, duration: duration), keep: settings.keep)
        // Ovoz's own window is in front and no text field is waiting: the history is where it goes, or the clipboard when that's off
        if NSApp.isActive, !(NSApp.keyWindow?.firstResponder is NSTextView) {
            guard settings.keep == .never else { return finish(done: L("Tarixga yozildi", "Записано в историю", "Saved to history")) }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            return finish(done: L("Nusxalandi", "Скопировано", "Copied"))
        }
        let typed = settings.smartSpacing ? Pipeline.fit(text, after: Inserter.textBeforeCursor(), style: style) : text
        if Inserter.insert(typed, restoreClipboard: settings.restoreClipboard) {
            finish(done: "")
        } else {
            finish(message: L("Nusxalandi. ⌘V bilan qo‘ying", "Скопировано. Вставьте: ⌘V", "Copied. Press ⌘V to paste"))
        }
    }

    private func finish(done: String? = nil, message: String? = nil) {
        phase = .idle
        if let message { pill.set(.message(message), hideAfter: 2.5) }
        else if let done { pill.set(.done(done), hideAfter: done.isEmpty ? 0.7 : 1.2) }
        else { pill.set(.idle) }
    }

    func flash(_ message: String) { pill.set(.message(message), hideAfter: 2.5) }

    @objc func pasteLast() {
        guard let t = library.last else { return flash(L("Hali hech narsa aytilmagan", "Пока ничего не надиктовано", "Nothing dictated yet")) }
        let typed = settings.smartSpacing ? Pipeline.fit(t, after: Inserter.textBeforeCursor(), style: .formal) : t
        if !Inserter.insert(typed, restoreClipboard: settings.restoreClipboard) { flash(L("Nusxalandi. ⌘V bilan qo‘ying", "Скопировано. Вставьте: ⌘V", "Copied. Press ⌘V to paste")) }
    }

    // MARK: files

    @objc func transcribeFiles() {
        guard license.active else { return showLicense() }
        HubWindow.show(self, page: .files)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie, .audiovisualContent]
        panel.allowsMultipleSelection = true
        panel.message = L("Matn va subtitr shu fayl yoniga saqlanadi.", "Текст и субтитры сохранятся рядом с файлом.", "The text and subtitles are saved next to the file.")
        if panel.runModal() == .OK { files.add(panel.urls) }
    }

    func applicationWillTerminate(_ n: Notification) { library.flush() }

    // MARK: login item

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }
}

/// Short, quiet system sounds (no bundled audio).
enum Sound: String {
    case start = "Tink", stop = "Pop", cancel = "Bottle"
    func play() {
        guard let s = NSSound(named: rawValue)?.copy() as? NSSound else { return }
        s.volume = 0.25
        s.play()
    }
}
