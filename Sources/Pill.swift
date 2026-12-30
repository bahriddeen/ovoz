import AppKit
import SwiftUI

/// The capsule at the bottom of the screen: the app icon come alive. Red with the voice in it while it listens; your words
/// grow out of the top of it as they're heard.
final class PillModel: ObservableObject {
    enum Phase: Equatable { case idle, listening(handsFree: Bool, command: Bool), working, done(String), message(String) }
    @Published var phase: Phase = .idle
    @Published var preview = ""             // heard so far
    @Published var sure = 0                 // how many of its characters won't change any more
    @Published var language = ""
    @Published var key = TalkKey.fn
    @Published var began = Date()
    @Published var showIdle = true
    @Published var over = false             // the mouse is on the idle pill
    var onTap: (() -> Void)?                // idle pill clicked: start hands-free
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?
}

private enum Ink {
    static let cream = Color(0xFFF6EE)
    static let red = Color(0xA3241B), saffron = Color(0xA9531A), dark = Color(0x1A0E0C)
}

private func width(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
    let f = NSFontManager.shared.font(withFamily: "Geologica", traits: [], weight: weight == .regular ? 5 : 8, size: size) ?? .systemFont(ofSize: size, weight: weight)
    return ceil((s as NSString).size(withAttributes: [.font: f]).width)
}

extension PillModel {
    fileprivate var hint: String { L("bosib turib gapiring", "удерживайте и говорите", "hold and speak") }

    var shape: (width: CGFloat, height: CGFloat, tint: Color, strength: Double) {
        switch phase {
        case .idle:
            return over ? (width(key.short, 12, .semibold) + width(hint, 13, .medium) + 58, 34, Ink.dark, 0.95) : (44, 8, Ink.dark, 0.4)
        case let .listening(handsFree, command):
            let label = language.isEmpty ? 0 : width(languageName, 12, .medium) + 11
            return (Wave.size + 36 + label + (command ? 22 : 0) + (handsFree ? 94 : 0), 40, command ? Ink.saffron : Ink.red, 1)
        case .working: return (72, 32, Ink.red, 1)
        case .done(let t): return (t.isEmpty ? 44 : min(460, width(t, 13, .semibold) + 58), 34, Ink.red, 1)
        case .message(let t): return (min(520, width(t, 13, .medium) + 40), 36, Ink.dark, 0.95)
        }
    }

    fileprivate var languageName: String { Catalog.language(language)?.native ?? language }
}

struct PillView: View {
    @ObservedObject var m: PillModel
    let voice: Voice
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 7) {
            Spacer(minLength: 0)
            if isListening, !m.preview.isEmpty {
                Words(text: m.preview, sure: m.sure)
                    .transition(.asymmetric(insertion: .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity), removal: .opacity))
            }
            if m.phase != .idle || m.showIdle { capsule.transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity)) }
        }
        .padding(.bottom, PillWindow.bottom)
        .frame(width: PillWindow.size.width, height: PillWindow.size.height, alignment: .bottom)
        .animation(still ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.78), value: m.phase)
        .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.86), value: m.preview)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: m.over)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: m.language)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: m.showIdle)
    }

    private var isListening: Bool { if case .listening = m.phase { return true } else { return false } }

    /// One capsule for every state, so it grows and shrinks instead of being swapped.
    private var capsule: some View {
        let s = m.shape
        return ZStack { face.transition(.opacity) }
            .frame(width: s.width, height: s.height)
            .clipShape(Capsule())
            .modifier(Surface(shape: Capsule(), tint: s.tint, strength: s.strength))
            .contentShape(Capsule())
            .onTapGesture { if m.phase == .idle { m.onTap?() } }
            .accessibilityElement(children: .contain).accessibilityLabel("Ovoz")
    }

    @ViewBuilder private var face: some View {
        switch m.phase {
        case .idle:
            if m.over {
                HStack(spacing: 8) {
                    Keycap(text: m.key.short, talk: true, size: 12)
                    Text(m.hint).font(.ovoz(13, .medium)).foregroundStyle(Ink.cream)
                }
                .fixedSize()
            } else { Color.clear }
        case let .listening(handsFree, command):
            HStack(spacing: 11) {
                if handsFree { round("xmark", L("Bekor qilish (esc)", "Отмена (esc)", "Cancel (esc)"), white: false) { m.onCancel?() } }
                if command { Image(systemName: "wand.and.stars").font(.system(size: 13, weight: .semibold)) }
                Wave(voice: voice)
                if !m.language.isEmpty { Text(m.languageName).font(.ovoz(12, .medium)).opacity(0.88).contentTransition(.opacity) }
                if handsFree {
                    Text(m.began, style: .timer).font(.ovoz(12, .semibold)).monospacedDigit().frame(width: 34)
                    round("stop.fill", L("Tugatish", "Закончить", "Finish"), white: true) { m.onStop?() }
                }
            }
            .foregroundStyle(Ink.cream).fixedSize()
        case .working:
            Travelling().foregroundStyle(Ink.cream)
        case let .done(text):
            HStack(spacing: 8) {
                Check()
                if !text.isEmpty { Text(text).font(.ovoz(13, .semibold)).lineLimit(1).truncationMode(.middle) }
            }
            .foregroundStyle(Ink.cream).padding(.horizontal, 14)
        case let .message(text):
            Text(text).font(.ovoz(13, .medium)).foregroundStyle(Ink.cream).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 16)
        }
    }

    private func round(_ symbol: String, _ help: String, white: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: white ? 9 : 10, weight: .bold))
                .foregroundStyle(white ? Ink.red : Ink.cream)
                .frame(width: 28, height: 28).background(Circle().fill(white ? Ink.cream : .white.opacity(0.2))).contentShape(Circle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}

/// What's heard so far. Words that may still change are dimmer. Only the last lines show; older ones slide up and fade.
private struct Words: View {
    let text: String
    let sure: Int
    private let size: CGFloat = 14, line: CGFloat = 21, most: CGFloat = 430

    var body: some View {
        let one = width(text, size, .regular) + 4, wide = min(most, one), tall = one > most
        let styled = Text(text.prefix(sure)).foregroundStyle(Ink.cream) + Text(text.dropFirst(sure)).foregroundStyle(Ink.cream.opacity(0.66))
        styled.font(.ovoz(size)).lineSpacing(3).contentTransition(.identity)     // the bubble grows smoothly, the words just change
            .fixedSize(horizontal: false, vertical: true).frame(width: wide, alignment: .leading)
            .frame(maxHeight: tall ? line * 3 : line, alignment: .bottom).fixedSize(horizontal: false, vertical: true)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black.opacity(tall ? 0.25 : 1), location: 0), .init(color: .black, location: tall ? 0.4 : 0)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, 17).padding(.vertical, 11)
            .modifier(Surface(shape: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: Ink.dark, strength: 0.95))
            .accessibilityLabel(text)
    }
}

/// The surface of the pill. Solid on purpose: Liquid Glass loses its colour in a window that never becomes active, and the
/// words must be readable over any app.
private struct Surface<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color
    let strength: Double
    func body(content: Content) -> some View {
        content
            .background(shape.fill(tint.opacity(strength)))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom)).allowsHitTesting(false))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75).allowsHitTesting(false))
            .shadow(color: .black.opacity(strength > 0.6 ? 0.3 : 0), radius: 11, y: 5)
    }
}

/// The voice: the newest moment in the middle, older ones travelling outward, all inside the O's outline.
struct Wave: View {
    @ObservedObject var voice: Voice
    var bars = 15
    var bar: CGFloat = 3.2
    var gap: CGFloat = 2.6
    var high: CGFloat = 24
    static let size: CGFloat = 15 * 3.2 + 14 * 2.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !voice.moving)) { time in
            Canvas { ctx, size in
                if voice.moving { voice.step(time.date.timeIntervalSinceReferenceDate) }
                let gap = (size.width - bar) / CGFloat(bars - 1), mid = CGFloat(bars - 1) / 2
                for i in 0..<bars {
                    let far = abs(CGFloat(i) - mid), round = sqrt(max(0, 1 - pow(far / (mid + 1.2), 2)))
                    let v = voice.trail[min(voice.trail.count - 1, Int(far * 3.2))]
                    let uneven = 0.7 + 0.3 * Weave.hash(i, 5)
                    let h = max(bar, min(size.height, size.height * v * 1.25 * round * uneven))
                    ctx.fill(Path(roundedRect: CGRect(x: CGFloat(i) * gap, y: (size.height - h) / 2, width: bar, height: h), cornerRadius: bar / 2), with: .foreground)
                }
            }
        }
        .frame(width: CGFloat(bars) * (bar + gap) - gap, height: high).accessibilityHidden(true)
    }
}

/// Turning speech into text: a wave runs through the bars.
private struct Travelling: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(paused: still)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<7) { i in Capsule().frame(width: 3.2, height: 4 + 12 * pow(max(0, sin(t * 7 - Double(i) * 0.75)), 2)) }
            }
        }
        .accessibilityLabel(L("Yozyapman", "Пишу", "Writing"))
    }
}

/// A check that draws itself.
struct Check: View {
    @State private var drawn = false
    var body: some View {
        Path { p in p.move(to: CGPoint(x: 1, y: 6.5)); p.addLine(to: CGPoint(x: 5, y: 10.5)); p.addLine(to: CGPoint(x: 13, y: 1.5)) }
            .trim(from: 0, to: drawn ? 1 : 0)
            .stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            .frame(width: 14, height: 12)
            .onAppear { withAnimation(.easeOut(duration: 0.24)) { drawn = true } }
            .accessibilityLabel(L("Tayyor", "Готово", "Done"))
    }
}

/// Lets the pill's buttons work with one click while another app stays active.
final class ClickThroughHostingView<V: View>: NSHostingView<V> {
    var onMouse: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); onMouse?() }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onMouse?() }
}

/// A borderless panel that never takes focus, so text still goes to the app you're in.
final class PillWindow {
    static let size = NSSize(width: 580, height: 190), bottom: CGFloat = 12
    let model = PillModel()
    let panel: NSPanel
    private var hideWork: DispatchWorkItem?

    init(_ voice: Voice) {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: PillWindow.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.appearance = NSAppearance(named: .darkAqua)      // cream on dark or red, whatever the Mac's theme
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = ClickThroughHostingView(rootView: PillView(m: model, voice: voice))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: PillWindow.size)
        panel.contentView = host
        panel.ignoresMouseEvents = true
        // over other apps the first one hears the mouse, over Ovoz's own windows the second, on the pill the tracking area
        NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in self?.aim() }
        NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] e in self?.aim(); return e }
        host.onMouse = { [weak self] in self?.aim() }
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: host))
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.place() }
    }

    /// Bottom centre of the screen with the mouse, just above the Dock.
    func place() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY))
    }

    func set(_ phase: PillModel.Phase, hideAfter: Double? = nil) {
        hideWork?.cancel()
        if phase != .idle { place() }
        if case .listening = phase { model.began = Date() }
        model.phase = phase
        refreshVisibility()
        if let hideAfter {
            let w = DispatchWorkItem { [weak self] in self?.set(.idle) }
            hideWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + hideAfter, execute: w)
        }
    }

    /// The window is far bigger than the pill, and one that takes clicks takes them on its empty parts too. So it only takes
    /// them while the mouse is on a pill with something to click.
    func aim(_ mouse: NSPoint = NSEvent.mouseLocation) {
        let clickable: Bool
        switch model.phase {
        case .idle: clickable = model.showIdle
        case let .listening(handsFree, _): clickable = handsFree
        default: clickable = false
        }
        let s = model.shape
        let on = clickable && NSRect(x: panel.frame.midX - s.width / 2, y: panel.frame.minY + Self.bottom, width: s.width, height: s.height).contains(mouse)
        if panel.ignoresMouseEvents == on { panel.ignoresMouseEvents = !on }
        let over = on && model.phase == .idle
        if model.over != over { model.over = over }
    }

    func refreshVisibility() {
        aim()
        if model.phase == .idle && !model.showIdle {
            // let it shrink away first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.model.phase == .idle, !self.model.showIdle else { return }
                self.panel.orderOut(nil)
            }
        } else {
            if !panel.isVisible { place() }
            panel.orderFrontRegardless()
        }
    }
}
