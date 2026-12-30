import AVFoundation
import Carbon.HIToolbox
import Combine
import SwiftUI

struct SettingsPage: View {
    @ObservedObject var c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    let hub: Hub
    @ObservedObject private var license: License
    @State private var mics: [InputDevice] = []
    @State private var login = false
    @State private var micOK = true
    @State private var axOK = true
    @State private var fnConflict = false
    @State private var shorter: Keep?           // asked to confirm: it would delete texts
    @State private var forgetting = false
    @State private var releasing = false
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    init(c: Controller, settings: Settings, library: Library, hub: Hub) { self.c = c; self.settings = settings; self.library = library; self.hub = hub; license = c.license }

    var body: some View {
        Sheet(title: Page.settings.name) {
            general
            keys
            writing
            sound
            privacy
            about
        }
        .onAppear { mics = AudioDevices.inputs(); login = c.launchAtLogin; look() }
        .onReceive(timer) { _ in look() }
        .confirmationDialog(L("\(count(library.expired(shorter ?? .forever), "ta matn", ("текст", "текста", "текстов"), ("text", "texts"))) o‘chirilsinmi?",
                              "Удалить \(count(library.expired(shorter ?? .forever), "", ("текст", "текста", "текстов"), ("", "")))?",
                              "Delete \(count(library.expired(shorter ?? .forever), "", ("", "", ""), ("text", "texts")))?"),
                            isPresented: Binding(get: { shorter != nil }, set: { if !$0 { shorter = nil } })) {
            Button(L("O‘chirish", "Удалить", "Delete"), role: .destructive) { if let k = shorter { settings.keep = k } }
            Button(L("Bekor", "Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Bu muddatdan eski matnlar tarixdan o‘chadi. Ularni qaytarib bo‘lmaydi.", "Тексты старше этого срока исчезнут из истории. Вернуть их нельзя.", "Texts older than that leave the history. They can’t be brought back."))
        }
        .confirmationDialog(L("Tarix butunlay o‘chirilsinmi?", "Удалить всю историю?", "Delete the whole history?"), isPresented: $forgetting) {
            Button(L("O‘chirish", "Удалить", "Delete"), role: .destructive) { library.forgetAll(); hub.say(L("Tarix o‘chirildi", "История удалена", "History deleted")) }
            Button(L("Bekor", "Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Aytilgan matnlar, yozuv matnlari va so‘zlar hisobi o‘chadi. Lug‘at, shablonlar va eslatmalar qoladi. Buni qaytarib bo‘lmaydi.",
                   "Исчезнут надиктованные тексты, тексты записей и счёт слов. Словарь, шаблоны и заметки останутся. Отменить это нельзя.",
                   "Your dictated texts, transcripts and word counts go. The dictionary, snippets and notes stay. This can’t be undone."))
        }
        .confirmationDialog(L("Kalit bo‘shatilsinmi?", "Освободить ключ?", "Free up the key?"), isPresented: $releasing) {
            Button(L("Bo‘shatish", "Освободить", "Free up")) { release() }
            Button(L("Bekor", "Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Ovoz shu Mac’da ishlamay qoladi, kalitni boshqa Mac’da ishlatsa bo‘ladi. Tarix va sozlamalar joyida qoladi.",
                   "Ovoz перестанет работать на этом Mac, а ключ можно будет ввести на другом. История и настройки останутся.",
                   "Ovoz stops working on this Mac and the key can be used on another one. Your history and settings stay."))
        }
    }

    // MARK: groups

    private var general: some View {
        Block(L("Umumiy", "Общие", "General")) {
            Row(L("Ilova tili", "Язык приложения", "App language")) { Choice(options: Tongue.allCases.map { ($0, $0.name) }, value: $settings.tongue) }
            Row(L("Ko‘rinish", "Оформление", "Appearance")) { Choice(options: Appearance.allCases.map { ($0, $0.title) }, value: $settings.appearance) }
            Row(L("Pastdagi kapsula", "Капсула внизу экрана", "The capsule at the bottom"), L("Bossangiz ham gapirish boshlanadi.", "По нажатию тоже начинается диктовка.", "Clicking it starts dictation too.")) {
                Choice(options: [(PillMode.always, L("Doim", "Всегда", "Always")), (.whileDictating, L("Gapirganda", "При диктовке", "While dictating"))], value: $settings.pill)
            }
            Row(L("So‘zlar gapirgan zahoti ko‘rinsin", "Показывать слова по ходу речи", "Show words as I speak"), on: $settings.livePreview)
            Row(L("Mac yonganda ochilsin", "Открывать при входе", "Open at login"), on: Binding(get: { login }, set: { c.launchAtLogin = $0; login = c.launchAtLogin }))
        }
    }

    private var keys: some View {
        Block(L("Tugmalar", "Клавиши", "Keys")) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Qaysi tugmani bosib turib gapirasiz?", "Какую клавишу удерживать?", "Which key do you hold to talk?")).font(.ovoz(14, .medium))
                Keyboard(key: $settings.talkKey, down: c.talking)
                if settings.talkKey == .fn && fnConflict { FnFix() }
            }
            .padding(.top, 13).padding(.bottom, 20).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            Row(L("Qo‘lni bo‘shatib gapirish", "Диктовка без рук", "Hands-free"), L("Tugmani ikki marta bosing yoki:", "Дважды нажмите клавишу или:", "Press the key twice, or:"), problem: c.toggleTaken ? Row<EmptyView>.taken : nil) {
                ShortcutField(value: $settings.toggleKeys, settings: settings)
            }
            Row(L("Oxirgi matnni yana qo‘yish", "Вставить последний текст ещё раз", "Paste the last text again"), problem: !c.pasteTaken ? nil : settings.pasteKeys != settings.toggleKeys ? Row<EmptyView>.taken
                : L("Bu tugmalar yuqoridagi amalga berilgan.", "Эти клавиши уже заданы строкой выше.", "These keys are already used for the action above.")) {
                ShortcutField(value: $settings.pasteKeys, settings: settings)
            }
            Row(L("Bekor qilish", "Отменить", "Cancel")) { Keycap(text: "esc", size: 12.5) }
        }
    }

    private var writing: some View {
        Block(L("Yozish", "Письмо", "Writing")) {
            Row(L("“Eee” va “mmm” olib tashlansin", "Убирать «эээ» и «ммм»", "Remove “um” and “uh”"), on: $settings.removeFillers)
            Row(L("Ovozli buyruqlar", "Голосовые команды", "Voice commands"), L("“yangi qator”, “yangi xatboshi”, “buni o‘chir”", "«новая строка», «новый абзац», «удали это»", "“new line”, “new paragraph”, “scratch that”"), on: $settings.voiceCommands)
            Row(L("Gap o‘rtasidan davom ettirish", "Продолжать с середины фразы", "Continue mid-sentence"), L("Bo‘sh joy va bosh harf kursor turgan joyga moslanadi.", "Пробел и заглавная буква подстроятся под место курсора.", "Spacing and capitals fit the place where the cursor is."), on: $settings.smartSpacing)
            Row(L("Apple Intelligence bilan silliqlash", "Шлифовать с Apple Intelligence", "Polish with Apple Intelligence"),
                AI.available ? L("“soat ikkida, yo‘q, uchda” → “soat uchda”. Faqat u biladigan tillarda.", "«в два, нет, в три» → «в три». Только для языков, которые она знает.", "“at two, no, three” → “at three”. Only in languages it knows.") : AI.unavailableReason, on: $settings.aiPolish)
                .disabled(!AI.available)
            Row(L("Belgilangan matnni ovoz bilan o‘zgartirish", "Менять выделенный текст голосом", "Edit the selection by voice"),
                AI.available ? L("Matnni belgilang, \(settings.talkKey.short) bilan ⌃ ni bosib turing va nima qilishni ayting.", "Выделите текст, удерживайте \(settings.talkKey.short) и ⌃ и скажите, что сделать.", "Select text, hold \(settings.talkKey.short) with ⌃ and say what to do.") : AI.unavailableReason, on: $settings.commandMode)
                .disabled(!AI.available)
        }
    }

    private var sound: some View {
        Block(L("Mikrofon va tovush", "Микрофон и звук", "Microphone and sound")) {
            Row(L("Mikrofon", "Микрофон", "Microphone")) {
                HStack(spacing: 8) {
                    MicTest(uid: settings.micUID, busy: c.phase != .idle)
                    Pick(options: [("", L("Mac tanlagani", "Как в системе", "The Mac’s choice"))] + mics.map { ($0.uid, $0.name) }, value: $settings.micUID)
                }
            }
            Row(L("Boshlanish va tugash tovushi", "Звук начала и конца", "Sounds at start and finish"), on: $settings.sounds)
            Row(L("Gapirganda musiqa jim bo‘lsin", "Глушить музыку при диктовке", "Mute music while dictating"), on: $settings.muteWhileDictating)
        }
    }

    private var privacy: some View {
        Block(L("Maxfiylik", "Приватность", "Privacy")) {
            Row(L("Tarix saqlansin", "Хранить историю", "Keep the history"), L("Faqat shu Mac’da saqlanadi.", "Она хранится только на этом Mac.", "It’s kept only on this Mac.")) {
                Pick(options: [(Keep.forever, L("Doim", "Всегда", "Always")), (.month, L("30 kun", "30 дней", "30 days")), (.week, L("7 kun", "7 дней", "7 days")), (.never, L("Saqlanmasin", "Не хранить", "Don’t keep"))],
                     value: Binding(get: { settings.keep }, set: { if library.expired($0) > 0 { shorter = $0 } else { settings.keep = $0 } }))
            }
            Row(L("Nusxalangan narsa joyiga qaytsin", "Возвращать то, что было скопировано", "Put back what was copied"), L("Ovoz matnni ⌘V orqali yozadi, keyin eski nusxani tiklaydi.", "Ovoz вставляет текст через ⌘V, а потом возвращает прежнюю копию.", "Ovoz types through ⌘V, then restores what you had copied."), on: $settings.restoreClipboard)
            Row(L("Mikrofonga ruxsat", "Доступ к микрофону", "Microphone access")) { permission(micOK) { Permission.askMicrophone { _ in look() } } }
            Row(L("Yozishga ruxsat", "Доступ к вводу", "Permission to type"), MacWords.accessibility) { permission(axOK, Permission.askTyping) }
            Row(L("Aytilganlarni o‘chirish", "Удалить надиктованное", "Delete what you’ve said")) {
                Button(L("Hammasini o‘chirish…", "Удалить всё…", "Delete everything…")) { forgetting = true }.buttonStyle(Cap(kind: .line, small: true)).disabled(library.history.isEmpty && library.files.isEmpty && library.days.isEmpty)
            }
        }
    }

    private var about: some View {
        Block(L("Ovoz haqida", "Об Ovoz", "About Ovoz"), last: true) {
            Row(L("Versiya ", "Версия ", "Version ") + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")) {
                Button(L("Yangisini ko‘rish", "Посмотреть новые", "See new versions")) { Site.open(Site.page("install")) }.buttonStyle(Cap(kind: .line, small: true))
            }
            Row(L("Kalit", "Ключ", "Key"), license.active ? "…" + license.key.suffix(4) : L("Ovoz kalitsiz ishlamaydi.", "Без ключа Ovoz не работает.", "Ovoz doesn’t work without one.")) {
                if license.active { Button(L("Kalitni bo‘shatish…", "Освободить ключ…", "Free up the key…")) { releasing = true }.buttonStyle(Cap(kind: .line, small: true)).disabled(license.busy) }
                else { Button(L("Kiritish", "Ввести", "Enter it")) { c.showLicense() }.buttonStyle(Cap(small: true)) }
            }
            Row(L("Birinchi sozlash", "Первая настройка", "First setup")) { Button(L("Qayta ochish", "Открыть снова", "Open again")) { c.showOnboarding() }.buttonStyle(Cap(kind: .line, small: true)) }
            HStack(spacing: 18) {
                link(L("Sayt", "Сайт", "Website"), Site.page())
                link(L("Savol yoki xato", "Вопрос или ошибка", "Question or problem"), Site.help)
                link(L("Kod (GPL-3.0)", "Код (GPL-3.0)", "Source (GPL-3.0)"), "https://github.com/bahriddeen/ovoz")
            }
            .padding(.top, 16)
            Text(L("Nutqni tinyasr taniydi. Shrift: Geologica.", "Речь распознаёт tinyasr. Шрифт: Geologica.", "Speech recognition by tinyasr. Typeface: Geologica.")).note(12.5).padding(.top, 8)
        }
    }

    // MARK: parts

    /// Permissions and the fn setting change in System Settings, so look again while the page is open.
    private func look() {
        micOK = Permission.microphone
        axOK = Permission.typing
        fnConflict = FnKey.conflicts
    }

    @ViewBuilder private func permission(_ ok: Bool, _ ask: @escaping () -> Void) -> some View {
        if ok {
            HStack(spacing: 6) { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)); Text(L("Berilgan", "Есть", "Allowed")).font(.ovoz(13, .semibold)) }.foregroundStyle(Theme.muted)
        } else {
            Button(L("Ruxsat berish", "Разрешить", "Allow"), action: ask).buttonStyle(Cap(small: true))
        }
    }

    private func release() {
        Task { @MainActor in
            if await !license.release() { hub.say(L("Bo‘lmadi. Internetni tekshiring", "Не получилось. Проверьте интернет", "That didn’t work. Check your internet")) }
        }
    }
    private func link(_ name: String, _ url: String) -> some View {
        Button(name) { Site.open(url) }.buttonStyle(.plain).font(.ovoz(13, .semibold)).foregroundStyle(Theme.accent).accessibilityAddTraits(.isLink)
    }
}

/// The two permissions macOS asks for, and the way to each.
enum Permission {
    #if SNAPSHOT
    static var pretendNone = false      // to photograph the first launch on a Mac that has allowed it already
    #else
    private static let pretendNone = false
    #endif
    static var microphone: Bool { !pretendNone && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var typing: Bool { !pretendNone && Inserter.trusted }

    /// macOS asks only once; after a "no" the switch is in System Settings.
    static func askMicrophone(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async {
                if !ok { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) }
                done(ok)
            }
        }
    }
    static func askTyping() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

/// A group of settings: its name on the left, the rows on the right.
private struct Block<C: View>: View {
    let name: String
    var last = false
    let rows: C
    init(_ name: String, last: Bool = false, @ViewBuilder rows: () -> C) { self.name = name; self.last = last; self.rows = rows() }
    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            Text(name).font(.ovoz(16, .bold)).tracking(-0.3).frame(width: 128, alignment: .leading).padding(.top, 13).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { rows }
        }
        .padding(.bottom, last ? 0 : 34)
    }
}

/// One setting: what it is, a few words more when they're needed, and its control.
private struct Row<C: View>: View {
    let name: String
    var more: String?
    var problem: String?
    var on: Binding<Bool>?
    let control: C?
    @Environment(\.isEnabled) private var enabled

    static var taken: String { L("Bu tugmalarni boshqa ilova band qilgan.", "Это сочетание занято другим приложением.", "Another app uses this shortcut.") }

    init(_ name: String, _ more: String? = nil, problem: String? = nil, @ViewBuilder control: () -> C) { self.name = name; self.more = more; self.problem = problem; self.control = control() }

    var body: some View {
        Group {
            if let on { Toggle(isOn: on) { label }.toggleStyle(Switch()) }
            else { HStack(spacing: 20) { label; Spacer(minLength: 0); control.environment(\.controlName, name).fixedSize(horizontal: true, vertical: false) } }
        }
        .padding(.vertical, 12).frame(minHeight: 54)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.ovoz(14, .medium)).opacity(enabled ? 1 : 0.5)
            if let problem { Text(problem).font(.ovoz(12.5, .medium)).foregroundStyle(Theme.accent) }
            else if let more { Text(more).note(12.5) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}

private extension Row where C == EmptyView {
    init(_ name: String, _ more: String? = nil, on: Binding<Bool>) { self.name = name; self.more = more; self.on = on; self.control = nil }
}

/// The two lowest rows of the Mac's keyboard. The keys that can be held to talk are lit; click one to choose it.
struct Keyboard: View {
    @Binding var key: TalkKey
    var down = false

    var body: some View {
        VStack(spacing: 5) {
            Shares(gap: 5) {
                dead("⇧", 2.3)
                ForEach(["Z", "X", "C", "V", "B", "N", "M", ",", ".", "/"], id: \.self) { dead($0, 1) }
                live(.rightShift, 2.3)
            }
            Shares(gap: 5) {
                live(.fn, 1)
                dead("⌃", 1); dead("⌥", 1); dead("⌘", 1.3)
                dead("", 5)
                live(.rightCommand, 1.3); live(.rightOption, 1); live(.rightControl, 1)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(0xD8D2D0, dark: 0x3A2B29)))
        .frame(maxWidth: 520)
        .accessibilityElement(children: .contain)
    }

    private func dead(_ s: String, _ w: CGFloat) -> some View { KeyFace(symbol: s, state: .dead).layoutValue(key: Shares.Share.self, value: w).accessibilityHidden(true) }
    private func live(_ k: TalkKey, _ w: CGFloat) -> some View {
        Button { withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { key = k } } label: { KeyFace(symbol: k.symbol, state: k == key ? .on(down: down) : .free) }
            .buttonStyle(.plain)
            .help(k == .rightControl ? L("Tashqi klaviaturada bor", "Есть на внешней клавиатуре", "On external keyboards") : k.short)
            .accessibilityLabel(k.short).accessibilityAddTraits(k == key ? .isSelected : [])
            .layoutValue(key: Shares.Share.self, value: w)
    }
}

/// A row whose views share its width by weight, like keys on a keyboard.
private struct Shares: Layout {
    struct Share: LayoutValueKey { static let defaultValue: CGFloat = 1 }
    let gap: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: proposal.width ?? 480, height: 38) }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let unit = (b.width - gap * CGFloat(subviews.count - 1)) / subviews.reduce(0) { $0 + $1[Share.self] }
        var x = b.minX
        for v in subviews {
            let w = unit * v[Share.self]
            v.place(at: CGPoint(x: x, y: b.minY), proposal: ProposedViewSize(width: w, height: b.height))
            x += w + gap
        }
    }
}

private struct KeyFace: View {
    enum State: Equatable { case dead, free, on(down: Bool) }
    let symbol: String
    let state: State
    @SwiftUI.State private var over = false

    var body: some View {
        let on = state != .dead && state != .free, r = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            r.fill(Color(on ? 0x6D100A : 0x0C0706)).offset(y: state == .on(down: true) ? 0.5 : 2)
            r.fill(Color(on ? 0xC9291D : over && state == .free ? 0x4A3734 : 0x2A1D1B))
                .overlay(r.strokeBorder(LinearGradient(colors: [.white.opacity(on ? 0.4 : 0.2), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            Text(symbol).font(.ovoz(12.5, .semibold)).foregroundStyle(.white.opacity(state == .dead ? 0.34 : 1))
        }
        .offset(y: state == .on(down: true) ? 1.5 : 0)
        .contentShape(Rectangle()).onHover { over = $0 }
        .animation(.easeOut(duration: 0.12), value: over)
    }
}

/// fn does something else in macOS too, until it's switched off there.
struct FnFix: View {
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("fn hozir ", "fn сейчас ", "fn also ") + FnKey.conflictName).font(.ovoz(13.5, .semibold))
                Text(L("Klaviatura sozlamalarida “\(MacWords.pressGlobe)” ni “\(MacWords.nothing)” qiling.", "В настройках клавиатуры выберите «\(MacWords.pressGlobe)»: «\(MacWords.nothing)».", "In Keyboard settings, set “\(MacWords.pressGlobe)” to “\(MacWords.nothing)”.")).note(12.5).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(L("Ochish", "Открыть", "Open")) { FnKey.openSettings() }.buttonStyle(Cap(small: true))
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: 520)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.soft))
    }
}

/// Shows a shortcut and records a new one: click, press the keys. esc keeps the old one, ⌫ switches it off.
private struct ShortcutField: View {
    @Environment(\.controlName) private var name
    @Binding var value: Shortcut?
    let settings: Settings
    @State private var monitor: Any?
    @State private var over = false

    var body: some View {
        HStack(spacing: 4) {
            Button { monitor == nil ? listen() : stop() } label: {
                HStack(spacing: 5) {
                    if monitor != nil { Text(L("Tugmalarni bosing", "Нажмите сочетание", "Press the keys")).font(.ovoz(12.5, .semibold)).foregroundStyle(Theme.accent).padding(.horizontal, 6) }
                    else if let v = value { ForEach(v.caps, id: \.self) { Keycap(text: $0, size: 12.5) } }
                    else { Text(L("Qo‘shish", "Задать", "Set")).font(.ovoz(12.5, .semibold)).padding(.horizontal, 6) }
                }
                .padding(.horizontal, 6).frame(minWidth: 60).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.soft).opacity(over || monitor != nil || value == nil ? 1 : 0))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2).opacity(monitor != nil ? 1 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { over = $0 }
            .help(L("O‘zgartirish uchun bosing. ⌫ o‘chiradi, esc bekor qiladi.", "Нажмите, чтобы изменить. ⌫ выключает, esc отменяет.", "Click to change. ⌫ switches it off, esc cancels."))
            .accessibilityLabel(name).accessibilityValue(value?.caps.joined(separator: " ") ?? L("o‘chiq", "выключено", "off"))
            if value != nil, monitor == nil { IconButton(symbol: "xmark", label: L("O‘chirib qo‘yish", "Выключить", "Switch off"), size: 9.5) { value = nil } }
        }
        .onDisappear(perform: stop)
    }

    private func listen() {
        // the current shortcuts must reach this field instead of working
        Hotkeys.shared.unregister(.toggle)
        Hotkeys.shared.unregister(.pasteLast)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { e in
            guard e.type == .keyDown else { stop(); return e }
            switch Shortcut.pressed(e) {
            case .cancel: stop()
            case .off: value = nil; stop()
            case .keys(let s): value = s; stop()
            case .incomplete: NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        let keys = settings.toggleKeys
        settings.toggleKeys = keys      // publishing it again registers both again
    }
}

extension Shortcut {
    enum Pressed: Equatable { case cancel, off, incomplete, keys(Shortcut) }

    /// A shortcut needs ⌘, ⌥ or ⌃ (or a function key): anything less would take a letter away from every app.
    static func pressed(_ e: NSEvent) -> Pressed {
        let f = e.modifierFlags.intersection([.command, .option, .control, .shift]), code = Int(e.keyCode)
        if f.isEmpty, code == kVK_Escape { return .cancel }
        if f.isEmpty, code == kVK_Delete || code == kVK_ForwardDelete { return .off }
        let names = [kVK_Space: "space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "esc", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                     kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]
        let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19]
        let number = fkeys.firstIndex(of: code)
        guard number != nil || !f.isDisjoint(with: [.command, .option, .control]) else { return .incomplete }
        guard let name = names[code] ?? number.map({ "F\($0 + 1)" }) ?? printed(e.keyCode) else { return .incomplete }
        let mods = [(NSEvent.ModifierFlags.command, command), (.option, option), (.control, control), (.shift, shift)].reduce(0) { f.contains($1.0) ? $0 | $1.1 : $0 }
        return .keys(Shortcut(key: code, mods: mods, name: name))
    }

    /// The Latin letter on the key, also while a Cyrillic keyboard layout is on.
    private static func printed(_ code: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let p = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
        var dead: UInt32 = 0, n = 0, chars = [UniChar](repeating: 0, count: 4)
        let ok = data.withUnsafeBytes { UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &chars) }
        let s = String(utf16CodeUnits: chars, count: n).uppercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return ok == noErr && !s.isEmpty ? s : nil
    }
}

/// Listens for a few seconds and shows that the microphone hears you. Nothing is kept.
private struct MicTest: View {
    let uid: String
    let busy: Bool
    @StateObject private var voice = Voice()
    @State private var recorder: Recorder?
    @State private var problem: String?

    var body: some View {
        HStack(spacing: 10) {
            if let problem { Text(problem).font(.ovoz(12.5, .medium)).foregroundStyle(Theme.accent) }
            if recorder != nil { Wave(voice: voice, high: 26).foregroundStyle(Theme.voice).transition(.opacity) }
            Button(recorder == nil ? L("Tekshirish", "Проверить", "Test") : L("To‘xtatish", "Стоп", "Stop")) { recorder == nil ? start() : stop() }
                .buttonStyle(Cap(kind: .line, small: true)).disabled(busy || !Permission.microphone)
        }
        .animation(.easeOut(duration: 0.15), value: recorder != nil)
        .onDisappear(perform: stop).onChange(of: uid) { stop() }.onChange(of: busy) { if busy { stop() } }
    }

    private func start() {
        let r = Recorder()
        problem = nil
        do {
            try r.start(deviceUID: uid.nonEmpty) { _, rms in DispatchQueue.main.async { voice.hear(rms) } }
            recorder = r
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { if recorder === r { stop() } }
        } catch { problem = error.localizedDescription }
    }
    private func stop() {
        recorder?.stop()
        recorder = nil
        voice.hush()
    }
}
