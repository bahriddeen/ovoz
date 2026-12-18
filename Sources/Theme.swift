import AppKit
import SwiftUI

/// Ovoz uses the Mac's own colours and type so it sits next to Finder and Settings without looking pasted on.
/// Its one colour of its own is the pomegranate red of the icon.
enum Theme {
    static let ink = Color(nsColor: .labelColor)
    static let muted = Color(nsColor: .secondaryLabelColor)
    static let faint = Color(nsColor: .tertiaryLabelColor)
    static let raised = Color(nsColor: .quaternarySystemFill)
    static let hairline = Color(nsColor: .separatorColor)
}

/// Light, dark, or whatever the Mac uses.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { ["system": "Match System", "light": "Light", "dark": "Dark"][rawValue]! }
    var ns: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// A key as it's printed on the keyboard.
struct Keycap: View {
    let text: String
    var large = false
    var body: some View {
        Text(text)
            .font(.system(size: large ? 17 : 11, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, large ? 8 : 5).padding(.vertical, large ? 2 : 1)
            .background(RoundedRectangle(cornerRadius: large ? 8 : 5, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: large ? 8 : 5, style: .continuous).stroke(Theme.hairline))
    }
}

/// The Ovoz mark (speech-bubble O with a voice inside), drawn for the menu bar as a template image.
enum Mark {
    /// The icon's O of voice bars, with fewer bars to stay crisp at 18 pt. While dictating the hole closes:
    /// every bar runs full height, so the mark visibly "speaks".
    static func menuBar(active: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let c = NSPoint(x: 9, y: 9), R: CGFloat = 7.5, r: CGFloat = 3.4, n = 5
            let pitch = 2 * R / CGFloat(n), w: CGFloat = 1.8
            NSColor.black.setFill()
            for i in 0..<n {
                let dx = -R + pitch * (CGFloat(i) + 0.5)
                let H = (R * R - dx * dx).squareRoot()
                let h = !active && abs(dx) < r ? (r * r - dx * dx).squareRoot() : 0
                for (y0, y1) in h > 0 ? [(c.y + h, c.y + H), (c.y - H, c.y - h)] : [(c.y - H, c.y + H)] {
                    NSBezierPath(roundedRect: NSRect(x: c.x + dx - w / 2, y: y0, width: w, height: y1 - y0), xRadius: w / 2, yRadius: w / 2).fill()
                }
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
