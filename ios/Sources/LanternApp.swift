import SwiftUI

@main
struct LanternApp: App {
    @StateObject private var app: AppState
    @StateObject private var chain: SolanaService

    init() {
        let state = AppState()
        _app = StateObject(wrappedValue: state)
        _chain = StateObject(wrappedValue: SolanaService(address: state.wallet.address))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(chain)
                .tint(Brand.ember)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("reduceMotion") private var reduceMotion = false
    @AppStorage("appLock") private var appLock = false
    @Environment(\.scenePhase) private var phase
    @State private var locked = false

    private var scheme: ColorScheme? {
        appearance == "light" ? .light : (appearance == "dark" ? .dark : nil)
    }

    var body: some View {
        ZStack {
            if app.signedIn {
                HomeView().transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else {
                AuthFlow().transition(.opacity)
            }
            if locked {
                LockScreen { unlock() }.transition(.opacity).zIndex(10)
            }
        }
        .id(textScale)
        .preferredColorScheme(scheme)
        .transaction { if reduceMotion { $0.animation = nil } }
        .onChange(of: phase) { p in
            if p == .background, appLock, app.signedIn { locked = true }
            if p == .active, locked { unlock() }
        }
    }

    private func unlock() {
        Biometrics.check(reason: "Unlock Lantern") { ok in
            if ok { withAnimation(.easeOut(duration: 0.25)) { locked = false } }
        }
    }
}

struct LockScreen: View {
    let retry: () -> Void
    var body: some View {
        ZStack {
            HeroBackground().ignoresSafeArea()
            VStack(spacing: 20) {
                LanternMark(light: true, flicker: true).frame(width: 110)
                Text("Lantern is locked").font(.ln(24, .heavy, rounded: true)).foregroundColor(Brand.cream)
                Button(action: retry) {
                    Label("Unlock", systemImage: "faceid")
                        .font(.ln(17, .bold, rounded: true))
                        .foregroundColor(Color(hex: 0x121614))
                        .padding(.horizontal, 30).frame(height: 54)
                        .background(Brand.ember, in: Capsule())
                }
            }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        let role = app.account?.role ?? .both
        TabView {
            WalletView().tabItem { Label("Wallet", systemImage: "wallet.pass.fill") }
            if role.canBuy {
                PayView().tabItem { Label("Pay", systemImage: "qrcode") }
            }
            if role.canSell {
                SellView().tabItem { Label("Till", systemImage: "storefront.fill") }
            }
            ActivityView().tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
            SupportView().tabItem { Label("Help", systemImage: "bubble.left.and.text.bubble.right.fill") }
        }
    }
}
