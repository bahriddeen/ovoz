import AppKit
import SwiftUI

/// The small floating capsule at the bottom of the screen: idle, listening (with a live waveform), working, done.
final class PillModel: ObservableObject {
    enum Phase: Equatable { case idle, listening(handsFree: Bool, command: Bool), working, done(String), message(String) }
    @Published var phase: Phase = .idle
    @Published var levels: [CGFloat] = Array(repeating: 0, count: 18)
    @Published var preview = ""
    @Published var language = ""
    @Published var hint = "Hold fn to dictate"
    var showIdle = true
    var onTap: (() -> Void)?        // idle pill clicked: start hands-free
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?

    func push(level: Float) {
        // speech RMS is ~0.01...0.2: a square root spreads it over the bar height
        let v = CGFloat(min(1, sqrt(Double(level)) * 2.6))
        levels.removeFirst()
        levels.append(v)
    }
}

/// The pill is always dark, like a HUD, so it reads on any wallpaper or app.
private let pillFill = Color(white: 0.07).opacity(0.92)
private let pillLine = Color.white.opacity(0.14)
private let glazeLight = Color.white   // the pill stays black and white; the icon carries the colour

struct PillView: View {
    @ObservedObject var m: PillModel
    @State private var hover = false

    var body: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            if case .listening = m.phase, !m.preview.isEmpty {
                // hugs short text, wraps long text at 440
                ViewThatFits(in: .horizontal) {
                    Text(m.preview).lineLimit(1).fixedSize()
                    Text(m.preview).lineLimit(2).truncationMode(.head).frame(width: 412, alignment: .leading)
                }
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.9))
                    .lineSpacing(2)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(pillFill))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(pillLine, lineWidth: 0.5))
                    .transition(.opacity)
            }
            capsule
        }
        .padding(.bottom, 10)
        .frame(width: 520, height: 170, alignment: .bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: m.phase)
        .animation(.easeOut(duration: 0.14), value: hover)
    }

    @ViewBuilder private var capsule: some View {
        switch m.phase {
        case .idle:
            if m.showIdle {
                ZStack {
                    Capsule().fill(hover ? pillFill : Color.black.opacity(0.32))
                        .overlay(Capsule().stroke(Color.white.opacity(hover ? 0.14 : 0.3), lineWidth: 0.5))
                    if hover {
                        Text(m.hint).font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.8)).fixedSize()
                            .padding(.horizontal, 12)
                    }
                }
                .frame(width: hover ? nil : 38, height: hover ? 26 : 7)
                .fixedSize(horizontal: hover, vertical: false)
                .contentShape(Capsule())
                .onHover { hover = $0 }
                .onTapGesture { m.onTap?() }
                .help("Click to start dictating")
            }
        case let .listening(handsFree, command):
            HStack(spacing: 10) {
                if handsFree { roundButton("xmark", filled: false, help: "Cancel (esc)") { m.onCancel?() } }
                if command {
                    Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold)).foregroundColor(glazeLight)
                }
                Waveform(levels: m.levels).frame(width: 74, height: 20)
                if !m.language.isEmpty {
                    Text(Catalog.language(m.language)?.native ?? m.language)
                        .font(.system(size: 10, weight: .medium)).foregroundColor(.white.opacity(0.55)).fixedSize()
                }
                if handsFree { roundButton("stop.fill", filled: true, help: "Finish") { m.onStop?() } }
            }
            .padding(.horizontal, handsFree ? 5 : 16)
            .frame(height: 36)
            .background(Capsule().fill(pillFill))
            .overlay(Capsule().stroke(pillLine, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        case .working:
            Working()
                .frame(width: 64, height: 28)
                .background(Capsule().fill(pillFill))
                .overlay(Capsule().stroke(pillLine, lineWidth: 0.5))
        case let .done(text):
            HStack(spacing: 6) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundColor(glazeLight)
                if !text.isEmpty { Text(text).font(.system(size: 12, weight: .medium)).foregroundColor(.white) }
            }
            .padding(.horizontal, 12).frame(height: 28)
            .background(Capsule().fill(pillFill))
            .overlay(Capsule().stroke(pillLine, lineWidth: 0.5))
        case let .message(text):
            Text(text).font(.system(size: 12, weight: .medium)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.center)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .frame(maxWidth: 440)
                .background(Capsule().fill(pillFill))
                .overlay(Capsule().stroke(pillLine, lineWidth: 0.5))
        }
    }

    private func roundButton(_ symbol: String, filled: Bool, help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: filled ? 8 : 9, weight: .bold))
                .foregroundColor(filled ? .black : .white.opacity(0.85))
                .frame(width: 26, height: 26)
                .background(Circle().fill(filled ? glazeLight : Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Bars mirrored around the middle: the newest level in the centre, older ones fanning out and fading.
struct Waveform: View {
    let levels: [CGFloat]
    var body: some View {
        let recent = Array(levels.suffix(6))
        let row = recent + Array(recent.reversed().dropFirst())       // oldest … newest (centre) … oldest
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(row.enumerated()), id: \.offset) { i, v in
                let fromCentre = abs(CGFloat(i) - CGFloat(row.count - 1) / 2) / (CGFloat(row.count) / 2)
                Capsule().fill(Color.white.opacity(1 - fromCentre * 0.55))
                    .frame(width: 3, height: max(3, v * 20 * (1 - fromCentre * 0.35)))
            }
        }
        .animation(.easeOut(duration: 0.09), value: levels)
    }
}

struct Working: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3) { i in
                Circle().fill(Color.white).frame(width: 5, height: 5)
                    .opacity(on ? 1 : 0.3)
                    .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.16), value: on)
            }
        }
        .onAppear { on = true }
    }
}

/// Lets the pill's buttons work with one click while another app stays active.
final class ClickThroughHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A borderless panel that never takes focus, so text still goes to the app you're in.
final class PillWindow {
    let model = PillModel()
    private let panel: NSPanel
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 170),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = ClickThroughHostingView(rootView: PillView(m: model))
        host.frame = panel.contentRect(forFrameRect: panel.frame)
        panel.contentView = host
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.place() }
    }

    /// Bottom centre of the screen with the mouse, just above the Dock.
    func place() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + 2))
    }

    func set(_ phase: PillModel.Phase, hideAfter: Double? = nil) {
        hideWork?.cancel()
        if phase != .idle { place() }
        model.phase = phase
        refreshVisibility()
        if let hideAfter {
            let w = DispatchWorkItem { [weak self] in
                self?.model.phase = .idle
                self?.refreshVisibility()
            }
            hideWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + hideAfter, execute: w)
        }
    }

    func refreshVisibility() {
        if model.phase == .idle && !model.showIdle {
            panel.orderOut(nil)
        } else {
            if !panel.isVisible { place() }
            panel.orderFrontRegardless()
        }
    }
}
