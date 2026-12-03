import SwiftUI
import UIKit

/// Charred oak and amber: cream text on a dark barrel by night, ink on parchment
/// by day. Every token has a dark-mode twin.
enum Theme {
    static let ink = Color(light: 0x22150C, dark: 0xF5EADB)
    static let paper = Color(light: 0xF4EADB, dark: 0x0D0805)
    static let card = Color(light: 0xFFFBF4, dark: 0x1C130C)
    /// Top edge of a card: a touch lighter, as if lit from above.
    static let cardTop = Color(light: 0xFFFFFF, dark: 0x2A1C11)
    static let raised = Color(light: 0xEFE2CF, dark: 0x2B1D12)
    static let line = Color(light: 0xE2D2BA, dark: 0x382819)
    static let muted = Color(light: 0x7A6551, dark: 0xB49E85)
    /// Brass: labels, rules, small caps.
    static let brass = Color(light: 0x9C6B23, dark: 0xD6AC5E)
    /// The rim of a card, catching the light.
    static let rim = Color(light: 0xEED9B6, dark: 0x6A4E2E)
    static let glow = Color(light: 0xFBE3BC, dark: 0x4A2A12)
    static let floor = Color(light: 0xE9D9C1, dark: 0x050302)
    static let grain = Color(light: 0x6B4423, dark: 0xF3D9B1)
    static let shadow = Color(light: 0x5B3A1A, dark: 0x000000)
    static let amber = Color(light: 0xB35F17, dark: 0xE89A45)
    static let copper = Color(light: 0x8C3F12, dark: 0xF0B26B)
    static let green = Color(light: 0x2F7D4F, dark: 0x6BC48F)
    static let red = Color(light: 0xB42318, dark: 0xF2867A)
    static let gold = Color(hex: 0xE3B04B)
    static let silver = Color(hex: 0xA9B1BA)
    static let bronze = Color(hex: 0xB87333)
    static let barrel = Color(hex: 0x1A120C)

    static let tasterColors = ["#C2410C", "#2563EB", "#16A34A", "#DB2777", "#7C3AED", "#0891B2", "#CA8A04",
                               "#DC2626", "#4F46E5", "#059669", "#9333EA", "#EA580C"]

    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Serif navigation titles, to match the display type everywhere else.
    static func styleNavigationBars() {
        func serif(_ style: UIFont.TextStyle, _ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
            return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle, 34, .bold)]
        bar.titleTextAttributes = [.font: serif(.headline, 18, .semibold)]
    }

    static func medal(_ place: Int) -> Color {
        switch place {
        case 1: gold
        case 2: silver
        case 3: bronze
        default: muted
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    /// Blend toward another color, 0 (this) to 1 (other).
    func mix(_ other: Color, _ t: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(t)
        return Color(.sRGB, red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t),
                     blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1 + (a2 - a1) * t))
    }

    init(hexString: String?, fallback: Color = Theme.amber) {
        let s = (hexString ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 6, let v = UInt32(s, radix: 16) { self.init(hex: v) } else { self = fallback }
    }
}

// MARK: Building blocks

struct CardBackground: ViewModifier {
    var padding: CGFloat = 18
    var fill: Color = Theme.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [fill == Theme.card ? Theme.cardTop : fill, fill],
                                         startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)))
                    .shadow(color: Theme.shadow.opacity(0.16), radius: 18, y: 10)
                    .shadow(color: Theme.shadow.opacity(0.10), radius: 2, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Theme.rim, Theme.line.opacity(0.6)], startPoint: .top, endPoint: .bottom),
                                  lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 18, fill: Color = Theme.card) -> some View {
        modifier(CardBackground(padding: padding, fill: fill))
    }

    /// Rounded bordered input look used for every text field.
    func inputBox() -> some View {
        self
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .background(Theme.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
            .foregroundStyle(Theme.ink)
    }

    /// For a small text button's label: a touch area of at least 44 points, all of it tappable.
    func hitTarget() -> some View {
        padding(.vertical, 12).padding(.leading, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .padding(.vertical, -10)
    }

    /// Screen background used under every scroll view.
    func paperBackground() -> some View {
        background(Backdrop())
    }
}

/// Small uppercase label above a card or section.
struct Eyebrow: View {
    let text: String
    var color: Color = Theme.brass
    init(_ text: String, color: Color = Theme.brass) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy))
            .tracking(2)
            .foregroundStyle(color)
    }
}

/// Label, control, and an optional hint underneath.
struct FieldBlock<Content: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty {
                Text(label).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
            }
            content
            if let hint, !hint.isEmpty {
                Text(hint).font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Chip: View {
    let title: String
    let selected: Bool
    var dot: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background {
                if selected {
                    Capsule().fill(Foil.amber).shadow(color: Theme.amber.opacity(0.35), radius: 8, y: 4)
                } else {
                    Capsule().fill(Theme.card)
                }
            }
            .overlay(Capsule().strokeBorder(selected ? Color.white.opacity(0.3) : Theme.line, lineWidth: 1))
            .foregroundStyle(selected ? Color(hex: 0xFFF7EA) : Theme.ink)
            .animation(.snappy(duration: 0.2), value: selected)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.14), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled = true
    var tint: Color = Theme.amber

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.system(size: 17, weight: .semibold))
            .tracking(0.3)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .foregroundStyle(Color(hex: 0xFFF7EA))
            .background {
                Capsule()
                    .fill(LinearGradient(colors: [tint.mix(.white, 0.18), tint, tint.mix(.black, 0.28)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.02)],
                                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: tint.opacity(enabled ? 0.45 : 0), radius: pressed ? 6 : 16, y: pressed ? 3 : 9)
            }
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Capsule())
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.16), value: pressed)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: pressed) { _, p in p }
    }
}

struct OutlineButtonStyle: ButtonStyle {
    var tint: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .foregroundStyle(tint)
            .background(Capsule().fill(pressed ? Theme.raised : Theme.card))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [Theme.rim, Theme.line], startPoint: .top, endPoint: .bottom),
                                            lineWidth: 1))
            .contentShape(Capsule())
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.16), value: pressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: pressed) { _, p in p }
    }
}

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// A taster's colored initial (or emoji).
struct TasterBadge: View {
    let name: String
    var colorHex: String?
    var emoji: String? = nil
    var size: CGFloat = 32
    var photo: Data? = nil

    init(name: String, colorHex: String?, emoji: String? = nil, size: CGFloat = 32, photo: Data? = nil) {
        self.name = name
        self.colorHex = colorHex
        self.emoji = emoji
        self.size = size
        self.photo = photo
    }

    init(_ taster: Taster, size: CGFloat = 32) {
        self.init(name: taster.displayName, colorHex: taster.colorHex, emoji: taster.emoji, size: size, photo: taster.photo)
    }

    var body: some View {
        let tint = Color(hexString: colorHex)
        Group {
            if let img = ImageTools.image(photo) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                let initial = (emoji ?? "").isEmpty ? String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased() : emoji!
                Text(initial.isEmpty ? "?" : initial)
                    .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(
                        Circle().fill(LinearGradient(colors: [tint.mix(.white, 0.18), tint.mix(.black, 0.15)],
                                                     startPoint: .top, endPoint: .bottom))
                    )
            }
        }
        .overlay(Circle().strokeBorder(photo == nil ? Color.white.opacity(0.35) : tint, lineWidth: photo == nil ? 1 : max(1.5, size * 0.06)))
        .shadow(color: tint.opacity(0.35), radius: size * 0.12, y: size * 0.06)
        .accessibilityHidden(true)
    }
}

/// The brand mark: a Glencairn with a pour in it.
struct GlassMark: View {
    var size: CGFloat = 56
    var fill: Double = 0.45

    var body: some View {
        PourGlass(fill: fill, tone: Whiskey.tone(0.5))
            .frame(height: size)
            .accessibilityHidden(true)
    }
}

/// Big empty-state block.
struct EmptyBlock: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            GlassMark(size: 64)
            Text(title).font(Theme.display(22)).foregroundStyle(Theme.ink)
            Text(message).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }
}

/// The toast at the bottom of the screen.
struct Toast: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.ink, in: Capsule())
            .foregroundStyle(Theme.paper)
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .allowsHitTesting(false)
    }
}

/// A search box that lives in the page, so Cancel and Done in the toolbar always stay reachable.
struct SearchField: View {
    @Binding var text: String
    var prompt = "Search"
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField(prompt, text: $text)
                .focused($focused)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Theme.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}
