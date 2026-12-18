import AppKit
// Ovoz icon concepts, drawn on Apple's macOS icon grid (824 pt body in a 1024 canvas).
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
func squircle(_ r: NSRect) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.width * 0.225) }

func draw(_ concept: String, px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let k = CGFloat(px) / 1024
    let cg = ctx.cgContext
    cg.scaleBy(x: k, y: k)
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let path = squircle(body)
    // soft drop shadow like system icons
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = rgb(0x0A1540, 0.35); sh.shadowBlurRadius = 28; sh.shadowOffset = NSSize(width: 0, height: -12); sh.set()
    rgb(0x2140A8).setFill(); path.fill()
    NSGraphicsContext.restoreGraphicsState()

    path.addClip()
    let c = NSPoint(x: 512, y: 512)
    switch concept {
    case "A", "B", "D", "E":
        // lapis glaze: deeper at the bottom, a lighter sheen at the top
        NSGradient(colors: [rgb(0x3A63D8), rgb(0x2140A8), rgb(0x14286E)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
            .draw(in: body, angle: -90)
        NSGradient(colors: [rgb(0xFFFFFF, 0.18), rgb(0xFFFFFF, 0)])!.draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
        if concept == "D" || concept == "E" {
            // the O of Ovoz as a speech bubble, nudged up-right so the tail doesn't pull it off centre
            let ink = rgb(0xF7F9FC)
            let o = NSPoint(x: c.x + 18, y: c.y + 18)
            let ring = NSBezierPath(ovalIn: NSRect(x: o.x - 226, y: o.y - 226, width: 452, height: 452))
            ring.lineWidth = 92
            ink.setStroke(); ring.stroke()
            // tail: a soft wedge leaving the ring at about 7:30
            let tail = NSBezierPath()
            tail.move(to: NSPoint(x: o.x - 236, y: o.y - 92))
            tail.curve(to: NSPoint(x: o.x - 268, y: o.y - 262), controlPoint1: NSPoint(x: o.x - 246, y: o.y - 160), controlPoint2: NSPoint(x: o.x - 262, y: o.y - 220))
            tail.curve(to: NSPoint(x: o.x - 92, y: o.y - 236), controlPoint1: NSPoint(x: o.x - 220, y: o.y - 262), controlPoint2: NSPoint(x: o.x - 160, y: o.y - 246))
            tail.close(); ink.setFill(); tail.fill()
            if concept == "E" {
                rgb(0x3ED3DA).setFill()
                for (dx, h) in [(-72.0, 92.0), (0.0, 168.0), (72.0, 124.0)] {
                    NSBezierPath(roundedRect: NSRect(x: o.x + dx - 21, y: o.y - h / 2, width: 42, height: h), xRadius: 21, yRadius: 21).fill()
                }
            }
        } else if concept == "A" {
            // a bold O (Ovoz) with the voice in it: a glaze-turquoise core
            let ring = NSBezierPath(ovalIn: NSRect(x: c.x - 250, y: c.y - 250, width: 500, height: 500))
            ring.lineWidth = 104
            rgb(0xF6F8FB).setStroke(); ring.stroke()
            rgb(0x29C4CF).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - 74, y: c.y - 74, width: 148, height: 148)).fill()
        } else {
            // an O that opens to the right into two arcs of sound
            rgb(0xF6F8FB).setStroke()
            let o = NSBezierPath(); o.appendArc(withCenter: NSPoint(x: 452, y: 512), radius: 190, startAngle: 42, endAngle: 318)
            o.lineWidth = 92; o.lineCapStyle = .round; o.stroke()
            for (r, a) in [(300.0, 30.0), (400.0, 24.0)] {
                let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: 452, y: 512), radius: r, startAngle: -a, endAngle: a)
                arc.lineWidth = 58; arc.lineCapStyle = .round
                (r < 350 ? rgb(0x29C4CF) : rgb(0xF6F8FB, 0.55)).setStroke(); arc.stroke()
            }
        }
    default:
        // C: porcelain tile with a lapis O and turquoise core (Rishtan glaze on white)
        NSGradient(colors: [rgb(0xFFFFFF), rgb(0xE9EDF5)])!.draw(in: body, angle: -90)
        let ring = NSBezierPath(ovalIn: NSRect(x: c.x - 250, y: c.y - 250, width: 500, height: 500))
        ring.lineWidth = 104
        rgb(0x2140A8).setStroke(); ring.stroke()
        rgb(0x19A3B1).setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 74, y: c.y - 74, width: 148, height: 148)).fill()
    }
    // hairline inner edge, like glazed ceramic
    rgb(0xFFFFFF, 0.22).setStroke()
    let edge = squircle(body.insetBy(dx: 2, dy: 2)); edge.lineWidth = 4; edge.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = CommandLine.arguments[1]
if CommandLine.arguments.count > 2 {
    // final: full iconset for one concept
    let concept = CommandLine.arguments[2]
    for (px, name) in [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),(256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")] {
        try! draw(concept, px: px).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
    }
} else {
    // contact sheet: each concept large and at Dock-small size
    let sheet = NSImage(size: NSSize(width: 1500, height: 620))
    sheet.lockFocus()
    rgb(0xDDE2EA).setFill(); NSRect(x: 0, y: 0, width: 1500, height: 620).fill()
    for (i, cpt) in ["E", "E", "E"].enumerated() {
        let big = NSImage(size: NSSize(width: 440, height: 440)); big.addRepresentation(draw(cpt, px: 440))
        big.draw(in: NSRect(x: 30 + i * 490, y: 150, width: 440, height: 440))
        let small = NSImage(size: NSSize(width: 64, height: 64)); small.addRepresentation(draw(cpt, px: 128))
        small.draw(in: NSRect(x: 30 + i * 490 + 188, y: 50, width: 64, height: 64))
        let s2 = NSImage(size: NSSize(width: 32, height: 32)); s2.addRepresentation(draw(cpt, px: 64))
        s2.draw(in: NSRect(x: 30 + i * 490 + 270, y: 66, width: 32, height: 32))
        (cpt as NSString).draw(at: NSPoint(x: 30 + i * 490, y: 60), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 28)])
    }
    sheet.unlockFocus()
    let rep = NSBitmapImageRep(data: sheet.tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/sheet.png"))
}
