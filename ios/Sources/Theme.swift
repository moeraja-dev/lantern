import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum Brand {
    static let spruce = Color(hex: 0x0E3B3A)
    static let spruceDeep = Color(hex: 0x0A2B2A)
    static let spruceLight = Color(hex: 0x16504D)
    static let paper = Color(hex: 0xF6F3EC)
    static let ink = Color(hex: 0x121614)
    static let ember = Color(hex: 0xFF5A36)
    static let peach = Color(hex: 0xFFE3D9)
    static let mint = Color(hex: 0xDFF3E8)
    static let mintInk = Color(hex: 0x11633B)
    static let muted = Color(hex: 0x6B736F)
    static let fog = Color(hex: 0xCFE0DA)
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func thud() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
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

/// The Lantern logo. `light` draws it in paper colour for dark backgrounds.
struct LanternMark: View {
    var light = false
    var flicker = false
    @State private var phase = false

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / 64
            let bodyColor = light ? Brand.paper : Brand.spruce
            let inner = light ? Brand.spruce : Brand.paper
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
    var color: Color = Brand.ember
    var textColor: Color = Brand.ink
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, minHeight: 58)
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
            Text(label).font(.system(size: 14, weight: .semibold)).foregroundColor(Brand.muted)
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
            .font(.system(size: 17))
            .padding(.horizontal, 16)
            .frame(height: 54)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.black.opacity(0.06)))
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
        .font(.system(size: 13, weight: .medium))
        .foregroundColor(Brand.muted)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.black.opacity(0.04), in: Capsule())
    }
}

func euros(_ cents: Int) -> String {
    String(format: "€%d.%02d", cents / 100, cents % 100)
}
