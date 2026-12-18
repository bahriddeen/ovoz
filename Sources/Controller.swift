import AppKit
import AVFoundation
import Combine
import ServiceManagement
import UniformTypeIdentifiers

/// The dictation state machine: keys → recording → recognition → clean-up → text in the app you're in.
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let settings = Settings()
    let library = Library()
    let downloader = Downloader()
    let asr = Engine()
    let recorder = Recorder()
    let pill = PillWindow()
    let talk = TalkKeyMonitor()
    private var item: NSStatusItem!
    private var bag = Set<AnyCancellable>()
    @Published var ready = false
    @Published var setupError: String?
    @Published var toggleTaken = false

    enum Kind: Equatable { case hold, handsFree, command }
    enum Phase: Equatable { case idle, recording(Kind), working }
    private(set) var phase = Phase.idle { didSet { updateIcon() } }

    // the current recording; samples, live and lidDone belong to asr.queue
    private var samples: [Float] = []
    private var live: LiveSession?
    private var lidDone = false
    private var chosen: [String] = []
    private var startedAt = Date(), pressAt = Date(), lastTapUp = Date.distantPast
    private var appID: String?, appName = ""
    private var selection = ""
    private var unmute: (() -> Void)?
    private var revealWork: DispatchWorkItem?

    // MARK: launch

    func applicationDidFinishLaunching(_ n: Notification) {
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
            self?.pill.model.hint = "Hold \(k.short) to dictate"
        }.store(in: &bag)
        settings.$appearance.sink { NSApp.appearance = $0.ns }.store(in: &bag)
        settings.$toggleCombo.sink { [weak self] c in
            self?.toggleTaken = !Hotkeys.shared.register(.toggle, c) { self?.toggle() }
        }.store(in: &bag)
        settings.$pasteLastCombo.sink { [weak self] c in
            Hotkeys.shared.register(.pasteLast, c) { self?.pasteLast() }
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
        } else {
            showOnboarding()
        }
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

    // MARK: menu bar

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, _ key: String = "", to m: NSMenu? = nil) -> NSMenuItem {
            let i = (m ?? menu).addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            return i
        }
        if let setupError { _ = add("⚠︎ \(setupError)", nil) }
        if !Inserter.trusted { _ = add("Finish setting up Ovoz…", #selector(showOnboarding)) }
        _ = add(phase == .idle ? "Start Dictating" : "Finish Dictating", #selector(toggle))
        _ = add("Paste Last Transcript", #selector(pasteLast))
        _ = add("Transcribe a Recording…", #selector(transcribeFiles))
        menu.addItem(.separator())
        let langs = NSMenu()
        for code in settings.languages {
            let l = Catalog.language(code)
            let it = add(l.map { "\($0.native) — \($0.name)" } ?? code, nil, to: langs)
            it.state = .on
        }
        langs.addItem(.separator())
        _ = add("Choose Languages…", #selector(showLanguages), to: langs)
        menu.setSubmenu(langs, for: add("Languages", nil))
        _ = add("Open Ovoz", #selector(showHub), "o")
        menu.addItem(.separator())
        _ = add("Quit Ovoz", #selector(quit), "q")
    }

    @objc func quit() { NSApp.terminate(nil) }
    @objc func showHub() { HubWindow.show(self, page: nil) }
    @objc func showLanguages() { HubWindow.show(self, page: .languages) }
    @objc func showOnboarding() { OnboardingWindow.show(self) }

    // MARK: keys

    private func talkDown(control: Bool) {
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

    private func talkUp() {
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
        guard ready else { return flash(setupError ?? "Starting up…") }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            return flash("Ovoz needs the microphone — allow it in System Settings")
        }
        chosen = settings.languages.filter { Catalog.language($0).map { Engine.isInstalled($0.pack) } ?? false }
        guard let first = chosen.first, let pack = Catalog.language(first)?.pack else {
            showLanguages()
            return flash(downloader.progress.isEmpty ? "Choose a language first" : "Your language is still downloading…")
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
            lidDone = false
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
        pill.model.language = chosen.count > 1 ? first : ""
        pill.model.levels = Array(repeating: 0, count: pill.model.levels.count)
        Hotkeys.shared.register(.cancel, key: 53, mods: 0) { [weak self] in self?.cancel() }   // esc

        // a hold shows itself only once it's clearly a hold, so a quick tap of fn doesn't flash anything
        let reveal = DispatchWorkItem { [weak self] in
            guard let self, case .recording = self.phase else { return }
            self.pill.set(.listening(handsFree: kind == .handsFree, command: kind == .command))
            if self.settings.sounds { Sound.start.play() }
            if self.settings.muteWhileDictating { self.unmute = AudioDevices.muteOutput() }
            // read only once it's clearly a hold, so a quick tap never sends ⌘C to the app
            if kind == .command { self.selection = Inserter.selectedText() }
        }
        revealWork = reveal
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .hold || kind == .command ? 0.3 : 0), execute: reveal)
    }

    /// Audio thread → asr.queue: keep the samples, stream them, and once 1.5 s are in, check the language.
    private func audio(_ pcm: [Float], _ rms: Float) {
        asr.queue.async { [self] in
            samples += pcm
            live?.push(pcm)
            if !lidDone, samples.count >= 24000 {
                lidDone = true
                switchLanguageIfNeeded()
            }
            let preview = live?.preview ?? ""
            let lang = live.map { Catalog.base($0.language) } ?? ""
            DispatchQueue.main.async {
                guard case .recording = self.phase else { return }
                if self.settings.livePreview { self.pill.model.preview = preview }
                if self.chosen.count > 1, !lang.isEmpty { self.pill.model.language = lang }
            }
        }
        DispatchQueue.main.async { self.pill.model.push(level: rms) }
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
            pill.set(.message("Cancelled"), hideAfter: 0.8)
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
        guard !raw.isEmpty else { return finish(message: "Didn’t catch that") }
        let category = AppCategory.of(bundleID: appID)
        let style = settings.style(for: category)
        let p = Pipeline(dictionary: library.dictionary, snippets: library.snippets, style: style,
                         removeFillers: settings.removeFillers, voiceCommands: settings.voiceCommands)

        if kind == .command {
            let instruction = p.clean(raw, lang: lang)
            do {
                let out = try await AI.command(instruction, selection: selection)
                Inserter.insert(out, restoreClipboard: settings.restoreClipboard)
                library.add(HistoryEntry(text: out, raw: "⌘ " + instruction, language: lang, app: appName, duration: duration))
                return finish(done: selection.isEmpty ? "Written" : "Edited")
            } catch {
                return finish(message: error.localizedDescription)
            }
        }

        var text = p.clean(raw, lang: lang)
        if settings.aiPolish, let polished = await AI.polish(text, lang: lang) { text = polished }
        text = p.finish(text)
        guard !text.isEmpty else { return finish(message: "Didn’t catch that") }
        library.add(HistoryEntry(text: text, raw: raw, language: lang, app: appName, duration: duration))
        let typed = settings.smartSpacing ? Pipeline.fit(text, after: Inserter.textBeforeCursor(), style: style) : text
        if Inserter.insert(typed, restoreClipboard: settings.restoreClipboard) {
            finish(done: "")
        } else {
            finish(message: "Copied. Press ⌘V to paste")
        }
    }

    private func finish(done: String? = nil, message: String? = nil) {
        phase = .idle
        if let message { pill.set(.message(message), hideAfter: 2.5) }
        else if let done { pill.set(.done(done), hideAfter: done.isEmpty ? 0.7 : 1.2) }
        else { pill.set(.idle) }
    }

    private func flash(_ message: String) { pill.set(.message(message), hideAfter: 2.5) }

    @objc func pasteLast() {
        guard let t = library.history.first?.text else { return flash("Nothing dictated yet") }
        let typed = settings.smartSpacing ? Pipeline.fit(t, after: Inserter.textBeforeCursor(), style: .formal) : t
        if !Inserter.insert(typed, restoreClipboard: settings.restoreClipboard) { flash("Copied — press ⌘V") }
    }

    // MARK: files

    @objc func transcribeFiles() {
        guard ready, phase == .idle else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie, .audiovisualContent]
        panel.allowsMultipleSelection = true
        panel.message = "Ovoz writes a text file and subtitles (.srt) next to each one."
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        transcribe(panel.urls)
    }

    func transcribe(_ urls: [URL]) {
        let langs = settings.languages.filter { Catalog.language($0).map { Engine.isInstalled($0.pack) } ?? false }
        guard let first = langs.first else { return flash("Choose a language first") }
        phase = .working
        let variants = settings.variants
        Task {
            var outputs: [URL] = []
            for (i, url) in urls.enumerated() {
                let name = url.lastPathComponent + (urls.count > 1 ? " (\(i + 1)/\(urls.count))" : "")
                await MainActor.run { self.pill.set(.message("Reading \(name)…")) }
                do {
                    let pcm = try await decodeAudio(url)
                    let words: [Word] = try await withCheckedThrowingContinuation { c in
                        asr.queue.async {
                            do {
                                let lang = self.asr.detect(pcm, among: langs) ?? first
                                guard let pack = Catalog.language(lang)?.pack else { throw OvozError("Unknown language \(lang)") }
                                let t = self.asr.target(pack: pack, bases: [lang], variants: variants)
                                c.resume(returning: try self.asr.transcribe(pcm, t) { p in
                                    DispatchQueue.main.async { self.pill.set(.message("Transcribing \(name) — \(Int(p * 100))%")) }
                                })
                            } catch { c.resume(throwing: error) }
                        }
                    }
                    let base = url.deletingPathExtension()
                    let txt = base.appendingPathExtension("txt")
                    try joinWords(words).write(to: txt, atomically: true, encoding: .utf8)
                    try srt(words).write(to: base.appendingPathExtension("srt"), atomically: true, encoding: .utf8)
                    outputs.append(txt)
                } catch {
                    let msg = error.localizedDescription
                    await MainActor.run { self.flash("\(url.lastPathComponent): \(msg)") }
                }
            }
            let done = outputs
            await MainActor.run {
                self.phase = .idle
                self.pill.set(.done(done.isEmpty ? "Nothing transcribed" : "Saved \(done.count) transcript\(done.count == 1 ? "" : "s")"), hideAfter: 2)
                if !done.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(done) }
            }
        }
    }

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
