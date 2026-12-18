import AppKit
import SwiftUI

/// Ovoz uses the Mac's own colours and type so it sits next to Finder and Settings without looking pasted on.
/// The one colour of its own is glaze, the turquoise of the icon, kept for "listening" and "done".
enum Theme {
    static let glaze = Color(red: 0.25, green: 0.83, blue: 0.86)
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
    static func menuBar(active: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let o = NSPoint(x: 9.6, y: 9.4)
            let ring = NSBezierPath(ovalIn: NSRect(x: o.x - 6.4, y: o.y - 6.4, width: 12.8, height: 12.8))
            ring.lineWidth = 1.9
            NSColor.black.setStroke(); ring.stroke()
            let tail = NSBezierPath()
            tail.move(to: NSPoint(x: o.x - 6.7, y: o.y - 2.4))
            tail.line(to: NSPoint(x: o.x - 7.6, y: o.y - 7.6))
            tail.line(to: NSPoint(x: o.x - 2.4, y: o.y - 6.7))
            tail.close(); NSColor.black.setFill(); tail.fill()
            let bars: [(CGFloat, CGFloat)] = active ? [(-2.4, 3.6), (0, 6.4), (2.4, 4.6)] : [(-2.4, 2.6), (0, 4.6), (2.4, 3.2)]
            for (dx, h) in bars {
                NSBezierPath(roundedRect: NSRect(x: o.x + dx - 0.75, y: o.y - h / 2, width: 1.5, height: h), xRadius: 0.75, yRadius: 0.75).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
