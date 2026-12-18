import AppKit
import AVFoundation
import SwiftUI

/// First launch, one thing per screen: the two permissions macOS requires, the fn key, then a try.
/// No account and nothing else to set up.
final class OnboardingWindow: NSObject, NSWindowDelegate {
    private static var current: OnboardingWindow?
    private let window: NSWindow
    private let c: Controller

    static func show(_ c: Controller) {
        if current == nil { current = OnboardingWindow(c) }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        current!.window.makeKeyAndOrderFront(nil)
    }

    private init(_ c: Controller) {
        self.c = c
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 440),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = .windowBackgroundColor
        window.center()
        window.delegate = self
        let host = NSHostingView(rootView: OnboardingView(c: c, settings: c.settings, close: { [weak self] in self?.window.close() }))
        host.sizingOptions = []
        window.contentView = host
    }

    func windowWillClose(_ n: Notification) {
        c.settings.onboarded = true
        c.talk.start()
        OnboardingWindow.current = nil
        NSApp.setActivationPolicy(.accessory)
    }
}

struct OnboardingView: View {
    let c: Controller
    @ObservedObject var settings: Settings
    let close: () -> Void

    enum Step: Int, CaseIterable { case welcome, microphone, accessibility, fnKey, practice }
    @State private var step = Step.welcome
    @State private var mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var ax = Inserter.trusted
    @State private var fnOK = !FnKey.conflicts
    @State private var practice = ""
    private let timer = Timer.publish(every: 0.8, on: .main, in: .common).autoconnect()

    private var steps: [Step] { Step.allCases.filter { $0 != .fnKey || settings.talkKey == .fn } }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if step != .welcome {
                Text("Step \(index) of \(steps.count - 1)").font(.callout).foregroundStyle(.secondary).padding(.bottom, 14)
            }
            Group {
                switch step {
                case .welcome: welcome
                case .microphone:
                    page("Let Ovoz hear you",
                         "Ovoz listens only while you hold the key. Sound never leaves this Mac.",
                         done: mic, doneText: "Microphone allowed") {
                        Button("Allow microphone") { askMic() }.buttonStyle(.borderedProminent)
                    }
                case .accessibility:
                    page("Let Ovoz type for you",
                         "So Ovoz can see the \(settings.talkKey.short) key and type where your cursor is. Turn on Ovoz in the list that opens.",
                         done: ax, doneText: "Accessibility allowed") {
                        Button("Open Accessibility settings") {
                            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
                        }.buttonStyle(.borderedProminent)
                    }
                case .fnKey:
                    page("Free up the fn key",
                         fnOK ? "fn is free for Ovoz." : "fn also \(FnKey.conflictName). Set “Press 🌐 key to” to “Do Nothing”.",
                         done: fnOK, doneText: "fn is ready") {
                        Button("Open Keyboard settings") { FnKey.openSettings() }.buttonStyle(.borderedProminent)
                    }
                case .practice: practiceStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            footer
        }
        .padding(.horizontal, 40).padding(.top, 48).padding(.bottom, 28)
        .frame(width: 600, height: 440)
        .controlSize(.large)
        .onReceive(timer) { _ in refresh() }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let icon = NSApp.applicationIconImage { Image(nsImage: icon).resizable().frame(width: 72, height: 72) }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Hold")
                Keycap(text: settings.talkKey.short, large: true)
                Text("and speak.")
            }
            .font(.system(size: 28, weight: .semibold))
            Text("Ovoz types what you say into any app. Free, offline, \(Catalog.languages.count) languages.")
                .font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func page<Action: View>(_ title: String, _ detail: String, done: Bool, doneText: String, @ViewBuilder action: () -> Action) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 28, weight: .semibold))
            Text(detail).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Group {
                if done {
                    Label(doneText, systemImage: "checkmark.circle.fill").font(.body.weight(.medium)).foregroundStyle(.green)
                } else {
                    action()
                }
            }
            .padding(.top, 8)
        }
    }

    private var practiceStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try it").font(.system(size: 28, weight: .semibold))
            HStack(spacing: 6) {
                Text("Click in the box, hold")
                Keycap(text: settings.talkKey.short)
                Text("and say something.")
            }
            .font(.title3).foregroundStyle(.secondary)
            TextEditor(text: $practice).font(.system(size: 15)).scrollContentBackground(.hidden)
                .padding(8).frame(height: 96)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.hairline))
            Text("Listening for \(settings.languages.compactMap { Catalog.language($0)?.native }.joined(separator: ", ")).")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") { move(-1) }
            }
            Spacer()
            switch step {
            case .welcome: Button("Get started") { move(1) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            case .practice: Button("Start using Ovoz") { close() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            default:
                let done = step == .microphone ? mic : step == .accessibility ? ax : fnOK
                if done { Button("Continue") { move(1) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
                else { Button("Skip for now") { move(1) } }
            }
        }
    }

    private func move(_ d: Int) {
        let i = min(max(index + d, 0), steps.count - 1)
        withAnimation(.easeOut(duration: 0.18)) { step = steps[i] }
    }

    private func askMic() {
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async {
                mic = ok
                if !ok { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) }
            }
        }
    }

    /// Permissions change in System Settings, so look again often; move on by itself once a step is done.
    private func refresh() {
        let wasDone = (step == .microphone && mic) || (step == .accessibility && ax) || (step == .fnKey && fnOK)
        mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        ax = Inserter.trusted
        fnOK = !FnKey.conflicts
        if ax { c.talk.start() }
        let nowDone = (step == .microphone && mic) || (step == .accessibility && ax) || (step == .fnKey && fnOK)
        if nowDone && !wasDone {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if self.step != .practice { move(1) } }
        }
    }
}
