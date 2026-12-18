import SwiftUI
import AVFoundation

final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var finished = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning { session.stopRunning() }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !finished,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = obj.stringValue else { return }
        finished = true
        onCode?(value)
    }
}

struct ScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController {
        let c = ScannerController()
        c.onCode = onCode
        return c
    }
    func updateUIViewController(_ controller: ScannerController, context: Context) {}
}

enum ScanResult: Equatable {
    case ok(PayIntent)
    case problem(String)
}

struct SellView: View {
    @EnvironmentObject var app: AppState
    @State private var digits = ""
    @State private var scanning = false
    @State private var result: ScanResult? = nil
    @State private var showSettings = false

    private var cents: Int { Int(digits) ?? 0 }
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "⌫"]

    private var todayTotal: Int {
        app.entries.filter { $0.incoming && Calendar.current.isDateInToday($0.date) }.map(\.cents).reduce(0, +)
    }
    private var todayCount: Int {
        app.entries.filter { $0.incoming && Calendar.current.isDateInToday($0.date) }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                display
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(keys, id: \.self) { k in
                        Button { press(k) } label: {
                            Group {
                                if k == "⌫" { Image(systemName: "delete.left.fill") } else { Text(k) }
                            }
                            .font(.ln(28, .bold, rounded: true))
                            .foregroundColor(k == "C" ? Brand.warnInk : Brand.ink)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(k == "C" ? Brand.warnBg : Brand.card, in: RoundedRectangle(cornerRadius: 22))
                            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                        }
                        .buttonStyle(PressScale())
                    }
                }
                PrimaryButton(title: cents > 0 ? "Scan customer · \(euros(cents))" : "Enter an amount", icon: "qrcode.viewfinder") {
                    if cents > 0 { scanning = true } else { Haptics.warn() }
                }
                .opacity(cents > 0 ? 1 : 0.55)
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Till")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill").foregroundColor(Brand.ink) }
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(isPresented: $scanning) {
            ScanScreen(expected: cents) { r in
                scanning = false
                handle(r)
            }
        }
        .sheet(item: Binding(get: { result.map { ResultBox(result: $0) } }, set: { result = $0?.result })) { box in
            ResultSheet(result: box.result).presentationDetents([.medium])
        }
    }

    private var display: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(app.account?.shopName ?? "Your till", systemImage: "storefront.fill")
                    .font(.ln(14, .semibold)).foregroundColor(Brand.fog)
                Spacer()
                Text("Today \(euros(todayTotal)) · \(todayCount) sales")
                    .font(.ln(12, .bold)).foregroundColor(Color(hex: 0x121614))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Brand.cream, in: Capsule())
            }
            Text(euros(cents))
                .font(.ln(60, .heavy, rounded: true))
                .foregroundColor(Brand.cream)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.3), value: cents)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text("Type the price, then scan the customer's code. Works without internet.")
                .font(.ln(12, .medium)).foregroundColor(Brand.fog)
        }
        .padding(20)
        .background(HeroBackground())
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .shadow(color: Brand.spruce.opacity(0.3), radius: 18, y: 10)
    }

    private func press(_ k: String) {
        Haptics.tap()
        switch k {
        case "C": digits = ""
        case "⌫": if !digits.isEmpty { digits.removeLast() }
        default: if digits.count < 6 && !(digits.isEmpty && k == "0") { digits += k }
        }
    }

    private func handle(_ code: String) {
        guard let intent = PayIntent.parse(code) else {
            Haptics.warn(); result = .problem("That isn't a Lantern payment code."); return
        }
        guard Wallet.verify(intent) else {
            Haptics.warn(); result = .problem("The signature doesn't check out. Don't accept this one."); return
        }
        guard !app.usedNonces.contains(intent.n) else {
            Haptics.warn(); result = .problem("This code was already used. Ask for a new one."); return
        }
        if intent.amt != cents {
            Haptics.warn(); result = .problem("Amount doesn't match: code is \(euros(intent.amt)), till says \(euros(cents)).")
            return
        }
        app.usedNonces.insert(intent.n)
        withAnimation(.spring()) {
            app.entries.insert(Entry(incoming: true, cents: intent.amt,
                                     other: "Wallet " + String(intent.from.prefix(4)) + "…" + String(intent.from.suffix(4)),
                                     date: Date(), settled: false), at: 0)
        }
        app.save()
        Haptics.success()
        digits = ""
        result = .ok(intent)
    }
}

struct ResultBox: Identifiable {
    let result: ScanResult
    var id: String {
        switch result {
        case .ok(let p): return p.n
        case .problem(let m): return m
        }
    }
}

struct ScanScreen: View {
    let expected: Int
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sweep = false

    var body: some View {
        ZStack {
            ScannerView(onCode: onCode).ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.ln(18, .bold))
                            .foregroundColor(.white)
                            .frame(width: 46, height: 46)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                }
                Spacer()
                Text("Scan the customer's code")
                    .font(.ln(22, .bold, rounded: true)).foregroundColor(.white)
                ZStack {
                    RoundedRectangle(cornerRadius: 34).stroke(Color.white, lineWidth: 5)
                    Capsule().fill(Brand.ember)
                        .frame(height: 5)
                        .shadow(color: Brand.ember, radius: 10)
                        .padding(.horizontal, 18)
                        .offset(y: sweep ? 120 : -120)
                }
                .frame(width: 280, height: 280)
                Text("Charging \(euros(expected)) · works without internet")
                    .font(.ln(15, .semibold)).foregroundColor(.white.opacity(0.85))
                Spacer()
            }
            .padding(20)
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { sweep = true } }
    }
}

struct ResultSheet: View {
    let result: ScanResult
    @Environment(\.dismiss) private var dismiss
    @State private var pop = false

    var body: some View {
        VStack(spacing: 16) {
            switch result {
            case .ok(let p):
                ZStack {
                    Circle().fill(Brand.mint).frame(width: 110, height: 110).scaleEffect(pop ? 1 : 0.3)
                    Image(systemName: "checkmark").font(.ln(48, .heavy)).foregroundColor(Brand.mintInk)
                        .scaleEffect(pop ? 1 : 0.1)
                }
                Text(euros(p.amt)).font(.ln(52, .heavy, rounded: true)).foregroundColor(Brand.strong)
                Text("Received · settles when either phone is online")
                    .font(.ln(16, .semibold)).foregroundColor(Brand.muted)
                    .multilineTextAlignment(.center)
            case .problem(let message):
                ZStack {
                    Circle().fill(Brand.peach).frame(width: 110, height: 110).scaleEffect(pop ? 1 : 0.3)
                    Image(systemName: "exclamationmark").font(.ln(48, .heavy)).foregroundColor(Brand.ember)
                        .scaleEffect(pop ? 1 : 0.1)
                }
                Text("Not accepted").font(.ln(30, .heavy, rounded: true))
                Text(message).font(.ln(16, .medium)).foregroundColor(Brand.muted)
                    .multilineTextAlignment(.center)
            }
            PrimaryButton(title: "Done", color: Brand.spruce, textColor: Brand.cream) { dismiss() }
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxHeight: .infinity)
        .background(Brand.paper.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { pop = true } }
    }
}
