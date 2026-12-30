import AppKit
import SwiftUI

/// Snapshot build only (Tests/snapshot.sh): shows each page and state with sample data and saves the windows as PNGs,
/// drawn by macOS itself (glass and shadows included), then quits. Needs no permission: an app may photograph itself.
enum Snapshot {
    struct Step { let name: String; var wait = 0.7; let window: () -> NSWindow?; let show: () -> Void }

    static func run(_ c: Controller, to dir: String) {
        let env = ProcessInfo.processInfo.environment
        precondition(env["CFFIXED_USER_HOME"] != nil, "run it through Tests/snapshot.sh: it fills the library with samples and must not touch the real one")
        let only = env["OVOZ_ONLY"].flatMap { try? NSRegularExpression(pattern: $0) }
        c.settings.tongue = Tongue(rawValue: env["OVOZ_TONGUE"] ?? "") ?? .uz
        c.settings.languages = ["uz", "ru", "en"]
        Recorder.fake = "silence"           // no such file, so the first setup hears nothing instead of the real microphone
        fill(c.library)
        c.license.pretend(true)
        let size = (env["OVOZ_SIZE"] ?? "1080x720").split(separator: "x").compactMap { Double($0) }
        let hub = { NSApp.windows.first { $0.frameAutosaveName == "OvozHub" } }
        var steps: [Step] = []
        for mode in [Appearance.light, .dark] {
            for p in Page.allCases {
                steps.append(Step(name: "\(mode.rawValue)-\(p.rawValue)", window: hub) {
                    c.settings.appearance = mode
                    HubWindow.show(c, page: p)
                    hub()?.setContentSize(NSSize(width: size[0], height: size[1]))
                })
            }
        }
        for mode in [Appearance.light, .dark] {
            for (name, share) in [("middle", 0.5), ("end", 1.0)] {
                steps.append(Step(name: "\(mode.rawValue)-settings-\(name)", window: hub) {
                    c.settings.appearance = mode
                    HubWindow.show(c, page: .settings)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { scroll(hub()?.contentView, share) }
                })
            }
            for s in OnboardingView.Step.allCases {
                for allowed in s == .microphone || s == .typing ? [true, false] : [true] {
                    var w: NSWindow?
                    steps.append(Step(name: "\(mode.rawValue)-first-\(s.rawValue)\(allowed ? "" : "-ask")", wait: 1.2, window: { w }) {
                        hub()?.orderOut(nil)
                        c.settings.appearance = mode
                        Permission.pretendNone = !allowed
                        w = OnboardingWindow.show(c, at: s)
                        if s == .microphone && allowed { talk(c.voice, 1.2) }
                    })
                    steps.append(Step(name: "close", wait: 0.05, window: { nil }) { w?.close(); Permission.pretendNone = false })
                }
            }
        }
        for (name, problem) in [("empty", nil), ("wrong", .unknown), ("full", .full), ("ended", .ended), ("offline", .unreachable)] as [(String, License.Answer?)] {
            var w: NSWindow?
            steps.append(Step(name: "key-\(name)", window: { w }) { hub()?.orderOut(nil); c.settings.appearance = .light; c.license.pretend(false, problem); w = OnboardingWindow.show(c, at: .license) })
            steps.append(Step(name: "close", wait: 0.05, window: { nil }) { w?.close(); c.license.pretend(true) })
        }
        extra(c, hub, &steps)
        steps = steps.filter { s in s.name == "close" || only.map { $0.firstMatch(in: s.name, range: NSRange(s.name.startIndex..., in: s.name)) != nil } ?? true }
        func next(_ i: Int) {
            guard i < steps.count else { NSApp.terminate(nil); return }
            steps[i].show()
            DispatchQueue.main.asyncAfter(deadline: .now() + steps[i].wait) {
                if let w = steps[i].window() { save(w, "\(dir)/\(steps[i].name).png") } else if steps[i].name != "close" { print("no window for", steps[i].name) }
                next(i + 1)
            }
        }
        next(0)
    }

    /// The pill in each state, over a bright and a dark ground.
    private static func extra(_ c: Controller, _ hub: @escaping () -> NSWindow?, _ steps: inout [Step]) {
        let long = "Assalomu alaykum, Dilnoza. Bugun soat uchda uchrashamiz, slaydlarni ham olib kelaman. Agar kech qolsam, boshlayveringlar, men yo‘lda telefon orqali qo‘shilaman va savollarga javob beraman."
        let states: [(String, () -> Void)] = [
            ("idle", { c.pill.set(.idle) }),
            ("listening", { c.pill.model.preview = ""; c.pill.model.language = "uz"; c.pill.set(.listening(handsFree: false, command: false)) }),
            ("words", { c.pill.model.preview = "Bugun soat uchda uchrashamiz"; c.pill.model.sure = 16; c.pill.model.language = "uz"; c.pill.set(.listening(handsFree: false, command: false)) }),
            ("handsfree", { c.pill.model.preview = long; c.pill.model.sure = 150; c.pill.model.language = "uz"; c.pill.set(.listening(handsFree: true, command: false)) }),
            ("command", { c.pill.model.preview = "Make this shorter"; c.pill.model.sure = 9; c.pill.model.language = "en"; c.pill.set(.listening(handsFree: false, command: true)) }),
            ("working", { c.pill.set(.working) }),
            ("done", { c.pill.set(.done("")) }),
            ("message", { c.pill.set(.message(L("Hech narsa eshitilmadi", "Ничего не слышно", "Didn’t catch that"))) }),
        ]
        let stage = NSWindow(contentRect: NSRect(origin: .zero, size: PillWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
        stage.isReleasedWhenClosed = false
        for (ground, color) in [("light", NSColor(0xF4F4F6)), ("dark", NSColor(0x20242C))] {
            for (name, show) in states {
                steps.append(Step(name: "pill-\(ground)-\(name)", wait: 0.75, window: { stage }) {
                    hub()?.orderOut(nil)
                    stage.backgroundColor = color
                    stage.contentView = NSHostingView(rootView: Text(long + " " + long + " " + long).font(.system(size: 13)).foregroundStyle(ground == "light" ? .black : .white).padding(20).frame(width: 580, height: 190))
                    c.pill.panel.addChildWindow(stage, ordered: .below)
                    show()
                    stage.setFrame(c.pill.panel.frame, display: true)
                    if case .listening = c.pill.model.phase { talk(c.voice, 0.7) }
                })
            }
        }
    }

    private static func scroll(_ v: NSView?, _ share: Double) {
        guard let v else { return }
        if let s = v as? NSScrollView, let d = s.documentView, d.frame.height > s.contentSize.height {
            s.contentView.scroll(to: NSPoint(x: 0, y: (d.frame.height - s.contentSize.height) * share)); s.reflectScrolledClipView(s.contentView)
        }
        v.subviews.forEach { scroll($0, share) }
    }

    /// Pretends someone is speaking.
    static func talk(_ v: Voice, _ seconds: Double) {
        for i in 0..<Int(seconds * 20) {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) / 20) { v.hear(Float(0.05 + 0.09 * abs(sin(Double(i) * 1.7)))) }
        }
    }

    private typealias Shot = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    private static func save(_ w: NSWindow, _ path: String) {
        // hidden from Swift since macOS 15, still there; for its own windows an app needs no permission
        let shot = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage"), to: Shot.self)
        let stage = w.styleMask.contains(.titled) ? nil : w.parent
        // a stage is photographed together with the pill above it
        let image = stage == nil ? shot(.null, 8, UInt32(w.windowNumber), 1 | 8)
            : shot(CGRect(x: w.frame.minX, y: NSScreen.screens[0].frame.height - w.frame.maxY, width: w.frame.width, height: w.frame.height), 1 << 1 | 8, UInt32(w.windowNumber), 8)
        guard let im = image?.takeRetainedValue() else { return print("no image of", path) }
        try? NSBitmapImageRep(cgImage: im).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    private static func fill(_ l: Library) {
        guard l.history.isEmpty else { return }
        let said: [(String, String, String, String, String)] = [
            ("uz", "Telegram", "ru.keepcoder.Telegram", "Dilnoza, bugun soat uchda uchrashamiz, slaydlarni ham olib kelaman", "Eee, Dilnoza, bugun soat uchda uchrashamiz, slaydlarni ham olib kelaman."),
            ("ru", "Mail", "com.apple.mail", "Добрый день! Отчёт почти готов, отправлю его сегодня до конца дня.", "Добрый день! Э, отчёт почти готов, отправлю его сегодня до конца дня."),
            ("en", "Notes", "com.apple.Notes", "Call the bank about the card.\nBook the dentist for Friday.", "Call the bank about the card. New line. Book the dentist for Friday."),
        ]
        for d in (0..<40).reversed() where d % 9 != 5 {
            for k in (0...(d * 7 % 4)).reversed() {
                let s = said[(d + k) % 3]
                l.add(HistoryEntry(date: Date().addingTimeInterval(-Double(d) * 86400 - Double(k) * 900 - 60), text: s.3, raw: s.4, language: s.0, app: s.1, bundle: s.2, duration: 5), keep: .forever)
            }
        }
        l.dictionary = [DictionaryEntry(word: "Dilnoza", heardAs: "dil noza"), DictionaryEntry(word: "Ovoz"), DictionaryEntry(word: "Toshkent", heardAs: "tashkent"), DictionaryEntry(word: "GitHub", heardAs: "git hub")]
        l.snippets = [Snippet(trigger: "mening pochtam", text: "aziz@example.uz"), Snippet(trigger: "imzo", text: "Hurmat bilan,\nAziz Karimov")]
        l.notes = [Note(text: "Yangi yil rejalari\n\nHar kuni ertalab yarim soat yurish. Oyiga ikkita kitob o‘qib chiqish."), Note(text: "Bozor\nNon, sut, ikki kilo olma")]
        l.files = [Transcript(path: "/tmp/intervyu.mp4", language: "uz", seconds: 754, text: "Assalomu alaykum. Bugun biz bilan suhbatga kelganingiz uchun rahmat. Avval o‘zingiz haqingizda gapirib bersangiz.", srt: "", saved: true)]
    }
}
