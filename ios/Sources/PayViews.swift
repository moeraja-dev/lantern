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

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Brand.peach)
                Capsule().fill(Brand.ember).frame(width: max(64, g.size.width * progress))
                    .opacity(progress > 0 ? 1 : 0)
                HStack(spacing: 10) {
                    Image(systemName: done ? "checkmark" : "hand.tap.fill")
                    Text(done ? "Signed" : (progress > 0 ? "Keep holding…" : label))
                }
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(progress > 0.45 ? .white : Color(hex: 0x7A2410))
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 64)
        .contentShape(Capsule())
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

struct PocketCard: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Offline pocket").font(.system(size: 14, weight: .semibold)).foregroundColor(Brand.fog)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "airplane")
                    Text("Works offline")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Brand.ink)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Brand.paper, in: Capsule())
            }
            Text(euros(app.pocketCents))
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundColor(Brand.paper)
                .contentTransition(.numericText())
            Text(app.wallet.shortAddress)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundColor(Brand.fog)
        }
        .padding(22)
        .background(
            ZStack {
                LinearGradient(colors: [Brand.spruceLight, Brand.spruce], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Brand.ember.opacity(0.35)).frame(width: 180).blur(radius: 50).offset(x: 120, y: -60)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

struct PayView: View {
    @EnvironmentObject var app: AppState
    @State private var shop = ""
    @State private var amount = ""
    @State private var signed: PayIntent? = nil
    @State private var error = ""

    var cents: Int {
        let clean = amount.replacingOccurrences(of: ",", with: ".")
        return Int(((Double(clean) ?? 0) * 100).rounded())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PocketCard()
                    Field(label: "Who are you paying?", text: $shop)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Amount").font(.system(size: 14, weight: .semibold)).foregroundColor(Brand.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("€").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundColor(Brand.muted)
                            TextField("0.00", text: $amount)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 56, weight: .heavy, design: .rounded))
                                .foregroundColor(Brand.spruce)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 8)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    }
                    if !error.isEmpty {
                        Text(error).font(.system(size: 14, weight: .semibold)).foregroundColor(Brand.ember)
                    }
                    HoldToPay(label: "Hold to pay offline") { pay() }
                    DemoNote(text: "Test version: demo money only, no real Solana is moved.")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Pay")
        }
        .sheet(item: Binding(get: { signed.map { SignedBox(intent: $0) } }, set: { signed = $0?.intent })) { box in
            PaymentQRView(intent: box.intent)
                .presentationDetents([.large])
        }
    }

    private func pay() {
        error = ""
        guard cents > 0 else { error = "Enter an amount first."; return }
        guard cents <= app.pocketCents else { error = "That's more than your offline pocket."; return }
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

    var body: some View {
        VStack(spacing: 22) {
            Capsule().fill(Color.black.opacity(0.15)).frame(width: 44, height: 5).padding(.top, 10)
            Text("Show this to the seller")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
            Text("\(euros(intent.amt)) to \(intent.to)")
                .font(.system(size: 18, weight: .semibold)).foregroundColor(Brand.muted)
            ZStack {
                RoundedRectangle(cornerRadius: 36)
                    .stroke(Brand.ember.opacity(pulse ? 0 : 0.5), lineWidth: 3)
                    .scaleEffect(pulse ? 1.12 : 1)
                Image(uiImage: qrImage(intent.qrString))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(22)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 36))
                    .shadow(color: .black.opacity(0.12), radius: 20, y: 10)
            }
            .frame(width: 310, height: 310)
            .scaleEffect(appear ? 1 : 0.5)
            .opacity(appear ? 1 : 0)
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill").foregroundColor(Brand.mintInk)
                Text("Signed on this phone, no internet needed")
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Brand.mintInk)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Brand.mint, in: Capsule())
            Spacer()
            PrimaryButton(title: "Done", color: Brand.spruce, textColor: Brand.paper) { dismiss() }
                .padding(.horizontal, 20)
        }
        .padding(.bottom, 20)
        .background(Brand.paper.ignoresSafeArea())
        .onAppear {
            UIScreen.main.brightness = 1.0
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { appear = true }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}
