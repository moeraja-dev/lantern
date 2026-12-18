import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(UIColor(hex: hex)) }
    /// A colour that switches between light and dark mode.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Brand {
    // fixed brand colours
    static let spruce = Color(hex: 0x0E3B3A)
    static let spruceDeep = Color(hex: 0x0A2B2A)
    static let spruceLight = Color(hex: 0x16504D)
    static let cream = Color(hex: 0xF6F3EC)
    static let ember = Color(hex: 0xFF5A36)
    static let fog = Color(hex: 0xCFE0DA)
    // adaptive colours
    static let paper = Color.dyn(0xF6F3EC, 0x0B1716)
    static let card = Color.dyn(0xFFFFFF, 0x14231F)
    static let card2 = Color.dyn(0xEFEBE2, 0x1B2D29)
    static let ink = Color.dyn(0x121614, 0xEEF0EA)
    static let muted = Color.dyn(0x6B736F, 0x93A39D)
    static let strong = Color.dyn(0x0E3B3A, 0x9FE0CF)
    static let line = Color.dyn(0xE6E1D6, 0x243733)
    static let peach = Color.dyn(0xFFE3D9, 0x3A1F17)
    static let peachInk = Color.dyn(0x7A2410, 0xFFB49F)
    static let mint = Color.dyn(0xDFF3E8, 0x123326)
    static let mintInk = Color.dyn(0x11633B, 0x7FE0A9)
    static let warnBg = Color.dyn(0xFFF1EC, 0x33201A)
    static let warnInk = Color.dyn(0xA3301A, 0xFF9E86)
}

extension Font {
    /// App font that follows the user's text size setting.
    static func ln(_ size: CGFloat, _ weight: Font.Weight = .regular, rounded: Bool = false, mono: Bool = false) -> Font {
        let scale = UserDefaults.standard.object(forKey: "textScale") as? Double ?? 1.0
        let design: Font.Design = mono ? .monospaced : (rounded ? .rounded : .default)
        return .system(size: size * CGFloat(scale), weight: weight, design: design)
    }
}

enum Haptics {
    private static var on: Bool { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }
    static func tap() { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func thud() { if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    static func success() { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func warn() { if on { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
}

/// The flame inside the lantern, drawn in a 64x64 box.
struct FlameShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 64
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        path.move(to: p(32, 28))
        path.addCurve(to: p(37.5, 40.5), control1: p(36.5, 33.5), control2: p(37.5, 36.5))
        path.addQuadCurve(to: p(32, 46), control: p(37.5, 46))
        path.addQuadCurve(to: p(26.5, 40.5), control: p(26.5, 46))
        path.addCurve(to: p(32, 28), control1: p(26.5, 36.5), control2: p(27.5, 33.5))
        path.closeSubpath()
        return path
    }
}

/// The Lantern logo. `light` draws it in cream for dark backgrounds.
struct LanternMark: View {
    var light = false
    var flicker = false
    @State private var phase = false

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / 64
            let bodyColor = light ? Brand.cream : Brand.spruce
            let inner = light ? Brand.spruce : Brand.cream
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 3 * s).fill(bodyColor)
                    .frame(width: 20 * s, height: 8 * s).offset(x: 22 * s, y: 4 * s)
                RoundedRectangle(cornerRadius: 12 * s).fill(bodyColor)
                    .frame(width: 44 * s, height: 46 * s).offset(x: 10 * s, y: 12 * s)
                RoundedRectangle(cornerRadius: 6 * s).fill(inner)
                    .frame(width: 30 * s, height: 32 * s).offset(x: 17 * s, y: 19 * s)
                ForEach(0..<3, id: \.self) { i in
                    let xs: [CGFloat] = [20, 38, 20]
                    let ys: [CGFloat] = [22, 22, 42]
                    Rectangle().fill(bodyColor).frame(width: 6 * s, height: 6 * s)
                        .offset(x: xs[i] * s, y: ys[i] * s)
                }
                FlameShape().fill(Brand.ember)
                    .frame(width: g.size.width, height: g.size.width)
                    .scaleEffect(x: phase ? 1.04 : 0.97, y: phase ? 1.08 : 0.95, anchor: UnitPoint(x: 0.5, y: 0.72))
                    .shadow(color: Brand.ember.opacity(flicker ? 0.7 : 0), radius: phase ? 10 * s : 5 * s)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            guard flicker else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { phase = true }
        }
    }
}

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var color: Color = Brand.ember
    var textColor: Color = Color(hex: 0x121614)
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.ln(17, .bold, rounded: true))
            .foregroundColor(textColor)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(color, in: Capsule())
        }
        .buttonStyle(PressScale())
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct Field: View {
    let label: String
    @Binding var text: String
    var secure = false
    var keyboard: UIKeyboardType = .default
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.ln(14, .semibold)).foregroundColor(Brand.muted)
            Group {
                if secure {
                    SecureField("", text: $text)
                } else {
                    TextField("", text: $text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .font(.ln(17))
            .foregroundColor(Brand.ink)
            .padding(.horizontal, 16)
            .frame(height: 54)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
        }
    }
}

struct DemoNote: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
            Text(text)
        }
        .font(.ln(13, .medium))
        .foregroundColor(Brand.muted)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Brand.card2, in: Capsule())
    }
}

/// A rounded card used across the app.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Brand.line, lineWidth: 1))
    }
}

/// Deep green gradient used behind hero cards.
struct HeroBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Brand.spruceLight, Brand.spruce, Brand.spruceDeep],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Brand.ember.opacity(0.35)).frame(width: 220).blur(radius: 60).offset(x: 130, y: -70)
            Circle().fill(Color.white.opacity(0.06)).frame(width: 160).blur(radius: 30).offset(x: -140, y: 80)
        }
    }
}

struct Toast: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.ln(15, .semibold))
            .foregroundColor(Brand.cream)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(Brand.spruce, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

func euros(_ cents: Int) -> String {
    String(format: "€%d.%02d", cents / 100, abs(cents % 100))
}
