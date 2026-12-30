import AppKit
// Ovoz icon, drawn on Apple's macOS icon grid (824 pt body in a 1024 canvas).
//   swift Tests/make-icon.swift sheet <out.png>          all concepts, large and at Dock/Finder sizes
//   swift Tests/make-icon.swift icon <dir.iconset> <id>  one concept as an iconset (then: iconutil -c icns)

func rgb(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
func squircle(_ r: NSRect) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.width * 0.225) }
func bar(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat, _ w: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x - w / 2, y: y0, width: w, height: y1 - y0), xRadius: w / 2, yRadius: w / 2)
}

struct Concept { let id: String; let ground: UInt32; let ink: UInt32; let mark: String; var bars = 7 }
let concepts = [
    Concept(id: "red7", ground: 0xA3241B, ink: 0xFBF4EC, mark: "ring"),
    Concept(id: "red5", ground: 0xA3241B, ink: 0xFBF4EC, mark: "ring", bars: 5),
    Concept(id: "green7", ground: 0x0E5A4C, ink: 0xF3EFE4, mark: "ring"),
    Concept(id: "ink7", ground: 0x15171C, ink: 0xF4F1EA, mark: "ring"),
    Concept(id: "apricot7", ground: 0xE9A93F, ink: 0x2A1A0E, mark: "ring"),
    Concept(id: "white7", ground: 0xF7F6F3, ink: 0xA3241B, mark: "ring"),
]

func draw(_ k: Concept, px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let path = squircle(body)
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = rgb(0x000000, 0.28); sh.shadowBlurRadius = 24; sh.shadowOffset = NSSize(width: 0, height: -10); sh.set()
    rgb(k.ground).setFill(); path.fill()
    NSGraphicsContext.restoreGraphicsState()
    path.addClip()
    // the faintest top light, so the tile isn't dead flat next to system icons
    NSGradient(colors: [rgb(0xFFFFFF, 0.07), rgb(0xFFFFFF, 0)])!.draw(in: NSRect(x: 100, y: 512, width: 824, height: 412), angle: -90)
    rgb(k.ink).setFill(); rgb(k.ink).setStroke()
    let c = NSPoint(x: 512, y: 512)

    switch k.mark {
    case "ring":
        // the O of Ovoz built from a voice: vertical bars that trace a ring
        let n = k.bars, R: CGFloat = 272, r: CGFloat = n == 5 ? 140 : 128
        let pitch = 2 * R / CGFloat(n), w = pitch * 0.6
        for i in 0..<n {
            let dx = -R + pitch * (CGFloat(i) + 0.5)
            let H = sqrt(max(0, R * R - dx * dx))
            let h = abs(dx) < r ? sqrt(r * r - dx * dx) : 0
            if h > 0 {
                bar(c.x + dx, c.y + h, c.y + H, w).fill()
                bar(c.x + dx, c.y - H, c.y - h, w).fill()
            } else {
                bar(c.x + dx, c.y - H, c.y + H, w).fill()
            }
        }
    case "pill":
        // the thing you see while dictating: a dark capsule with a voice in it
        let cap = NSRect(x: c.x - 300, y: c.y - 118, width: 600, height: 236)
        NSBezierPath(roundedRect: cap, xRadius: 118, yRadius: 118).fill()
        rgb(0xFFFFFF).setFill()
        for (i, h) in [70.0, 128, 176, 112, 150, 84, 50].enumerated() {
            bar(c.x + CGFloat(i - 3) * 62, c.y - h / 2, c.y + h / 2, 30).fill()
        }
    default:
        // a spoken line that turns into a written o
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 210, y: 470))
        p.curve(to: NSPoint(x: 360, y: 500), controlPoint1: NSPoint(x: 260, y: 470), controlPoint2: NSPoint(x: 310, y: 560))
        p.curve(to: NSPoint(x: 512, y: 380), controlPoint1: NSPoint(x: 400, y: 450), controlPoint2: NSPoint(x: 430, y: 380))
        p.curve(to: NSPoint(x: 660, y: 520), controlPoint1: NSPoint(x: 600, y: 380), controlPoint2: NSPoint(x: 660, y: 440))
        p.curve(to: NSPoint(x: 512, y: 660), controlPoint1: NSPoint(x: 660, y: 600), controlPoint2: NSPoint(x: 600, y: 660))
        p.curve(to: NSPoint(x: 400, y: 540), controlPoint1: NSPoint(x: 440, y: 660), controlPoint2: NSPoint(x: 400, y: 610))
        p.curve(to: NSPoint(x: 600, y: 420), controlPoint1: NSPoint(x: 400, y: 450), controlPoint2: NSPoint(x: 520, y: 420))
        p.curve(to: NSPoint(x: 814, y: 470), controlPoint1: NSPoint(x: 700, y: 420), controlPoint2: NSPoint(x: 760, y: 470))
        p.lineWidth = 58; p.lineCapStyle = .round; p.lineJoinStyle = .round
        p.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func png(_ rep: NSBitmapImageRep, _ path: String) { try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }

let args = CommandLine.arguments
if args[1] == "sheet" {
    // each concept large, then at 128, 64 and 32 px on light and dark grounds
    let cell = 300, W = cell * concepts.count, Hh = 300 + 200
    let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: Hh, bitsPerSample: 8, samplesPerPixel: 4,
                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
    rgb(0xECECEC).setFill(); NSRect(x: 0, y: 100, width: W, height: Hh).fill()
    rgb(0x1E1E1E).setFill(); NSRect(x: 0, y: 0, width: W, height: 100).fill()
    for (i, k) in concepts.enumerated() {
        let x = CGFloat(i * cell)
        NSImage(size: NSSize(width: 280, height: 280), flipped: false) { _ in draw(k, px: 560).draw(in: NSRect(x: 0, y: 0, width: 280, height: 280)); return true }
            .draw(in: NSRect(x: x + 10, y: 200, width: 280, height: 280))
        for (j, s) in [64, 32].enumerated() {
            let img = NSImage(size: NSSize(width: s, height: s)); img.addRepresentation(draw(k, px: s * 2))
            img.draw(in: NSRect(x: x + 40 + CGFloat(j) * 100, y: 120, width: CGFloat(s), height: CGFloat(s)))
            img.draw(in: NSRect(x: x + 40 + CGFloat(j) * 100, y: 20, width: CGFloat(s), height: CGFloat(s)))
        }
        NSAttributedString(string: k.id, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: NSColor.black])
            .draw(at: NSPoint(x: x + 14, y: 470))
    }
    NSGraphicsContext.restoreGraphicsState()
    png(sheet, args[2])
} else {
    let dir = args[2], k = concepts.first { $0.id == args[3] }!
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for s in [16, 32, 128, 256, 512] {
        png(draw(k, px: s), "\(dir)/icon_\(s)x\(s).png")
        png(draw(k, px: s * 2), "\(dir)/icon_\(s)x\(s)@2x.png")
    }
}
