import SwiftUI

@main
struct LanternApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.light)
                .tint(Brand.ember)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            if app.signedIn {
                HomeView().transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else {
                AuthFlow().transition(.opacity)
            }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        let role = app.account?.role ?? .both
        TabView {
            if role.canBuy {
                PayView().tabItem { Label("Pay", systemImage: "qrcode") }
            }
            if role.canSell {
                SellView().tabItem { Label("Till", systemImage: "storefront") }
            }
            ActivityView().tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
            SupportView().tabItem { Label("Help", systemImage: "questionmark.bubble") }
        }
    }
}
