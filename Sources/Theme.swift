import AppKit
import SwiftUI

/// The look, shared with the website (site/src/styles/global.css): a pomegranate cloth woven from voice bars, paper on
/// top of it for everything you read, capsules for everything you press. Black keys, one red key: the one you hold.
enum Theme {
    static let cloth = Color(0xA3241B, dark: 0x350D09)
    static let threads = [Color(0x8D1B13, dark: 0x280906), Color(0xB43227, dark: 0x47130D), Color(0x931D15, dark: 0x2C0A07), Color(0xB9382C, dark: 0x4E160F)]
    static let paper = Color(0xFFFFFF, dark: 0x150B0A)
    static let soft = Color(0xF6F1F0, dark: 0x231412)       // fields, quiet blocks, a row under the mouse
    static let ink = Color(0x1D0F0E, dark: 0xF7EEEC)
    static let muted = Color(0x6A5553, dark: 0xB8A19E)
    static let line = Color(0x3C140F, 0.14, dark: 0xFFE1DC, 0.15)
    static let accent = Color(0xA3241B, dark: 0xFF8172)     // red as text or icon
    static let key = Color(0xC0281D, dark: 0xC9352A)        // red under white text
    static let voice = Color(0xA3241B, dark: 0xE5483A)      // voice bars on paper

    /// Loads the interface font from the app. Letters it lacks (any script beyond Latin, Cyrillic, Greek) come from the system.
    static func loadFont() {
        if let url = Bundle.main.url(forResource: "Geologica", withExtension: "ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }
}

extension NSColor {
    convenience init(_ hex: UInt32, _ alpha: Double = 1) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

extension Color {
    init(_ light: UInt32, _ alpha: Double = 1, dark: UInt32, _ darkAlpha: Double = 1) {
        self.init(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(dark, darkAlpha) : NSColor(light, alpha)
        })
    }
    init(_ hex: UInt32) { self.init(nsColor: NSColor(hex)) }
}

extension Font {
    static func ovoz(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Geologica", fixedSize: size).weight(weight) }
}

extension View {
    /// A heading: heavy and tight, as on the website.
    func heading(_ size: CGFloat) -> some View { font(.ovoz(size, .heavy)).tracking(-size * 0.032).lineSpacing(-size * 0.06) }
    func note(_ size: CGFloat = 13) -> some View { font(.ovoz(size)).foregroundStyle(Theme.muted) }
    /// A row's buttons, seen while the pointer is over it. Never quite gone: at zero, VoiceOver and a quick click would miss them.
    func shown(_ over: Bool) -> some View { opacity(over ? 1 : 0.001) }
    /// Text that scrolls fades out at an edge instead of being cut.
    func faded(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        mask(VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
        })
    }
}

/// Light, dark, or whatever the Mac uses.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return L("Mac’dagidek", "Как на Mac", "Like the Mac")
        case .light: return L("Yorug‘", "Светлый", "Light")
        case .dark: return L("Qorong‘i", "Тёмный", "Dark")
        }
    }
    var ns: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Buttons and controls

/// A capsule to press: solid red for a page's main action, outlined for the rest, white when it lies on the cloth.
struct Cap: ButtonStyle {
    enum Kind { case solid, line, white }
    var kind = Kind.solid
    var small = false

    func makeBody(configuration c: Configuration) -> some View { Face(kind: kind, small: small, c: c) }

    private struct Face: View {
        let kind: Kind
        let small: Bool
        let c: Configuration
        @State private var over = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            c.label
                .font(.ovoz(small ? 12.5 : 14, .semibold)).lineLimit(1)
                .foregroundStyle(kind == .solid ? .white : kind == .white ? Color(0x8B1A12) : Theme.ink)
                .padding(.horizontal, small ? 13 : 20).frame(height: small ? 30 : 40)
                .background(Capsule().fill(fill))
                .overlay { if kind == .line { Capsule().strokeBorder(Theme.line, lineWidth: 1.5) } }
                .contentShape(Capsule())
                .opacity(enabled ? 1 : 0.4)
                .scaleEffect(c.isPressed ? 0.965 : 1)
                .onHover { over = $0 && enabled }
                .animation(.easeOut(duration: 0.14), value: over)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: c.isPressed)
        }
        private var fill: Color {
            switch kind {
            case .solid: return over ? Color(0x9A1E14, dark: 0xD33C2F) : Theme.key
            case .line: return over ? Theme.soft : Theme.soft.opacity(0)
            case .white: return over ? Color(0xFFE6E2) : .white
            }
        }
    }
}

/// A round button with just a symbol. `label` is its tooltip and what VoiceOver says.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 13
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .foregroundStyle(over ? Theme.ink : Theme.muted)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.ink.opacity(over ? 0.09 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.help(label).accessibilityLabel(label)
    }
}

/// A switch in the app's red, with its label on the left.
struct Switch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) { c.isOn.toggle() } } label: {
            HStack(spacing: 20) {
                c.label
                Spacer(minLength: 0)
                Capsule().fill(c.isOn ? Theme.key : Color(0x3C140F, 0.24, dark: 0xFFE1DC, 0.26))
                    .frame(width: 42, height: 25)
                    .overlay(alignment: c.isOn ? .trailing : .leading) {
                        Circle().fill(.white).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1).padding(2.5)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } }
    }
}

/// What a control is for, as VoiceOver says it: set by the label beside or above it.
private struct ControlName: EnvironmentKey { static let defaultValue = "" }
extension EnvironmentValues { var controlName: String { get { self[ControlName.self] } set { self[ControlName.self] = newValue } } }

/// A text box exactly as high as its text.
struct Growing: View {
    let name: String                // for VoiceOver
    @Binding var text: String
    let size: CGFloat
    let focus: FocusState<Bool>.Binding

    var body: some View {
        // TextEditor doesn't report its height: the hidden text, set the same way, does (a space gives an empty last line its height)
        Text(text + " ").font(.ovoz(size)).lineSpacing(4).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).hidden()
            .overlay {
                TextEditor(text: $text).font(.ovoz(size)).lineSpacing(4).scrollContentBackground(.hidden).scrollDisabled(true)
                    .accessibilityLabel(name).focused(focus)
            }
    }
}

/// A long text by its first lines, with a button for the rest.
struct Folded: View {
    let text: Text
    let lines: Int
    var whole = false               // all of it, no button: a search found something in it
    @State private var open = false
    @State private var long = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            text.lineLimit(open || whole ? nil : lines).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .background(alignment: .top) {
                    if !open {                      // one more line, unseen: higher only if there's more to read
                        GeometryReader { seen in
                            text.lineLimit(lines + 1).fixedSize(horizontal: false, vertical: true).hidden()
                                .onGeometryChange(for: Bool.self) { $0.size.height > seen.size.height + 2 } action: { long = $0 }
                        }
                    }
                }
            if long, !whole {
                Button(open ? L("Yig‘ish", "Свернуть", "Less") : L("Hammasini o‘qish", "Читать всё", "Read it all")) { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } }
                    .buttonStyle(.plain).font(.ovoz(13, .semibold)).foregroundStyle(Theme.accent)
            }
        }
    }
}

/// One of a few: the chosen one sits in a dark capsule that slides.
struct Choice<V: Hashable>: View {
    let options: [(V, String)]
    @Binding var value: V
    var fill = false                // spread over the whole width
    @Namespace private var ns
    @Environment(\.controlName) private var name

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, name in
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { value = v } } label: {
                    Text(name).font(.ovoz(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.85).fixedSize(horizontal: !fill, vertical: false)
                        .foregroundStyle(v == value ? Theme.paper : Theme.muted)
                        .padding(.horizontal, fill ? 3 : 13).frame(maxWidth: fill ? .infinity : nil).frame(height: 28)
                        .background { if v == value { Capsule().fill(Theme.ink).matchedGeometryEffect(id: "on", in: ns) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(v == value ? .isSelected : [])
            }
        }
        .padding(3).background(Capsule().fill(Theme.soft))
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }
}

/// A capsule that opens a menu of choices.
struct Pick<V: Hashable>: View {
    let options: [(V, String)]
    @Binding var value: V
    @Environment(\.controlName) private var name

    var body: some View {
        Menu {
            Picker(name, selection: $value) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 7) {
                Text(shown)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
        }
        .menuStyle(.button).buttonStyle(Cap(kind: .line, small: true)).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(name).accessibilityValue(shown)
    }
    /// Some microphones have very long names.
    private var shown: String {
        let s = options.first { $0.0 == value }?.1 ?? ""
        return s.count > 28 ? s.prefix(26).trimmingCharacters(in: .whitespaces) + "…" : s
    }
}

/// A text field on a soft ground, with a red ring while you type in it.
struct Field: View {
    let prompt: String
    @Binding var text: String
    var symbol: String?
    var lines = 1...1
    var focus = 0                   // goes up to put the cursor here (⌘F)
    var submit: () -> Void = {}
    @FocusState private var focused: Bool
    @Environment(\.controlName) private var name

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted) }
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Theme.muted), axis: lines.upperBound > 1 ? .vertical : .horizontal)
                .lineLimit(lines).textFieldStyle(.plain).font(.ovoz(14)).focused($focused).onSubmit(submit)
                .accessibilityLabel(name.isEmpty ? prompt : name)
                .onKeyPress(.escape) {                              // as in every search field on the Mac
                    guard symbol != nil, !text.isEmpty else { return .ignored }
                    text = ""
                    return .handled
                }
            if symbol != nil, !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel(L("Tozalash", "Очистить", "Clear"))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.soft))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2).opacity(focused ? 1 : 0))
        .contentShape(Rectangle()).onTapGesture { focused = true }
        .animation(.easeOut(duration: 0.12), value: focused)
        .onChange(of: focus) { focused = true }
    }
}

// MARK: - Keys

/// A key as printed on the Mac's keyboard: black, or red when it's the one you hold to talk.
struct Keycap: View {
    let text: String
    var talk = false
    var size: CGFloat = 11.5
    var body: some View {
        Text(text).font(.ovoz(size, .semibold)).foregroundStyle(.white).fixedSize()
            .padding(.horizontal, size * 0.62).frame(minWidth: size * 2.1).frame(height: size * 1.85)
            .background(RoundedRectangle(cornerRadius: size * 0.42, style: .continuous).fill(Color(talk ? 0xC9291D : 0x2A211F))
                .shadow(color: Color(talk ? 0x6D100A : 0x000000).opacity(talk ? 1 : 0.55), radius: 0, y: size * 0.13))
            .overlay(RoundedRectangle(cornerRadius: size * 0.42, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(talk ? 0.4 : 0.24), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// The talk key itself, big enough to press. It goes down while you hold the real one.
struct TalkKeyFace: View {
    let key: TalkKey
    var size: CGFloat = 58
    var down = false

    var body: some View {
        let r = size * 0.22, depth = down ? size * 0.025 : size * 0.09
        ZStack {
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(Color(0x6C110A)).offset(y: depth)
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .fill(LinearGradient(colors: [Color(0xD63727), Color(0xC1281A)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.12)], startPoint: .top, endPoint: .center), lineWidth: 1.2))
            VStack {
                Text(key == .fn ? "fn" : key.symbol).font(.ovoz(size * 0.27, .semibold)).frame(maxWidth: .infinity, alignment: .trailing)
                Spacer(minLength: 0)
                Group {
                    if key == .fn { Image(systemName: "globe").font(.system(size: size * 0.25, weight: .medium)) }
                    else { Text(key.printed).font(.ovoz(size * 0.17, .medium)).lineLimit(1).minimumScaleFactor(0.6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white).padding(size * 0.15)
        }
        .frame(width: size, height: size * 0.94)
        .offset(y: down ? size * 0.065 : 0)
        .shadow(color: Color(0x280500).opacity(0.45), radius: down ? 4 : 11, y: down ? 3 : 10)
        .animation(.spring(response: 0.16, dampingFraction: 0.8), value: down)
        .accessibilityHidden(true)
    }
}

// MARK: - The mark

/// The O of Ovoz as five voice bars. While dictating the hole closes: every bar runs full height, so the mark "speaks".
enum Mark {
    /// Bars of the mark in a square of the given side, in bottom-up or top-down coordinates alike (it's symmetrical).
    static func bars(side: CGFloat, active: Bool, bars n: Int = 5) -> [CGRect] {
        let R = side * 0.417, r = side * (n == 5 ? 0.189 : 0.196), pitch = 2 * R / CGFloat(n), w = pitch * 0.6, c = side / 2
        return (0..<n).flatMap { i -> [CGRect] in
            let dx = -R + pitch * (CGFloat(i) + 0.5)
            let H = (R * R - dx * dx).squareRoot(), h = !active && abs(dx) < r ? (r * r - dx * dx).squareRoot() : 0
            return (h > 0 ? [(c + h, c + H), (c - H, c - h)] : [(c - H, c + H)]).map { CGRect(x: c + dx - w / 2, y: $0.0, width: w, height: $0.1 - $0.0) }
        }
    }

    static func menuBar(active: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            for b in bars(side: 18, active: active) { NSBezierPath(roundedRect: b, xRadius: b.width / 2, yRadius: b.width / 2).fill() }
            return true
        }
        img.isTemplate = true
        return img
    }
}

struct MarkShape: Shape {
    var bars = 7
    func path(in r: CGRect) -> Path {
        Path { p in for b in Mark.bars(side: r.width, active: false, bars: bars) { p.addRoundedRect(in: b, cornerSize: CGSize(width: b.width / 2, height: b.width / 2)) } }
    }
}

// MARK: - Layout helpers

/// Puts views in rows, wrapping like words in a text.
struct Flow: Layout {
    var gap: CGFloat = 8
    var line: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? r.width, height: r.height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, width: b.width).at) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), anchor: .topLeading, proposal: ProposedViewSize(width: b.width, height: nil)) }
    }
    private func place(_ views: Subviews, width: CGFloat) -> (at: [CGPoint], width: CGFloat, height: CGFloat) {
        var at: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, high: CGFloat = 0, wide: CGFloat = 0
        for v in views {
            let s = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + s.width > width { x = 0; y += high + line; high = 0 }
            at.append(CGPoint(x: x, y: y))
            x += s.width + gap; high = max(high, s.height); wide = max(wide, x - gap)
        }
        return (at, wide, y + high)
    }
}

/// The icon of the app a text went to.
struct AppIcon: View {
    let bundle: String?
    let name: String
    var size: CGFloat = 26
    private static var cache: [String: NSImage] = [:]

    var body: some View {
        Group {
            if let i = AppIcon.image(bundle, name) { Image(nsImage: i).resizable() }
            else {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Theme.soft)
                    .overlay(Image(systemName: "macwindow").font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(Theme.muted)).padding(size * 0.08)
            }
        }
        .frame(width: size, height: size).accessibilityLabel(name)
    }

    static func image(_ bundle: String?, _ name: String) -> NSImage? {
        let id = bundle ?? name
        if let i = cache[id] { return i.isValid ? i : nil }
        // entries from before 1.1 know only the app's name
        let url = bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            ?? ["/Applications", "/System/Applications", "/System/Applications/Utilities"].lazy.map { URL(fileURLWithPath: "\($0)/\(name).app") }
                .first { !name.isEmpty && FileManager.default.fileExists(atPath: $0.path) }
        let i = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache[id] = i ?? NSImage()
        return i
    }
}
