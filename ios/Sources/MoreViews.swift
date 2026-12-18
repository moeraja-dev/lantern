import SwiftUI

struct ActivityView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    let pending = app.entries.filter { !$0.settled }.count
                    if pending > 0 {
                        HStack(spacing: 12) {
                            Image(systemName: "wifi.slash").font(.system(size: 20, weight: .bold))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(pending) waiting to settle").font(.system(size: 16, weight: .bold))
                                Text("They go through when you're back online.").font(.system(size: 13))
                            }
                            Spacer()
                        }
                        .foregroundColor(Color(hex: 0xA3301A))
                        .padding(16)
                        .background(Color(hex: 0xFFF1EC), in: RoundedRectangle(cornerRadius: 20))
                        Button {
                            Haptics.success()
                            app.settleAll()
                        } label: {
                            Label("Simulate back online", systemImage: "wifi")
                                .font(.system(size: 15, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(Brand.mint, in: Capsule())
                                .foregroundColor(Brand.mintInk)
                        }
                        .buttonStyle(PressScale())
                    }
                    if app.entries.isEmpty {
                        VStack(spacing: 12) {
                            LanternMark(flicker: true).frame(width: 80)
                            Text("Nothing yet").font(.system(size: 20, weight: .bold))
                            Text("Payments you make or take will show up here.")
                                .font(.system(size: 15)).foregroundColor(Brand.muted)
                        }
                        .padding(.top, 80)
                    }
                    ForEach(app.entries) { e in
                        HStack(spacing: 14) {
                            Image(systemName: e.incoming ? "arrow.down.left" : "arrow.up.right")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(e.incoming ? Brand.mintInk : Brand.ember)
                                .frame(width: 48, height: 48)
                                .background(e.incoming ? Brand.mint : Brand.peach, in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.other).font(.system(size: 16, weight: .semibold))
                                Text(e.date, style: .time).font(.system(size: 13)).foregroundColor(Brand.muted)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text((e.incoming ? "+" : "−") + euros(e.cents))
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                Text(e.settled ? "Settled" : "Settling")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(e.settled ? Brand.mintInk : Color(hex: 0xA3301A))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(e.settled ? Brand.mint : Color(hex: 0xFFF1EC), in: Capsule())
                            }
                        }
                        .padding(14)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(20)
            }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Activity")
        }
    }
}

struct SupportView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.openURL) private var openURL

    private let faqs: [(String, String)] = [
        ("How can I pay with no signal?",
         "Lantern signs the payment on your phone and shows it as a QR code. The seller's phone checks it without internet. Whichever phone gets signal first sends it to Solana."),
        ("Is my money safe?",
         "Your keys never leave your phone and Lantern never holds your money. Only keep small amounts in your offline pocket, like cash in your wallet."),
        ("What if a payment doesn't settle?",
         "Sellers set a limit for unsettled payments, so the risk stays small. You'll see every payment's status in Activity."),
        ("I forgot my password",
         "Log out, tap 'Forgot password?' and we'll email you a reset link.")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hi \(app.account?.name.components(separatedBy: " ").first ?? "there") 👋")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                        Text("Ask anything about Lantern.").foregroundColor(Brand.muted)
                    }
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.system(size: 20, weight: .bold)).foregroundColor(Brand.ember)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lantern assistant").font(.system(size: 16, weight: .bold))
                            Text("AI help chat is coming in the next version.").font(.system(size: 13)).foregroundColor(Brand.muted)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))

                    ForEach(faqs.indices, id: \.self) { i in
                        let q = faqs[i]
                        DisclosureGroup {
                            Text(q.1).font(.system(size: 15)).foregroundColor(Brand.muted).padding(.top, 6)
                        } label: {
                            Text(q.0).font(.system(size: 16, weight: .semibold)).foregroundColor(Brand.ink)
                        }
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    }

                    PrimaryButton(title: "Talk to a human · email us", color: Brand.spruce, textColor: Brand.paper) {
                        if let url = URL(string: "mailto:info@mohammad2026.com?subject=Lantern%20help") { openURL(url) }
                    }
                    .padding(.top, 6)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your wallet address").font(.system(size: 13, weight: .semibold)).foregroundColor(Brand.muted)
                        Text(app.wallet.address).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))

                    Button("Log out") { app.signOut() }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Brand.ember)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .padding(20)
            }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Help")
        }
    }
}
