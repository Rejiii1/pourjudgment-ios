import SwiftUI
import UIKit

/// Charred oak and amber: cream text on a dark barrel by night, ink on parchment
/// by day. Every token has a dark-mode twin.
enum Theme {
    static let ink = Color(light: 0x23170F, dark: 0xF3E8D8)
    static let paper = Color(light: 0xF8F2E8, dark: 0x120D09)
    static let card = Color(light: 0xFFFDF9, dark: 0x1F1711)
    static let raised = Color(light: 0xF1E7D8, dark: 0x2A2017)
    static let line = Color(light: 0xE4D6C2, dark: 0x3A2D21)
    static let muted = Color(light: 0x7D6B5A, dark: 0xB09C86)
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
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(fill)
                    .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 1))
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
        background(Theme.paper.ignoresSafeArea())
    }
}

/// Small uppercase label above a card or section.
struct Eyebrow: View {
    let text: String
    var color: Color = Theme.muted
    init(_ text: String, color: Color = Theme.muted) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(1.4)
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
            .background(selected ? Theme.amber : Theme.card, in: Capsule())
            .overlay(Capsule().stroke(selected ? Theme.amber : Theme.line, lineWidth: 1))
            .foregroundStyle(selected ? Color.white : Theme.ink)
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
        styled(configuration)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: configuration.isPressed) { _, pressed in pressed }
    }

    @ViewBuilder
    private func styled(_ configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(.white)
            .contentShape(Capsule())
        // Glass is decoration only: interactive glass inside a button label can take the
        // touch on device, and without a content shape only the text itself is tappable.
        if #available(iOS 26.0, *) {
            label
                .glassEffect(.regular.tint(tint.opacity(enabled ? 1 : 0.45)), in: .capsule)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.snappy(duration: 0.14), value: configuration.isPressed)
        } else {
            label
                .background(tint.opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45), in: Capsule())
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
        }
    }
}

struct OutlineButtonStyle: ButtonStyle {
    var tint: Color = Theme.ink

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .foregroundStyle(tint)
            .contentShape(Capsule())
        if #available(iOS 26.0, *) {
            label
                .glassEffect(.regular, in: .capsule)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.snappy(duration: 0.14), value: configuration.isPressed)
        } else {
            label
                .background(configuration.isPressed ? Theme.line.opacity(0.4) : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
        }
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

    var body: some View {
        let initial = (emoji ?? "").isEmpty ? String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased() : emoji!
        Text(initial.isEmpty ? "?" : initial)
            .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hexString: colorHex), in: Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// Glencairn glass drawn in code: the brand mark, used on empty states.
struct GlassMark: View {
    var size: CGFloat = 56
    var fill: Double = 0.45

    var body: some View {
        Canvas { ctx, s in
            let w = s.width, h = s.height
            var glass = Path()
            glass.move(to: CGPoint(x: w * 0.36, y: h * 0.06))
            glass.addLine(to: CGPoint(x: w * 0.64, y: h * 0.06))
            glass.addCurve(to: CGPoint(x: w * 0.6, y: h * 0.72), control1: CGPoint(x: w * 0.62, y: h * 0.3),
                           control2: CGPoint(x: w * 0.88, y: h * 0.55))
            glass.addLine(to: CGPoint(x: w * 0.56, y: h * 0.86))
            glass.addLine(to: CGPoint(x: w * 0.7, y: h * 0.9))
            glass.addLine(to: CGPoint(x: w * 0.7, y: h * 0.95))
            glass.addLine(to: CGPoint(x: w * 0.3, y: h * 0.95))
            glass.addLine(to: CGPoint(x: w * 0.3, y: h * 0.9))
            glass.addLine(to: CGPoint(x: w * 0.44, y: h * 0.86))
            glass.addLine(to: CGPoint(x: w * 0.4, y: h * 0.72))
            glass.addCurve(to: CGPoint(x: w * 0.36, y: h * 0.06), control1: CGPoint(x: w * 0.12, y: h * 0.55),
                           control2: CGPoint(x: w * 0.38, y: h * 0.3))
            glass.closeSubpath()
            let top = h * (0.72 - 0.4 * fill)
            ctx.drawLayer { layer in
                layer.clip(to: glass)
                layer.fill(Path(CGRect(x: 0, y: top, width: w, height: h * 0.72 - top + 1)),
                           with: .linearGradient(Gradient(colors: [Color(hex: 0xF0A54A), Color(hex: 0x9A4A10)]),
                                                 startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: h * 0.72)))
            }
            ctx.stroke(glass, with: .color(Theme.ink.opacity(0.85)), lineWidth: max(1.5, w * 0.035))
        }
        .frame(width: size * 0.8, height: size)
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
