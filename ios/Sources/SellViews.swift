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

    private var cents: Int { Int(digits) ?? 0 }
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "⌫"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text(app.account?.shopName ?? "Your till")
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(Brand.muted)
                    Text(euros(cents))
                        .font(.system(size: 64, weight: .heavy, design: .rounded))
                        .foregroundColor(Brand.spruce)
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.3), value: cents)
                }
                .padding(.top, 10)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(keys, id: \.self) { k in
                        Button { press(k) } label: {
                            Text(k)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(Brand.ink)
                                .frame(maxWidth: .infinity, minHeight: 66)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(PressScale())
                    }
                }
                PrimaryButton(title: cents > 0 ? "Scan customer · \(euros(cents))" : "Enter an amount") {
                    if cents > 0 { scanning = true }
                }
                .opacity(cents > 0 ? 1 : 0.5)
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Till")
        }
        .fullScreenCover(isPresented: $scanning) {
            ScanScreen(expected: cents) { r in
                scanning = false
                handle(r)
            }
        }
        .sheet(item: Binding(get: { result.map { ResultBox(result: $0) } }, set: { result = $0?.result })) { box in
            ResultSheet(result: box.result)
                .presentationDetents([.medium])
        }
    }

    private func press(_ k: String) {
        Haptics.tap()
        switch k {
        case "C": digits = ""
        case "⌫": if !digits.isEmpty { digits.removeLast() }
        default: if digits.count < 6 { digits += k }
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
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 46, height: 46)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                }
                Spacer()
                Text("Scan the customer's code")
                    .font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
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
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(.white.opacity(0.85))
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
                    Image(systemName: "checkmark").font(.system(size: 48, weight: .heavy)).foregroundColor(Brand.mintInk)
                        .scaleEffect(pop ? 1 : 0.1)
                }
                Text(euros(p.amt)).font(.system(size: 52, weight: .heavy, design: .rounded)).foregroundColor(Brand.spruce)
                Text("Received · settles when either phone is online")
                    .font(.system(size: 16, weight: .semibold)).foregroundColor(Brand.muted)
                    .multilineTextAlignment(.center)
            case .problem(let message):
                ZStack {
                    Circle().fill(Brand.peach).frame(width: 110, height: 110).scaleEffect(pop ? 1 : 0.3)
                    Image(systemName: "exclamationmark").font(.system(size: 48, weight: .heavy)).foregroundColor(Brand.ember)
                        .scaleEffect(pop ? 1 : 0.1)
                }
                Text("Not accepted").font(.system(size: 30, weight: .heavy, design: .rounded))
                Text(message).font(.system(size: 16, weight: .medium)).foregroundColor(Brand.muted)
                    .multilineTextAlignment(.center)
            }
            PrimaryButton(title: "Done", color: Brand.spruce, textColor: Brand.paper) { dismiss() }
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxHeight: .infinity)
        .background(Brand.paper.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { pop = true } }
    }
}
