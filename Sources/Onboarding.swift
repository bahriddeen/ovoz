import AppKit
import Combine
import SwiftUI

/// First launch, one thing per screen: what it does, the key you bought, your languages, the two permissions macOS requires, the key, and a
/// real try. On the cloth lies what the screen is about; it answers as soon as something changes.
final class OnboardingWindow: NSObject, NSWindowDelegate {
    private static var current: OnboardingWindow?
    static var isOpen: Bool { current != nil }
    private let window: NSWindow
    private let c: Controller

    @discardableResult
    static func show(_ c: Controller, at step: OnboardingView.Step = .welcome) -> NSWindow {
        if current == nil { current = OnboardingWindow(c, step) }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let w = current!.window, opening = !w.isVisible
        w.makeKeyAndOrderFront(nil)
        if opening, step != .practice { DispatchQueue.main.async { w.makeFirstResponder(nil) } }
        return w
    }

    private init(_ c: Controller, _ step: OnboardingView.Step) {
        self.c = c
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.title = "Ovoz"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(Theme.cloth)
        window.center()
        window.delegate = self
        let host = NSHostingView(rootView: OnboardingView(c: c, settings: c.settings, downloader: c.downloader, license: c.license, step: step, alone: step == .license && c.settings.onboarded && Permission.typing, close: { [weak self] in self?.window.close() }))
        host.sizingOptions = []
        window.contentView = host
    }

    func windowWillClose(_ n: Notification) {
        c.settings.onboarded = true
        c.talk.start()
        window.contentView = nil            // stops its timer and microphone
        OnboardingWindow.current = nil
        if !HubWindow.isOpen { NSApp.setActivationPolicy(.accessory) }
    }
}

struct OnboardingView: View {
    @ObservedObject var c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var downloader: Downloader
    @ObservedObject var license: License
    @State var step: Step
    var alone = false           // only the key is missing: everything else was set up before
    let close: () -> Void

    enum Step: Int, CaseIterable { case welcome, license, languages, microphone, typing, key, practice }
    @State private var mic = Permission.microphone
    @State private var typing = Permission.typing
    @State private var fnConflict = FnKey.conflicts
    @State private var heard = 0                // chunks of clear speech the microphone test caught
    @State private var pressed = false          // the talk key was tried
    @State private var recorder: Recorder?
    @State private var search = ""
    @State private var draft = ""
    @State private var sent: [String] = []
    @FocusState private var writing: Bool
    private let timer = Timer.publish(every: 0.8, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Cloth(voice: c.voice) { Weave(eye: CGPoint(x: 186, y: $0.height / 2), first: 128, gap: 96, thick: 56) }
            HStack(spacing: 0) {
                ZStack { object.transition(.scale(scale: 0.8).combined(with: .opacity)) }.frame(width: 372).frame(maxHeight: .infinity)
                paper
                    .background(Theme.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: Color(0x280500).opacity(0.35), radius: 9, y: 3)
                    .padding([.top, .trailing, .bottom], 8)
            }
        }
        .ignoresSafeArea()
        .font(.ovoz(14)).foregroundStyle(Theme.ink).tint(Theme.accent)
        .environment(\.locale, settings.tongue.locale)
        .onReceive(timer) { _ in look() }
        .onAppear { enter() }
        .onChange(of: step) { enter() }
        .onChange(of: license.active) { if step == .license, license.active, !alone { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if step == .license { move(1) } } } }
        .onChange(of: c.phase) { if step == .key, c.phase != .idle { pressed = true } }
        .onDisappear(perform: stopListening)
    }

    // MARK: on the cloth

    @ViewBuilder private var object: some View {
        switch step {
        case .welcome: SpeakingMark().frame(width: 150, height: 150)
        case .license:
            Group { if license.active { Check().scaleEffect(7) } else { Image(systemName: "key.fill").resizable().scaledToFit() } }
                .foregroundStyle(.white).frame(width: 112, height: 112).accessibilityHidden(true)
        case .languages:
            VStack(spacing: 9) {
                ForEach(settings.languages.prefix(4), id: \.self) { LanguageChip(code: $0, settings: settings, downloader: downloader).transition(.scale(scale: 0.7).combined(with: .opacity)) }
                if settings.languages.count > 4 { Text("+\(settings.languages.count - 4)").font(.ovoz(17, .bold)).foregroundStyle(.white) }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.8), value: settings.languages)
        case .microphone: Wave(voice: c.voice, bars: 13, bar: 8, gap: 6, high: 130).foregroundStyle(.white)
        case .typing: PermissionPicture(on: typing)
        case .key, .practice: TalkKeyFace(key: settings.talkKey, size: 142, down: c.phase != .idle)
        }
    }

    // MARK: on the paper

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .license: licence
                case .languages: languages
                case .microphone: microphone
                case .typing: accessibility
                case .key: key
                case .practice: practice
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.opacity)
            footer
        }
        .padding(.horizontal, 42).padding(.top, 58).padding(.bottom, 30)
    }

    private func head(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).heading(32).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(text).font(.ovoz(15)).foregroundStyle(Theme.muted).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 30) {
            head(L("Gapiring, Ovoz yozadi", "Говорите, Ovoz напишет", "Speak, and Ovoz types"),
                 L("Istalgan ilovada bitta tugmani bosib turing va gapiring. Matn kursor turgan joyga yoziladi. Internet kerak emas: ovozingiz shu Mac’da qoladi.",
                   "В любом приложении удерживайте одну клавишу и говорите. Текст появится там, где стоит курсор. Интернет не нужен: ваш голос остаётся на этом Mac.",
                   "In any app, hold one key and speak. The text appears where your cursor is. No internet needed: your voice stays on this Mac."))
            Labeled(L("Ilova tili", "Язык приложения", "App language")) { Choice(options: Tongue.allCases.map { ($0, $0.name) }, value: $settings.tongue) }
        }
    }

    private var licence: some View {
        VStack(alignment: .leading, spacing: 26) {
            head(L("Kalitingizni kiriting", "Введите ваш ключ", "Enter your key"),
                 L("U xariddan keyin emailingizga kelgan. Internet faqat shu yerda bir marta kerak, keyin Ovoz internetsiz ishlaydi.",
                   "Он пришёл вам на почту после покупки. Интернет нужен один раз, чтобы его проверить, дальше Ovoz работает без него.",
                   "It came to your email after you paid. The internet is needed once, to check it. After that Ovoz works without it."))
            if license.active { Done(L("Ovoz ochildi. Rahmat!", "Ovoz открыт. Спасибо!", "Ovoz is unlocked. Thank you!")) } else { LicenseForm(license: license) }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: license.active)
    }

    private var languages: some View {
        VStack(alignment: .leading, spacing: 20) {
            head(L("Qaysi tillarda gapirasiz?", "На каких языках вы говорите?", "Which languages do you speak?"),
                 L("Ovoz ularni o‘zi ajratadi. Keyin ham qo‘shsa bo‘ladi.", "Ovoz различает их сам. Добавить можно и потом.", "Ovoz tells them apart by itself. You can add more later."))
            Field(prompt: L("Boshqa tilni qidirish", "Найти другой язык", "Find another language"), text: $search, symbol: "magnifyingglass")
            ScrollView {
                LanguageCloud(settings: settings, search: $search).padding(.vertical, 2).padding(.bottom, 24)
                    .animation(.spring(response: 0.34, dampingFraction: 0.85), value: settings.languages)
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        }
    }

    private var microphone: some View {
        VStack(alignment: .leading, spacing: 26) {
            head(L("Ovoz sizni eshitsin", "Пусть Ovoz вас услышит", "Let Ovoz hear you"),
                 L("U faqat tugmani bosib turganingizda eshitadi. Yozuv hech qayerga yuborilmaydi.", "Он слушает, только пока вы удерживаете клавишу. Запись никуда не отправляется.", "It listens only while you hold the key. The sound is never sent anywhere."))
            if !mic {
                Button(L("Mikrofonga ruxsat berish", "Разрешить микрофон", "Allow the microphone")) { Permission.askMicrophone { mic = $0; if $0 { listen() } } }.buttonStyle(Cap())
            } else if heard < 6 {
                Text(L("Biror narsa ayting…", "Скажите что-нибудь…", "Say something…")).font(.ovoz(17, .bold))
            } else {
                Done(L("Sizni yaxshi eshityapman", "Слышу вас хорошо", "I can hear you well"))
            }
        }
    }

    private var accessibility: some View {
        VStack(alignment: .leading, spacing: 26) {
            head(L("Ovoz siz uchun yozsin", "Пусть Ovoz печатает за вас", "Let Ovoz type for you"),
                 L("Ochiladigan “\(MacWords.accessibility)” ro‘yxatida Ovoz’ni yoqing. Shunda u tugmani sezadi va kursor turgan joyga yozadi.",
                   "В открывшемся списке «\(MacWords.accessibility)» включите Ovoz. Тогда он увидит нажатие и напечатает там, где стоит курсор.",
                   "Switch Ovoz on in the “\(MacWords.accessibility)” list that opens. Then it can notice the key and type where your cursor is."))
            if typing { Done(L("Ruxsat berildi", "Доступ есть", "Allowed")) }
            else { Button(L("Ro‘yxatni ochish", "Открыть список", "Open the list"), action: Permission.askTyping).buttonStyle(Cap()) }
        }
    }

    private var key: some View {
        VStack(alignment: .leading, spacing: 22) {
            head(L("Shu tugmani bosib turib gapirasiz", "Говорите, удерживая эту клавишу", "This is the key you hold"),
                 L("Hozir bosib ko‘ring. Boshqasi qulayroq bo‘lsa, uni tanlang.", "Попробуйте нажать. Если другая удобнее, выберите её.", "Try pressing it now. If another one suits you better, choose it."))
            Keyboard(key: $settings.talkKey, down: c.phase != .idle)
            if settings.talkKey == .fn && fnConflict { FnFix() }
            if pressed { Done(L("Ishlayapti", "Работает", "It works")) }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 18) {
            head(sent.isEmpty ? L("Gapirib javob yozing", "Ответьте голосом", "Answer by speaking") : L("Mana, bo‘ldi!", "Вот и всё!", "That’s all there is to it"),
                 sent.isEmpty ? L("Tugmani bosib turing, gapiring va qo‘yib yuboring.", "Удерживайте клавишу, говорите и отпустите.", "Hold the key, speak and let go.")
                 : L("Endi istalgan ilovada shunday yozasiz. Ovoz ekran tepasidagi belgida turadi.", "Теперь так можно писать в любом приложении. Ovoz живёт в строке меню.", "Now you can write like this in any app. Ovoz lives in the menu bar."))
            VStack(alignment: .leading, spacing: 8) {
                bubble(L("Salom! Bugun ishlar qalay?", "Привет! Как прошёл день?", "Hi! How was your day?"), mine: false)
                ForEach(sent.suffix(2), id: \.self) { bubble($0, mine: true) }
                if !sent.isEmpty { bubble(L("Voy, buncha tez yozding?", "Ого, как ты так быстро пишешь?", "Wow, how do you type so fast?"), mine: false) }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("", text: $draft, prompt: Text(L("Xabar", "Сообщение", "Message")).foregroundStyle(Theme.muted), axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(1...3).focused($writing).onSubmit(send)
                        .padding(.horizontal, 14).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
                        .accessibilityLabel(L("Xabar", "Сообщение", "Message"))
                    Button(action: send) { Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white).frame(width: 36, height: 36).background(Circle().fill(Theme.key)) }
                        .buttonStyle(.plain).opacity(draft.isEmpty ? 0.35 : 1).disabled(draft.isEmpty).accessibilityLabel(L("Yuborish", "Отправить", "Send"))
                }
            }
            .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(0xE9E4E2, dark: 0x2A1A18)))
            .padding(.bottom, 20)
            .animation(.spring(response: 0.34, dampingFraction: 0.82), value: sent)
        }
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(text).lineSpacing(2).foregroundStyle(mine ? .white : Theme.ink).padding(.horizontal, 14).padding(.vertical, 8)
            .background(UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: mine ? 17 : 5, bottomTrailingRadius: mine ? 5 : 17, topTrailingRadius: 17, style: .continuous).fill(mine ? Theme.key : Theme.paper))
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading).padding(mine ? .leading : .trailing, 40)
            .transition(.scale(scale: 0.8, anchor: mine ? .bottomTrailing : .bottomLeading).combined(with: .opacity))
    }

    private func send() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        sent.append(t)
        draft = ""
    }

    // MARK: getting around

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(alignment: .center, spacing: 5) {
                ForEach(Step.allCases, id: \.self) { s in Capsule().fill(s.rawValue <= step.rawValue ? Theme.voice : Theme.muted.opacity(0.35)).frame(width: 4.5, height: s == step ? 26 : 11) }
            }
            .frame(height: 26).opacity(alone ? 0 : 1).accessibilityHidden(alone)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("\(Step.allCases.count) qadamdan \(step.rawValue + 1)-si", "Шаг \(step.rawValue + 1) из \(Step.allCases.count)", "Step \(step.rawValue + 1) of \(Step.allCases.count)"))
            Spacer()
            if step != .welcome, !alone { Button(L("Orqaga", "Назад", "Back")) { move(-1) }.buttonStyle(Cap(kind: .line)) }
            if step == .license, !license.active {
                // nothing to skip to: Ovoz doesn’t work without the key
            } else if step == .practice || alone {
                Button(L("Tayyor", "Готово", "Done")) { close() }.buttonStyle(Cap())      // no Return here: it sends the message
            } else {
                Button(stepDone ? (step == .welcome ? L("Boshlash", "Начать", "Get started") : L("Davom etish", "Дальше", "Continue")) : L("Keyinroq", "Позже", "Later")) { move(1) }
                    .buttonStyle(Cap(kind: stepDone ? .solid : .line)).keyboardShortcut(.defaultAction)
            }
        }
    }

    private var stepDone: Bool { step == .microphone ? mic : step == .typing ? typing : true }

    private func move(_ d: Int) {
        guard let s = Step(rawValue: step.rawValue + d) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { step = s }
    }

    private func enter() {
        if step == .microphone && mic { listen() } else { stopListening() }
        if step == .practice { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { writing = true } }
    }

    /// Permissions change in System Settings, so look again often; move on by itself when one was just given.
    private func look() {
        let had = typing
        mic = Permission.microphone
        typing = Permission.typing
        fnConflict = FnKey.conflicts
        if typing { c.talk.start() }
        if step == .microphone, mic, recorder == nil { listen() }
        if step == .typing, typing, !had { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if step == .typing { move(1) } } }
    }

    private func listen() {
        guard recorder == nil, c.phase == .idle else { return }
        let r = Recorder()
        guard (try? r.start(deviceUID: settings.micUID.nonEmpty) { _, rms in
            DispatchQueue.main.async {
                guard recorder != nil else { return }
                c.voice.hear(rms)
                if rms > 0.012 { heard += 1 }
            }
        }) != nil else { return }
        recorder = r
    }
    private func stopListening() {
        guard let r = recorder else { return }
        recorder = nil
        r.stop()
        c.voice.hush()
    }
}

/// A step that's done.
private struct Done: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(spacing: 11) {
            Check().foregroundStyle(.white).frame(width: 30, height: 30).background(Circle().fill(Theme.key))
            Text(text).font(.ovoz(17, .bold)).tracking(-0.2)
        }
        .transition(.scale(scale: 0.85, anchor: .leading).combined(with: .opacity))
    }
}

/// The O of the icon, saying something.
private struct SpeakingMark: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
            Canvas { ctx, size in
                let t = time.date.timeIntervalSinceReferenceDate, side = size.width * 0.86, inset = (size.width - side) / 2
                for b in Mark.bars(side: side, active: false, bars: 7) {
                    // bars reach further out as the voice passes; the hole keeps its shape
                    let x = Double(b.midX / side), loud = still ? 0 : max(0, sin(t * 5.2 - abs(x - 0.5) * 7)) * (0.55 + 0.45 * sin(t * 1.7 + x * 9))
                    let grow = size.height * 0.085 * loud, up = b.minY < side / 2 ? grow : 0, down = b.maxY > side / 2 ? grow : 0
                    ctx.fill(Path(roundedRect: CGRect(x: b.minX + inset, y: b.minY + inset - up, width: b.width, height: b.height + up + down), cornerRadius: b.width / 2), with: .color(.white))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// What to look for in System Settings: Ovoz's row, with its switch going on.
private struct PermissionPicture: View {
    let on: Bool
    @State private var shown = false
    private let timer = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()
    var body: some View {
        HStack(spacing: 12) {
            if let icon = NSApp.applicationIconImage { Image(nsImage: icon).resizable().frame(width: 38, height: 38) }
            Text("Ovoz").font(.system(size: 16, weight: .medium)).foregroundStyle(Color(0x1B1B1D, dark: 0xF2F2F4))
            Spacer()
            Capsule().fill(shown || on ? Color(0x0A7AFF) : Color(0xD5D5D9, dark: 0x55555A)).frame(width: 44, height: 26)
                .overlay(alignment: shown || on ? .trailing : .leading) { Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1.5, y: 1).padding(2.5) }
        }
        .padding(.horizontal, 16).frame(width: 244, height: 66)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(0xFFFFFF, dark: 0x2A2A2D)).shadow(color: Color(0x280500).opacity(0.45), radius: 16, y: 10))
        .onReceive(timer) { _ in if !on { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { shown.toggle() } } }
        .accessibilityHidden(true)
    }
}
