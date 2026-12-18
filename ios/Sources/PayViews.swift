import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

func qrImage(_ string: String) -> UIImage {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(string.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
          let cg = CIContext().createCGImage(output, from: output.extent) else { return UIImage() }
    return UIImage(cgImage: cg)
}

struct HoldToPay: View {
    let label: String
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var done = false
    @State private var glow = false

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Brand.peach)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xFF7A4D), Brand.ember], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(68, g.size.width * progress))
                    .opacity(progress > 0 ? 1 : 0)
                HStack(spacing: 10) {
                    Image(systemName: done ? "checkmark.circle.fill" : "hand.tap.fill")
                        .scaleEffect(glow ? 1.15 : 1)
                    Text(done ? "Signed" : (progress > 0 ? "Keep holding…" : label))
                }
                .font(.ln(18, .bold, rounded: true))
                .foregroundColor(progress > 0.45 ? .white : Brand.peachInk)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 68)
        .contentShape(Capsule())
        .shadow(color: Brand.ember.opacity(progress > 0 ? 0.45 : 0.15), radius: progress > 0 ? 18 : 8, y: 6)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { glow = true } }
        .onLongPressGesture(minimumDuration: 1.1, pressing: { pressing in
            if pressing {
                Haptics.tap()
                withAnimation(.linear(duration: 1.1)) { progress = 1 }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    if !done { withAnimation(.easeOut(duration: 0.25)) { progress = 0 } }
                }
            }
        }, perform: {
            done = true
            Haptics.success()
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                done = false
                progress = 0
            }
        })
    }
}

struct PayView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("pocketLimit") private var pocketLimit = 50
    @AppStorage("hideBalance") private var hideBalance = false
    @State private var shop = ""
    @State private var amount = ""
    @State private var signed: PayIntent? = nil
    @State private var error = ""
    @State private var showSettings = false
    @FocusState private var amountFocused: Bool

    private let quick = [200, 500, 1000, 2000]

    var cents: Int {
        let clean = amount.replacingOccurrences(of: ",", with: ".")
        return Int(((Double(clean) ?? 0) * 100).rounded())
    }

    var recentShops: [String] {
        var seen = Set<String>()
        return app.entries.filter { !$0.incoming }.map(\.other).filter { seen.insert($0).inserted }.prefix(4).map { $0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    pocket
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Who are you paying?").font(.ln(14, .semibold)).foregroundColor(Brand.muted)
                        HStack(spacing: 12) {
                            Image(systemName: "storefront.fill").foregroundColor(Brand.ember)
                            TextField("Shop or person", text: $shop)
                                .font(.ln(17, .semibold)).foregroundColor(Brand.ink)
                        }
                        .padding(.horizontal, 16).frame(height: 56)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
                        if !recentShops.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(recentShops, id: \.self) { s in
                                        chip(s, selected: shop == s) { shop = s }
                                    }
                                }
                            }
                        }
                    }
                    amountBox
                    if !error.isEmpty {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.ln(14, .semibold)).foregroundColor(Brand.warnInk)
                            .transition(.opacity)
                    }
                    HoldToPay(label: cents > 0 ? "Hold to pay \(euros(cents))" : "Hold to pay offline") { pay() }
                    HStack(spacing: 10) {
                        Image(systemName: "airplane").foregroundColor(Brand.strong)
                        Text("Works in airplane mode. The seller scans your code, and it settles when either phone is back online.")
                            .font(.ln(13)).foregroundColor(Brand.muted)
                    }
                    .padding(14)
                    .background(Brand.card2, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Pay")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill").foregroundColor(Brand.ink) }
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: Binding(get: { signed.map { SignedBox(intent: $0) } }, set: { signed = $0?.intent })) { box in
            PaymentQRView(intent: box.intent).presentationDetents([.large])
        }
    }

    private var pocket: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Offline pocket").font(.ln(14, .semibold)).foregroundColor(Brand.fog)
                Spacer()
                Label("Works offline", systemImage: "airplane")
                    .font(.ln(12, .bold)).foregroundColor(Color(hex: 0x121614))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Brand.cream, in: Capsule())
            }
            Text(hideBalance ? "••••" : euros(app.pocketCents))
                .font(.ln(46, .heavy, rounded: true))
                .foregroundColor(Brand.cream)
                .contentTransition(.numericText())
            GeometryReader { g in
                let used = min(1, Double(app.pocketCents) / Double(max(1, pocketLimit * 100)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(Brand.ember).frame(width: g.size.width * used)
                }
            }
            .frame(height: 8)
            Text("Limit €\(pocketLimit) · demo money in this test version")
                .font(.ln(12, .medium)).foregroundColor(Brand.fog)
        }
        .padding(22)
        .background(HeroBackground())
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .shadow(color: Brand.spruce.opacity(0.35), radius: 20, y: 12)
    }

    private var amountBox: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Amount").font(.ln(14, .semibold)).foregroundColor(Brand.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("€").font(.ln(40, .heavy, rounded: true)).foregroundColor(Brand.muted)
                TextField("0.00", text: $amount)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .font(.ln(58, .heavy, rounded: true))
                    .foregroundColor(Brand.strong)
            }
            HStack(spacing: 8) {
                ForEach(quick, id: \.self) { q in
                    chip(euros(q).replacingOccurrences(of: ".00", with: ""), selected: cents == q) {
                        amount = String(format: "%.2f", Double(q) / 100)
                    }
                }
            }
        }
        .padding(18)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(amountFocused ? Brand.ember : Brand.line, lineWidth: amountFocused ? 2 : 1))
        .animation(.easeOut(duration: 0.2), value: amountFocused)
    }

    private func chip(_ text: String, selected: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); withAnimation(.spring(response: 0.3)) { tap() } } label: {
            Text(text)
                .font(.ln(15, .bold, rounded: true))
                .foregroundColor(selected ? Brand.cream : Brand.ink)
                .padding(.horizontal, 16).frame(height: 40)
                .background(selected ? Brand.spruce : Brand.card2, in: Capsule())
        }
        .buttonStyle(PressScale())
    }

    private func pay() {
        withAnimation { error = "" }
        guard cents > 0 else { withAnimation { error = "Enter an amount first." }; Haptics.warn(); return }
        guard cents <= app.pocketCents else { withAnimation { error = "That's more than your offline pocket." }; Haptics.warn(); return }
        guard cents <= pocketLimit * 100 else { withAnimation { error = "That's over your offline limit of €\(pocketLimit)." }; Haptics.warn(); return }
        amountFocused = false
        let intent = app.wallet.sign(to: shop.isEmpty ? "Seller" : shop, cents: cents)
        withAnimation(.spring()) {
            app.pocketCents -= cents
            app.entries.insert(Entry(incoming: false, cents: cents, other: intent.to, date: Date(), settled: false), at: 0)
        }
        app.save()
        signed = intent
        amount = ""
    }
}

struct SignedBox: Identifiable {
    let intent: PayIntent
    var id: String { intent.n }
}

struct PaymentQRView: View {
    let intent: PayIntent
    @Environment(\.dismiss) private var dismiss
    @State private var appear = false
    @State private var pulse = false
    @State private var oldBrightness: CGFloat = 0.5

    var body: some View {
        VStack(spacing: 20) {
            Capsule().fill(Brand.line).frame(width: 44, height: 5).padding(.top, 10)
            VStack(spacing: 6) {
                Text("Show this to the seller").font(.ln(26, .heavy, rounded: true)).foregroundColor(Brand.ink)
                Text("\(euros(intent.amt)) to \(intent.to)").font(.ln(18, .semibold)).foregroundColor(Brand.muted)
            }
            ZStack {
                ForEach(0..<2, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 40)
                        .stroke(Brand.ember.opacity(pulse ? 0 : 0.5), lineWidth: 3)
                        .scaleEffect(pulse ? 1.18 : 1)
                        .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: pulse)
                }
                Image(uiImage: qrImage(intent.qrString))
                    .interpolation(.none).resizable().scaledToFit()
                    .padding(22)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 36))
                    .shadow(color: .black.opacity(0.15), radius: 24, y: 12)
            }
            .frame(width: 310, height: 310)
            .scaleEffect(appear ? 1 : 0.5)
            .opacity(appear ? 1 : 0)
            Label("Signed on this phone, no internet needed", systemImage: "checkmark.seal.fill")
                .font(.ln(15, .semibold)).foregroundColor(Brand.mintInk)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Brand.mint, in: Capsule())
            Text("Code works once only · \(intent.n.prefix(6))")
                .font(.ln(12, .medium, mono: true)).foregroundColor(Brand.muted)
            Spacer()
            PrimaryButton(title: "Done", color: Brand.spruce, textColor: Brand.cream) { dismiss() }
                .padding(.horizontal, 20)
        }
        .padding(.bottom, 20)
        .background(Brand.paper.ignoresSafeArea())
        .onAppear {
            oldBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1.0
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { appear = true }
            pulse = true
        }
        .onDisappear { UIScreen.main.brightness = oldBrightness }
    }
}
