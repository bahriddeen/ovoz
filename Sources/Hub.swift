import AppKit
import Combine
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case history, files, notes, dictionary, snippets, style, languages, settings
    var id: String { rawValue }
    static let groups: [[Page]] = [[.history, .files, .notes], [.dictionary, .snippets, .style], [.languages, .settings]]

    var name: String {
        switch self {
        case .history: return L("Tarix", "История", "History")
        case .files: return L("Yozuvdan matn", "Текст из записи", "Recordings")
        case .notes: return L("Eslatmalar", "Заметки", "Notes")
        case .dictionary: return L("Lug‘at", "Словарь", "Dictionary")
        case .snippets: return L("Shablonlar", "Шаблоны", "Snippets")
        case .style: return L("Uslub", "Стиль", "Style")
        case .languages: return L("Tillar", "Языки", "Languages")
        case .settings: return L("Sozlamalar", "Настройки", "Settings")
        }
    }
    var icon: String {
        switch self {
        case .history: return "waveform"
        case .files: return "play.rectangle"
        case .notes: return "note.text"
        case .dictionary: return "character.book.closed"
        case .snippets: return "text.quote"
        case .style: return "textformat"
        case .languages: return "globe"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// What the main window shows. Pages, menus and the window share it.
final class Hub: ObservableObject {
    final class Toast {
        let text: String, undo: (() -> Void)?
        init(_ text: String, _ undo: (() -> Void)?) { self.text = text; self.undo = undo }
    }
    @Published var page = Page.history
    @Published var toast: Toast?
    @Published var find = 0             // counts ⌘F
    @Published var wantsNote = false    // ⌘N was pressed: the Notes page makes one

    private var undoable: [Toast] = []      // the undo manager doesn't keep its targets alive

    /// A short word at the bottom of the window. What was deleted comes back with its button, or with ⌘Z also later.
    func say(_ text: String, undo: (() -> Void)? = nil) {
        let t = Toast(text, undo)
        if undo != nil {
            undoable.append(t)
            NSApp.keyWindow?.undoManager?.registerUndo(withTarget: t) { [weak self] in $0.undo?(); self?.hide($0) }
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + (undo == nil ? 1.6 : 5)) { [weak self] in self?.hide(t) }
    }
    func takeBack(_ t: Toast) {
        NSApp.keyWindow?.undoManager?.removeAllActions(withTarget: t)
        t.undo?()
        hide(t)
    }
    private func hide(_ t: Toast) { if toast === t { withAnimation(.easeOut(duration: 0.2)) { toast = nil } } }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        say(L("Nusxalandi", "Скопировано", "Copied"))
    }
}

/// The main window. The app shows in the Dock and ⌘Tab only while it's open.
final class HubWindow: NSObject, NSWindowDelegate {
    private static var current: HubWindow?
    static let hub = Hub()
    static var isOpen: Bool { current?.window.isVisible == true }
    let window: NSWindow

    static func show(_ c: Controller, page: Page?) {
        if current == nil { current = HubWindow(c) }
        if let page { hub.page = page }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let w = current!.window, opening = !w.isVisible
        w.makeKeyAndOrderFront(nil)
        // no field is chosen for the user: what they dictate goes to the history, not into the search box
        if opening { DispatchQueue.main.async { w.makeFirstResponder(nil) } }
    }

    private init(_ c: Controller) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.title = "Ovoz"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbar = NSToolbar()                  // empty: it only gives the window buttons their roomier place
        window.toolbarStyle = .unified
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(Theme.cloth)  // seen for a moment while resizing
        window.minSize = NSSize(width: 860, height: 600)
        let host = NSHostingView(rootView: HubView(c: c, settings: c.settings, hub: HubWindow.hub))
        host.sizingOptions = []                       // the user sizes the window, not the page's content
        window.contentView = host
        window.center()
        window.setFrameAutosaveName("OvozHub")
        window.delegate = self
    }

    func windowWillClose(_ n: Notification) { if !OnboardingWindow.isOpen { NSApp.setActivationPolicy(.accessory) } }
}

struct HubView: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var hub: Hub

    var body: some View {
        ZStack(alignment: .bottom) {
            Cloth(voice: c.voice) { Weave(eye: CGPoint(x: 47, y: $0.height - 55), first: 74, gap: 86, thick: 50) }
            HStack(spacing: 0) {
                Sidebar(c: c, settings: settings, hub: hub).frame(width: 212)
                Group {
                    switch hub.page {
                    case .history: HistoryPage(c: c, settings: settings, library: c.library, hub: hub)
                    case .files: FilesPage(c: c, settings: settings, library: c.library, files: c.files, hub: hub)
                    case .notes: NotesPage(library: c.library, settings: settings, hub: hub)
                    case .dictionary: DictionaryPage(library: c.library, hub: hub)
                    case .snippets: SnippetsPage(library: c.library, hub: hub)
                    case .style: StylePage(settings: settings, library: c.library)
                    case .languages: LanguagesPage(c: c, settings: settings, downloader: c.downloader, hub: hub)
                    case .settings: SettingsPage(c: c, settings: settings, library: c.library, hub: hub)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.paper)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(alignment: .bottom) { toast }
                .shadow(color: Color(0x280500).opacity(0.35), radius: 9, y: 3)
                .padding([.top, .trailing, .bottom], 8)
            }
        }
        .ignoresSafeArea()
        .font(.ovoz(14)).foregroundStyle(Theme.ink).tint(Theme.accent)
        .environment(\.locale, settings.tongue.locale)
        .id(settings.tongue)         // every text is read anew in the other language
    }

    @ViewBuilder private var toast: some View {
        if let t = hub.toast {
            HStack(spacing: 14) {
                Text(t.text).font(.ovoz(13, .medium)).lineLimit(1)
                if t.undo != nil {
                    Button { hub.takeBack(t) } label: { Text(L("Qaytarish", "Вернуть", "Undo")).frame(maxHeight: .infinity).contentShape(Rectangle()) }
                        .buttonStyle(.plain).font(.ovoz(13, .bold)).foregroundStyle(Color(0xFF9A8C))
                }
            }
            .foregroundStyle(.white).padding(.horizontal, 20).frame(height: 40)
            .background(Capsule().fill(Color(0x1D0F0E, dark: 0x3A2320)).shadow(color: .black.opacity(0.28), radius: 14, y: 6))
            .padding(.bottom, 22).id(ObjectIdentifier(t))
            .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.92)))
            .accessibilityAddTraits(.isStaticText)
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @ObservedObject var c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var hub: Hub
    @Namespace private var ns

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                MarkShape().fill(.white).frame(width: 25, height: 25)
                Text("Ovoz").font(.ovoz(18, .bold)).tracking(-0.5)
            }
            .padding(.leading, 13).padding(.bottom, 18)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(Page.groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 2) { ForEach(group) { NavItem(page: $0, hub: hub, ns: ns) } }
                }
            }
            Spacer(minLength: 12)
            TalkCard(c: c, settings: settings)
        }
        .foregroundStyle(.white)
        .padding(.top, 62).padding(.horizontal, 10).padding(.bottom, 16)
    }
}

private struct NavItem: View {
    let page: Page
    @ObservedObject var hub: Hub
    let ns: Namespace.ID
    @State private var over = false
    private var on: Bool { hub.page == page }

    var body: some View {
        Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) { hub.page = page } } label: {
            HStack(spacing: 10) {
                Image(systemName: page.icon).font(.system(size: 14, weight: on ? .semibold : .medium)).frame(width: 20)
                Text(page.name).font(.ovoz(14, on ? .bold : .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? Color(0x8B1A12) : .white)
            .padding(.horizontal, 12).frame(height: 35)
            .background {
                if on { Capsule().fill(.white).shadow(color: Color(0x280500).opacity(0.3), radius: 5, y: 2).matchedGeometryEffect(id: "page", in: ns) }
                else { Capsule().fill(Color(0x5A0F09).opacity(over ? 0.55 : 0)) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The key you hold, in the corner where it is on the keyboard, and what Ovoz is doing right now.
private struct TalkCard: View {
    @ObservedObject var c: Controller
    @ObservedObject var settings: Settings
    @State private var ready = true
    @State private var began = Date()
    @State private var pressed = false
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if ready { card } else { setup }
        }
        .onAppear(perform: look).onReceive(timer) { _ in look() }
        .onChange(of: c.talking) { if c.talking { began = Date() } }
    }

    private var card: some View {
        HStack(spacing: 13) {
            TalkKeyFace(key: settings.talkKey, down: pressed || c.talking)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressed { pressed = true; c.talkDown(control: false) } }
                    .onEnded { _ in pressed = false; c.talkUp() })
            // no thread runs behind the words
            VStack(alignment: .leading, spacing: 1) {
                if c.talking {
                    Text(L("Eshityapman", "Слушаю", "Listening")).font(.ovoz(14, .bold))
                    Text(began, style: .timer).font(.ovoz(12.5, .medium)).monospacedDigit()
                } else if c.phase == .working {
                    Text(L("Yozyapman", "Пишу", "Writing")).font(.ovoz(14, .bold))
                } else {
                    Text(L("Bosib turing", "Зажмите", "Hold")).font(.ovoz(14, .bold))
                    Text(L("va gapiring", "и говорите", "and speak")).font(.ovoz(12.5, .medium))
                }
            }
            .lineLimit(1).padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cloth))
        }
        .padding(.leading, 8)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { c.toggle() }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Bitta ruxsat qoldi", "Осталось разрешение", "One permission left")).font(.ovoz(14, .bold))
            Text(L("Usiz Ovoz eshita yoki yoza olmaydi.", "Без него Ovoz не услышит вас или не сможет печатать.", "Without it Ovoz can’t hear you or type."))
                .font(.ovoz(12.5)).fixedSize(horizontal: false, vertical: true)
            Button(L("Ruxsat berish", "Разрешить", "Allow")) { c.showOnboarding() }.buttonStyle(Cap(kind: .white, small: true)).padding(.top, 2)
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(0x5A0F09)))
    }

    private func look() { ready = Permission.typing && Permission.microphone }
}

// MARK: - A page on the paper

/// A page's frame: its heading stays, the rest scrolls under it.
struct Sheet<Tools: View, Content: View>: View {
    let title: String
    var note = ""
    @ViewBuilder var tools: Tools
    @ViewBuilder var content: Content
    private let widest: CGFloat = 1000      // in a very wide window lines stay readable

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).heading(27).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !note.isEmpty { Text(note).note(14).lineSpacing(2).frame(maxWidth: 560, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                tools
            }
            .frame(maxWidth: widest).padding(.horizontal, 38).padding(.top, 32).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: widest, alignment: .topLeading)
                    .padding(.horizontal, 38).padding(.top, 14).padding(.bottom, 48).frame(maxWidth: .infinity)
            }
            .faded(top: 14)
        }
    }
}

extension Sheet where Tools == EmptyView {
    init(title: String, note: String = "", @ViewBuilder content: () -> Content) {
        self.init(title: title, note: note, tools: { EmptyView() }, content: content)
    }
}

/// What an empty page says: what it's for, with an example, not "nothing here".
struct Empty<Example: View>: View {
    let title: String
    let text: String
    @ViewBuilder var example: Example
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.ovoz(18, .bold)).tracking(-0.3)
            Text(text).note(14).lineSpacing(2).frame(maxWidth: 440, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            example.padding(.top, 14)
        }
        .padding(.top, 26)
    }
}
