import AppKit

/// Snapshot build only (Tests/snapshot.sh): renders each page in light and dark to PNGs, then quits.
enum Snapshot {
    static func run(_ c: Controller, to dir: String) {
        let saved = c.settings.appearance
        var steps: [(String, () -> Void)] = []
        for mode in [Appearance.light, .dark] {
            for p in Page.allCases {
                steps.append(("\(mode.rawValue)-\(p.rawValue)", { c.settings.appearance = mode; HubWindow.show(c, page: p) }))
            }
            steps.append(("\(mode.rawValue)-onboarding", { OnboardingWindow.show(c) }))
        }
        steps.append(("pill-listening", {
            c.pill.model.levels = (0..<18).map { CGFloat(abs(sin(Double($0) * 0.7))) * 0.8 }
            c.pill.model.preview = "Let's meet on Tuesday at three"
            c.pill.set(.listening(handsFree: true, command: false))
        }))
        func next(_ i: Int) {
            guard i < steps.count else { c.settings.appearance = saved; NSApp.terminate(nil); return }
            steps[i].1()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                let w = steps[i].0.hasPrefix("pill") ? NSApp.windows.first { $0 is NSPanel && $0.frame.width == 520 } : (steps[i].0.hasSuffix("onboarding")
                    ? NSApp.windows.first { $0.title.isEmpty && $0.isVisible && $0.styleMask.contains(.titled) && $0.frame.width == 600 }
                    : NSApp.windows.first { $0.frameAutosaveName == "OvozWindow" })
                if let v = w?.contentView?.superview ?? w?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(steps[i].0).png"))
                }
                if steps[i].0.hasSuffix("onboarding") { NSApp.windows.first { $0.frame.width == 600 }?.orderOut(nil) }
                next(i + 1)
            }
        }
        next(0)
    }
}
