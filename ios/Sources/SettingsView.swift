import SwiftUI
import LocalAuthentication

enum Biometrics {
    static func check(reason: String, done: @escaping (Bool) -> Void) {
        let ctx = LAContext()
        var err: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication // Face ID / Touch ID, falls back to passcode
        guard ctx.canEvaluatePolicy(policy, error: &err) else { done(true); return }
        ctx.evaluatePolicy(policy, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var chain: SolanaService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("haptics") private var haptics = true
    @AppStorage("currency") private var currency = "EUR"
    @AppStorage("hideBalance") private var hideBalance = false
    @AppStorage("appLock") private var appLock = false
    @AppStorage("reduceMotion") private var reduceMotion = false
    @AppStorage("pocketLimit") private var pocketLimit = 50

    @State private var showSecret = false
    @State private var confirmReset = false
    @State private var exportURL: URL? = nil

    private let sizes: [(String, Double)] = [("Small", 0.9), ("Default", 1.0), ("Large", 1.12), ("Larger", 1.25), ("Huge", 1.4)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    profileCard
                    section("Appearance", "paintbrush.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Theme").font(.ln(15, .semibold)).foregroundColor(Brand.ink)
                            Picker("Theme", selection: $appearance) {
                                Text("System").tag("system")
                                Text("Light").tag("light")
                                Text("Dark").tag("dark")
                            }
                            .pickerStyle(.segmented)
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Text size").font(.ln(15, .semibold)).foregroundColor(Brand.ink)
                                Spacer()
                                Text(sizes.first { $0.1 == textScale }?.0 ?? "Custom")
                                    .font(.ln(14, .semibold)).foregroundColor(Brand.ember)
                            }
                            HStack(spacing: 8) {
                                ForEach(sizes.indices, id: \.self) { i in
                                    let item = sizes[i]
                                    Button {
                                        Haptics.tap()
                                        textScale = item.1
                                    } label: {
                                        Text("A")
                                            .font(.system(size: 13 + 5 * CGFloat(item.1 * 2 - 1.8), weight: .bold, design: .rounded))
                                            .foregroundColor(textScale == item.1 ? Brand.cream : Brand.ink)
                                            .frame(maxWidth: .infinity, minHeight: 46)
                                            .background(textScale == item.1 ? Brand.spruce : Brand.card2,
                                                        in: RoundedRectangle(cornerRadius: 14))
                                    }
                                    .buttonStyle(PressScale())
                                }
                            }
                            Text("Preview: this is how text will look.")
                                .font(.ln(15)).foregroundColor(Brand.muted)
                        }
                        Divider()
                        toggle("Haptic feedback", "Little taps when you press things", $haptics)
                        toggle("Reduce motion", "Fewer animations", $reduceMotion)
                    }

                    section("Wallet", "wallet.pass.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Show values in").font(.ln(15, .semibold)).foregroundColor(Brand.ink)
                            Picker("Currency", selection: $currency) {
                                Text("€ Euro").tag("EUR")
                                Text("$ Dollar").tag("USD")
                                Text("£ Pound").tag("GBP")
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: currency) { _ in Task { await chain.loadPrice() } }
                        }
                        Divider()
                        toggle("Hide balances", "Show •••• until you tap the eye", $hideBalance)
                        Divider()
                        Stepper(value: $pocketLimit, in: 10...500, step: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Offline spending limit").font(.ln(15, .semibold)).foregroundColor(Brand.ink)
                                Text("€\(pocketLimit) max you can pay without signal").font(.ln(13)).foregroundColor(Brand.muted)
                            }
                        }
                        Divider()
                        row("Back up wallet key", "key.fill", Brand.ember) {
                            Biometrics.check(reason: "Show your wallet backup key") { ok in if ok { showSecret = true } }
                        }
                        row("Copy wallet address", "doc.on.doc") {
                            UIPasteboard.general.string = app.wallet.address
                            Haptics.success()
                        }
                    }

                    section("Security", "lock.fill") {
                        toggle("Lock with Face ID", "Ask for Face ID or passcode when Lantern opens", $appLock)
                        Divider()
                        row("Change password", "key.horizontal.fill") { app.signOut(); app.go(.forgot) }
                        row("Log out", "rectangle.portrait.and.arrow.right") { dismiss(); app.signOut() }
                    }

                    section("Your data", "tray.full.fill") {
                        if let exportURL {
                            ShareLink(item: exportURL) {
                                rowLabel("Share export file", "square.and.arrow.up", Brand.strong)
                            }
                        } else {
                            row("Export my data", "square.and.arrow.up") { exportURL = app.exportData(chainTxs: chain.txs) }
                        }
                        row("Clear activity history", "trash") {
                            withAnimation { app.entries = [] }
                            app.save()
                            Haptics.success()
                        }
                        row("Reset app", "exclamationmark.arrow.circlepath", Brand.warnInk) { confirmReset = true }
                    }

                    section("About", "info.circle.fill") {
                        HStack {
                            Text("Version").font(.ln(15)).foregroundColor(Brand.ink)
                            Spacer()
                            Text("0.2 (test)").font(.ln(15, .semibold)).foregroundColor(Brand.muted)
                        }
                        row("Website", "globe") { openURL(URL(string: "https://lantern.minz.email")!) }
                        row("Open source code", "chevron.left.forwardslash.chevron.right") {
                            openURL(URL(string: "https://github.com/moeraja-dev/lantern")!)
                        }
                        row("Email support", "envelope.fill") {
                            openURL(URL(string: "mailto:paylantern@gmail.com?subject=Lantern%20help")!)
                        }
                    }
                }
                .padding(20)
            }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }.font(.ln(16, .bold)).foregroundColor(Brand.ember)
                }
            }
        }
        .sheet(isPresented: $showSecret) { SecretSheet(secret: app.wallet.exportSecret) }
        .confirmationDialog("Reset Lantern?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset app (keeps wallet key)", role: .destructive) { dismiss(); app.resetApp() }
        } message: {
            Text("This deletes your account, activity and settings from this phone. Your wallet key stays, so your money is safe.")
        }
    }

    private var profileCard: some View {
        HStack(spacing: 14) {
            Text(String(app.account?.name.prefix(1) ?? "L").uppercased())
                .font(.ln(24, .heavy, rounded: true))
                .foregroundColor(Brand.cream)
                .frame(width: 58, height: 58)
                .background(Brand.ember, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(app.account?.name ?? "Lantern user").font(.ln(18, .bold)).foregroundColor(Brand.ink)
                Text(app.account?.email ?? "").font(.ln(14)).foregroundColor(Brand.muted)
                Text((app.account?.role ?? .both).title).font(.ln(12, .bold)).foregroundColor(Brand.mintInk)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Brand.mint, in: Capsule())
            }
            Spacer()
        }
        .padding(18)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Brand.line))
    }

    private func section<C: View>(_ title: String, _ icon: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.ln(14, .bold)).foregroundColor(Brand.muted).padding(.leading, 6)
            VStack(alignment: .leading, spacing: 14) { content() }
                .padding(18)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Brand.line))
        }
    }

    private func toggle(_ title: String, _ detail: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ln(15, .semibold)).foregroundColor(Brand.ink)
                Text(detail).font(.ln(13)).foregroundColor(Brand.muted)
            }
        }
        .tint(Brand.ember)
    }

    private func rowLabel(_ title: String, _ icon: String, _ color: Color = Brand.ink) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 24)
            Text(title)
            Spacer()
            Image(systemName: "chevron.right").font(.ln(13, .bold)).foregroundColor(Brand.muted)
        }
        .font(.ln(15, .semibold))
        .foregroundColor(color)
        .frame(minHeight: 34)
        .contentShape(Rectangle())
    }

    private func row(_ title: String, _ icon: String, _ color: Color = Brand.ink, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: { rowLabel(title, icon, color) }
            .buttonStyle(.plain)
    }
}

struct SecretSheet: View {
    let secret: String
    @Environment(\.dismiss) private var dismiss
    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Capsule().fill(Brand.line).frame(width: 44, height: 5).frame(maxWidth: .infinity).padding(.top, 10)
            Text("Your wallet backup key").font(.ln(26, .heavy, rounded: true)).foregroundColor(Brand.ink)
            VStack(alignment: .leading, spacing: 8) {
                Label("Anyone with this key can take your money.", systemImage: "exclamationmark.shield.fill")
                Label("Never send it to anyone, Lantern support included.", systemImage: "person.crop.circle.badge.xmark")
                Label("Write it down or save it in a password manager.", systemImage: "square.and.pencil")
                Label("You can import it into Phantom or Solflare.", systemImage: "arrow.triangle.2.circlepath")
            }
            .font(.ln(14, .medium)).foregroundColor(Brand.warnInk)
            .padding(16)
            .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 18))
            Text(secret)
                .font(.ln(14, .medium, mono: true)).foregroundColor(Brand.ink)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                .blur(radius: revealed ? 0 : 8)
                .overlay {
                    if !revealed {
                        Button("Tap to reveal") { withAnimation { revealed = true } }
                            .font(.ln(16, .bold)).foregroundColor(Brand.ink)
                    }
                }
                .textSelection(.enabled)
            PrimaryButton(title: "Copy key", icon: "doc.on.doc", color: Brand.spruce, textColor: Brand.cream) {
                UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: secret]],
                                              options: [.expirationDate: Date().addingTimeInterval(60)])
                Haptics.success()
            }
            Text("Copied keys clear from your clipboard after 60 seconds.").font(.ln(12)).foregroundColor(Brand.muted)
            Spacer()
        }
        .padding(20)
        .background(Brand.paper.ignoresSafeArea())
    }
}
