import SwiftUI

// The look: a rickhouse at night. Warm light falling on dark oak, labels with a
// fine brass rule, liquid that is the color of what's in the glass.

// MARK: Whiskey color

/// The color of a pour, from pale straw (young, low proof) to deep mahogany (old, barrel proof).
enum Whiskey {
    private static let stops: [(Double, UInt32, UInt32)] = [
        (0.00, 0xF4CF7A, 0xD99A33),
        (0.35, 0xEBA84B, 0xB8651A),
        (0.70, 0xD5822E, 0x8A3E0E),
        (1.00, 0xB25A1C, 0x5A2008),
    ]

    /// 0 (pale) to 1 (dark).
    static func depth(proof: Double?, age: Double?) -> Double {
        let a = min(1, max(0, ((age ?? 5) - 2) / 14))
        let p = min(1, max(0, ((proof ?? 100) - 80) / 60))
        return min(1, max(0, a * 0.6 + p * 0.4))
    }

    /// Light (top of the glass) and deep (bottom) colors for a depth.
    static func tone(_ depth: Double) -> (light: Color, deep: Color) {
        let d = min(1, max(0, depth))
        var lo = stops[0], hi = stops[stops.count - 1]
        for i in 0..<(stops.count - 1) where d >= stops[i].0 && d <= stops[i + 1].0 {
            lo = stops[i]; hi = stops[i + 1]
        }
        let t = hi.0 == lo.0 ? 0 : (d - lo.0) / (hi.0 - lo.0)
        return (mix(lo.1, hi.1, t), mix(lo.2, hi.2, t))
    }

    static func tone(proof: Double?, age: Double?) -> (light: Color, deep: Color) {
        tone(depth(proof: proof, age: age))
    }

    /// A blind pour: everyone's glass looks the same.
    static let blind = tone(0.45)

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) / 255 }
        return Color(.sRGB, red: ch(a, 16) + (ch(b, 16) - ch(a, 16)) * t,
                     green: ch(a, 8) + (ch(b, 8) - ch(a, 8)) * t,
                     blue: ch(a, 0) + (ch(b, 0) - ch(a, 0)) * t, opacity: 1)
    }
}

extension Pour {
    /// The liquid color for this pour, or the blind color while its name is hidden.
    func tone(hidden: Bool) -> (light: Color, deep: Color) {
        hidden ? Whiskey.blind : Whiskey.tone(proof: proofValue, age: ageValue)
    }
}

extension Bottle {
    var tone: (light: Color, deep: Color) { Whiskey.tone(proof: proof > 0 ? proof : nil, age: age) }
}

// MARK: The glass

/// A Glencairn glass outline in a rect (the bowl ends at 72% of the height).
struct GlassShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height, x = r.minX, y = r.minY
        func p(_ px: CGFloat, _ py: CGFloat) -> CGPoint { CGPoint(x: x + w * px, y: y + h * py) }
        var g = Path()
        g.move(to: p(0.33, 0.04))
        g.addLine(to: p(0.67, 0.04))
        g.addCurve(to: p(0.62, 0.72), control1: p(0.64, 0.28), control2: p(0.97, 0.52))
        g.addLine(to: p(0.57, 0.86))
        g.addQuadCurve(to: p(0.78, 0.94), control: p(0.74, 0.88))
        g.addLine(to: p(0.78, 0.97))
        g.addLine(to: p(0.22, 0.97))
        g.addLine(to: p(0.22, 0.94))
        g.addQuadCurve(to: p(0.43, 0.86), control: p(0.26, 0.88))
        g.addLine(to: p(0.38, 0.72))
        g.addCurve(to: p(0.33, 0.04), control1: p(0.03, 0.52), control2: p(0.36, 0.28))
        g.closeSubpath()
        return g
    }
}

/// A glass with whiskey in it. `fill` 0…1 of the bowl. Animated adds a gentle sway
/// to the surface; keep that for the one big glass on screen, not for lists.
struct PourGlass: View, Animatable {
    var fill: Double
    var tone: (light: Color, deep: Color) = Whiskey.tone(0.4)
    var animated = false
    var outline: Color = Theme.ink.opacity(0.55)

    var animatableData: Double {
        get { fill }
        set { fill = newValue }
    }

    var body: some View {
        Group {
            if animated {
                TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                    canvas(phase: tl.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(phase: 0)
            }
        }
        .aspectRatio(0.72, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func canvas(phase: Double) -> some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let glass = GlassShape().path(in: rect)
            let w = size.width, h = size.height
            let top = h * 0.13, bottom = h * 0.72
            let f = min(1, max(0, fill))
            let level = bottom - (bottom - top) * f
            // Faint glass body.
            ctx.fill(glass, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.02)]),
                                                  startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: w, y: h)))
            if f > 0.001 {
                ctx.drawLayer { layer in
                    layer.clip(to: glass)
                    layer.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: bottom + 0.5)))
                    var liquid = Path()
                    let amp = animated ? h * 0.012 : 0
                    liquid.move(to: CGPoint(x: 0, y: level))
                    var x: CGFloat = 0
                    while x <= w {
                        let y = level + amp * sin(Double(x / w) * .pi * 2.2 + phase * 2.1)
                        liquid.addLine(to: CGPoint(x: x, y: y))
                        x += max(1, w / 40)
                    }
                    liquid.addLine(to: CGPoint(x: w, y: h))
                    liquid.addLine(to: CGPoint(x: 0, y: h))
                    liquid.closeSubpath()
                    layer.fill(liquid, with: .linearGradient(Gradient(colors: [tone.light, tone.deep]),
                                                             startPoint: CGPoint(x: 0, y: level), endPoint: CGPoint(x: 0, y: bottom)))
                    // A bright line where the light catches the surface.
                    var meniscus = Path()
                    meniscus.move(to: CGPoint(x: 0, y: level))
                    x = 0
                    while x <= w {
                        meniscus.addLine(to: CGPoint(x: x, y: level + amp * sin(Double(x / w) * .pi * 2.2 + phase * 2.1)))
                        x += max(1, w / 40)
                    }
                    layer.stroke(meniscus, with: .color(Color.white.opacity(0.45)), lineWidth: max(1, w * 0.02))
                }
            }
            // Highlight down the left of the bowl.
            // Follows the inside of the wall and is clipped to the glass, so it never strays outside.
            var shine = Path()
            shine.move(to: CGPoint(x: w * 0.37, y: h * 0.18))
            shine.addQuadCurve(to: CGPoint(x: w * 0.36, y: h * 0.62), control: CGPoint(x: w * 0.20, y: h * 0.40))
            ctx.drawLayer { layer in
                layer.clip(to: glass)
                layer.stroke(shine, with: .color(Color.white.opacity(0.32)),
                             style: StrokeStyle(lineWidth: max(1, w * 0.035), lineCap: .round))
            }
            ctx.stroke(glass, with: .color(outline), lineWidth: max(1, w * 0.03))
        }
    }
}

// MARK: Backdrop

/// Warm light from above on dark oak, with a fine grain. Behind every screen.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Theme.paper
            RadialGradient(colors: [Theme.glow, Theme.glow.opacity(0)], center: UnitPoint(x: 0.5, y: -0.08),
                           startRadius: 10, endRadius: 560)
            LinearGradient(colors: [.clear, Theme.floor], startPoint: UnitPoint(x: 0.5, y: 0.55), endPoint: .bottom)
            Grain().opacity(0.5)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Wood grain and film grain, drawn once.
struct Grain: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 7)
            // Long faint grain lines.
            for _ in 0..<26 {
                let y0 = Double(rng.next() % 1000) / 1000 * size.height
                var p = Path()
                p.move(to: CGPoint(x: -20, y: y0))
                let bend = (Double(rng.next() % 200) - 100) * 0.4
                p.addCurve(to: CGPoint(x: size.width + 20, y: y0 + bend),
                           control1: CGPoint(x: size.width * 0.3, y: y0 - bend),
                           control2: CGPoint(x: size.width * 0.7, y: y0 + bend * 2))
                ctx.stroke(p, with: .color(Theme.grain.opacity(0.03 + Double(rng.next() % 4) / 100)), lineWidth: 0.6)
            }
            // Specks.
            for _ in 0..<900 {
                let x = Double(rng.next() % 10_000) / 10_000 * size.width
                let y = Double(rng.next() % 10_000) / 10_000 * size.height
                let a = Double(rng.next() % 7) / 100
                ctx.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(Theme.grain.opacity(a)))
            }
        }
        .drawingGroup()
    }
}

// MARK: Labels and type

/// Gold leaf: a metallic gradient for text and rules.
enum Foil {
    static let gold = LinearGradient(colors: [Color(hex: 0xF6DC92), Color(hex: 0xD4A443), Color(hex: 0xF2D27E), Color(hex: 0xB8862E)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    static let amber = LinearGradient(colors: [Color(hex: 0xF0A04B), Color(hex: 0xC46A1C), Color(hex: 0x9A4A10)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// "——  THE LINEUP  ——" with brass rules, for section headings.
struct Ornament: View {
    let text: String
    var trailing: AnyView? = nil

    init(_ text: String) { self.text = text }
    init<T: View>(_ text: String, @ViewBuilder trailing: () -> T) {
        self.text = text
        self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundStyle(Theme.brass)
            Text(text.uppercased())
                .font(.system(size: 11, weight: .heavy)).tracking(2)
                .foregroundStyle(Theme.brass)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Rectangle().fill(LinearGradient(colors: [Theme.brass.opacity(0.6), Theme.brass.opacity(0)],
                                            startPoint: .leading, endPoint: .trailing))
                .frame(minWidth: 12, maxHeight: 1)
            if let trailing { trailing }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A slow light sweep over gold text or a badge.
struct Shimmer: ViewModifier {
    @State private var x: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.35)
                        .rotationEffect(.degrees(18))
                        .offset(x: x * g.size.width * 1.4)
                        .blendMode(.plusLighter)
                }
                .mask(content)
                .allowsHitTesting(false)
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 2.4).delay(0.6).repeatForever(autoreverses: false)) { x = 1 }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }

    /// Rises into place a beat after the screen appears.
    func entrance(_ order: Int = 0) -> some View { modifier(Entrance(order: order)) }
}

struct Entrance: ViewModifier {
    let order: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(duration: 0.55, bounce: 0.2).delay(Double(min(order, 8)) * 0.05)) { shown = true }
            }
    }
}

/// Rays turning slowly behind a winner.
struct Rays: View {
    var color: Color = Theme.gold
    @State private var turn = false

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = max(size.width, size.height)
            for i in 0..<18 {
                let a = Double(i) / 18 * .pi * 2
                var p = Path()
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + cos(a - 0.06) * r, y: c.y + sin(a - 0.06) * r))
                p.addLine(to: CGPoint(x: c.x + cos(a + 0.06) * r, y: c.y + sin(a + 0.06) * r))
                p.closeSubpath()
                ctx.fill(p, with: .radialGradient(Gradient(colors: [color.opacity(0.28), color.opacity(0)]),
                                                  center: c, startRadius: 0, endRadius: r * 0.55))
            }
        }
        .rotationEffect(.degrees(turn ? 360 : 0))
        .onAppear { withAnimation(.linear(duration: 60).repeatForever(autoreverses: false)) { turn = true } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A dark, lit panel for hero moments (the live tasting, the winner): looks the same
/// in light and dark mode, like a bottle under a spotlight.
struct HeroPanel: ViewModifier {
    var cornerRadius: CGFloat = 26
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x3B2312), Color(hex: 0x1B110A), Color(hex: 0x0F0A06)],
                                   startPoint: .top, endPoint: .bottom)
                    RadialGradient(colors: [Color(hex: 0xE89A45).opacity(0.28), .clear], center: UnitPoint(x: 0.85, y: 0.0),
                                   startRadius: 0, endRadius: 320)
                    Grain().opacity(0.8)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .shadow(color: Color.black.opacity(0.35), radius: 24, y: 14)
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color(hex: 0xE3B04B).opacity(0.7), Color(hex: 0xE3B04B).opacity(0.08)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    func heroPanel(cornerRadius: CGFloat = 26) -> some View { modifier(HeroPanel(cornerRadius: cornerRadius)) }
}

/// A row of small glasses, one per pour: how far along a tasting is at a glance.
struct GlassRow: View {
    let fills: [(fill: Double, tone: (light: Color, deep: Color))]
    var height: CGFloat = 34

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(fills.enumerated()), id: \.offset) { _, f in
                PourGlass(fill: f.fill, tone: f.tone, outline: Color.white.opacity(0.55))
                    .frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}
