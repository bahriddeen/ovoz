import SwiftUI

/// How loud the speaker is, smoothed and remembered: everything that moves with the voice reads from here.
final class Voice: ObservableObject {
    @Published private(set) var moving = false          // speaking, or the last movement still travelling outward
    private(set) var trail = [CGFloat](repeating: 0, count: 120)   // newest first, one per 1/60 s
    private var target: CGFloat = 0
    private var last = 0.0
    private var generation = 0

    /// Speech RMS is about 0.01...0.2: a square root spreads it over 0...1.
    func hear(_ rms: Float) {
        target = min(1, sqrt(CGFloat(rms)) * 2.6)
        generation += 1
        if !moving { last = 0; moving = true }
    }

    func hush() {
        target = 0
        let g = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self, self.generation == g else { return }
            self.trail = Array(repeating: 0, count: self.trail.count)
            self.moving = false
        }
    }

    /// Moves on to this frame's time. Several views may ask within one frame; the trail keeps one pace whatever the display's.
    func step(_ now: Double) {
        if last == 0 || now - last > 0.5 { last = now - 1 / 60 }
        while now - last >= 1 / 60 {
            last += 1 / 60
            let flutter = 0.72 + 0.28 * abs(sin(last * 10.5) * sin(last * 4.1))   // microphone levels come ~20 times a second
            trail.removeLast()
            trail.insert(trail[0] + (target * flutter - trail[0]) * 0.24, at: 0)
        }
    }
}

/// The Ovoz cloth (as on the website, site/src/lib/adras.ts): the icon's O in voice bars, repeated outward like the rings
/// of an adras weave. Each column is one thread. When someone speaks the threads move, from the eye outward.
struct Weave {
    var eye: CGPoint
    var first: CGFloat              // radius of the first ring
    var gap: CGFloat                // from ring to ring
    var thick: CGFloat
    var pitch: CGFloat = 13         // from thread to thread; a bar is 0.6 of it, as in the icon
    static let stretch = 1.22, power = 1.55

    /// A fixed "random" number per thread, so the dyed edges look hand-tied and never flicker.
    static func hash(_ a: Int, _ b: Int) -> CGFloat {
        let s = sin(CGFloat(a) * 127.1 + CGFloat(b) * 311.7) * 43758.5453
        return s - s.rounded(.down)
    }

    private func edge(_ r: CGFloat, _ dx: CGFloat) -> CGFloat {
        let k = dx / (r * Weave.stretch)
        return k >= 1 || r <= 0 ? 0 : r * pow(1 - pow(k, Weave.power), 1 / Weave.power)
    }

    /// One path of threads per colour. `trail`: recent loudness, newest first.
    func paths(_ size: CGSize, colors: Int, trail: [CGFloat]?) -> [Path] {
        var out = [Path](repeating: Path(), count: colors)
        let half = pitch * 0.3, rough = pitch * 0.7
        let reach = max(hypot(eye.x, eye.y), hypot(size.width - eye.x, eye.y), hypot(eye.x, size.height - eye.y), hypot(size.width - eye.x, size.height - eye.y))
        let rings = Int(((reach - first) / gap).rounded(.up)) + 2
        for i in Int((-eye.x / pitch).rounded(.down))...Int(((size.width - eye.x) / pitch).rounded(.up)) {
            let x = eye.x + CGFloat(i) * pitch, dx = abs(CGFloat(i) * pitch)
            let loud = trail.map { $0[min($0.count - 1, Int(Double(abs(i)) * 1.2))] } ?? 0
            for ring in 0..<max(1, rings) {
                let r = first + CGFloat(ring) * gap
                if dx >= r * Weave.stretch { continue }     // this thread passes beside the ring
                let outer = edge(r, dx) + (Weave.hash(i, ring) - 0.5) * rough + loud * pitch * (0.6 + 1.2 * Weave.hash(i, ring + 3))
                let inner = edge(r - thick, dx)
                if outer < half * 1.5 { continue }
                let hole = inner > 0 ? inner + (Weave.hash(i, ring + 40) - 0.5) * rough : 0
                func thread(_ a: CGFloat, _ b: CGFloat) {
                    guard b - a > half * 2, b > 0, a < size.height else { return }
                    out[ring % colors].move(to: CGPoint(x: x, y: a + half))
                    out[ring % colors].addLine(to: CGPoint(x: x, y: b - half))
                }
                if hole <= half { thread(eye.y - outer, eye.y + outer) }
                else { thread(eye.y - outer, eye.y - hole); thread(eye.y + hole, eye.y + outer) }
            }
        }
        return out
    }
}

/// Draws the weave over a coloured ground. Costs nothing while nobody speaks: it's drawn once and left alone. While
/// someone does, recognition needs the processor, so it moves 60 times a second even on a 120 Hz display.
struct Cloth: View {
    @ObservedObject var voice: Voice
    var ground = Theme.cloth
    var threads = Theme.threads
    let weave: (CGSize) -> Weave
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: still || !voice.moving)) { time in
            Canvas(rendersAsynchronously: false) { ctx, size in
                if voice.moving { voice.step(time.date.timeIntervalSinceReferenceDate) }
                let w = weave(size)
                for (path, color) in zip(w.paths(size, colors: threads.count, trail: voice.moving && !still ? voice.trail : nil), threads) {
                    ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: w.pitch * 0.6, lineCap: .round))
                }
            }
        }
        .background(ground).accessibilityHidden(true)
    }
}
