import SwiftUI

struct WalletView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var chain: SolanaService
    @AppStorage("hideBalance") private var hideBalance = false
    @State private var showReceive = false
    @State private var showSettings = false
    @State private var expanded: String? = nil
    @State private var toast: String? = nil
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let tx = chain.incoming {
                        IncomingBanner(tx: tx) { withAnimation(.spring()) { chain.incoming = nil } }
                    }
                    balanceCard
                    actionRow
                    if let err = chain.error {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(err).font(.ln(14, .medium))
                            Spacer()
                        }
                        .foregroundColor(Brand.warnInk)
                        .padding(14)
                        .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 18))
                    }
                    history
                    Card {
                        HStack(spacing: 12) {
                            Image(systemName: "key.fill").font(.ln(20, .bold)).foregroundColor(Brand.ember)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Back up your wallet").font(.ln(16, .bold)).foregroundColor(Brand.ink)
                                Text("If you delete the app without a backup, the money in this wallet is gone. Back it up in Settings.")
                                    .font(.ln(13)).foregroundColor(Brand.muted)
                            }
                        }
                        Button("Open Settings") { showSettings = true }
                            .font(.ln(15, .bold)).foregroundColor(Brand.ember)
                    }
                }
                .padding(20)
            }
            .refreshable { await chain.refresh() }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Wallet")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill").foregroundColor(Brand.ink) }
                }
            }
            .overlay(alignment: .top) {
                if let toast { Toast(text: toast).padding(.top, 8) }
            }
        }
        .sheet(isPresented: $showReceive) { ReceiveSheet(address: app.wallet.address) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task {
            while !Task.isCancelled {
                await chain.refresh()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Circle().fill(Color(hex: 0x4AD08A)).frame(width: 8, height: 8)
                    Text("Solana mainnet").font(.ln(13, .semibold))
                }
                .foregroundColor(Brand.cream)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white.opacity(0.12), in: Capsule())
                Spacer()
                Button { withAnimation(.spring()) { hideBalance.toggle() }; Haptics.tap() } label: {
                    Image(systemName: hideBalance ? "eye.slash.fill" : "eye.fill")
                        .foregroundColor(Brand.cream)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
            }
            Text("Total balance").font(.ln(14, .semibold)).foregroundColor(Brand.fog)
            Group {
                if hideBalance {
                    Text("••••••")
                } else if let total = chain.totalValue {
                    Text(chain.fiat(total))
                } else {
                    Text(chain.loading ? "Loading…" : "—")
                }
            }
            .font(.ln(44, .heavy, rounded: true))
            .foregroundColor(Brand.cream)
            .contentTransition(.numericText())
            HStack(spacing: 10) {
                tokenPill(symbol: "SOL", amount: chain.sol, digits: 6)
                tokenPill(symbol: "USDC", amount: chain.usdc, digits: 2)
            }
        }
        .padding(22)
        .background(HeroBackground())
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .shadow(color: Brand.spruce.opacity(0.35), radius: 20, y: 12)
    }

    private func tokenPill(symbol: String, amount: Double?, digits: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(symbol).font(.ln(12, .bold)).foregroundColor(Brand.fog)
            Text(hideBalance ? "•••" : (amount.map { String(format: "%.\(digits)f", $0) } ?? "—"))
                .font(.ln(17, .bold, rounded: true)).foregroundColor(Brand.cream)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            action("Receive", "arrow.down.left", Brand.ember, Color(hex: 0x121614)) { showReceive = true }
            action("Copy address", "doc.on.doc", Brand.card, Brand.ink) {
                UIPasteboard.general.string = app.wallet.address
                Haptics.success()
                show("Address copied")
            }
            action("Buy", "creditcard", Brand.card, Brand.ink) { show("Apple Pay and card top-ups are coming soon") }
        }
    }

    private func action(_ title: String, _ icon: String, _ bg: Color, _ fg: Color, _ go: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); go() } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.ln(20, .bold))
                Text(title).font(.ln(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundColor(fg)
            .frame(maxWidth: .infinity, minHeight: 80)
            .background(bg, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line, lineWidth: bg == Brand.card ? 1 : 0))
        }
        .buttonStyle(PressScale())
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("On-chain activity").font(.ln(19, .bold, rounded: true)).foregroundColor(Brand.ink)
                Spacer()
                if chain.loading { ProgressView() }
            }
            if chain.txs.isEmpty && !chain.loading {
                Card {
                    Text("No transactions yet").font(.ln(16, .bold)).foregroundColor(Brand.ink)
                    Text("Send even 1 cent of SOL or USDC to your address. It shows up here within a few seconds.")
                        .font(.ln(14)).foregroundColor(Brand.muted)
                }
            }
            ForEach(chain.txs) { tx in
                TxRow(tx: tx, hide: hideBalance, expanded: expanded == tx.id) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        expanded = expanded == tx.id ? nil : tx.id
                    }
                } open: { openURL(tx.explorerURL) }
            }
        }
    }

    private func show(_ text: String) {
        withAnimation(.spring()) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.spring()) { toast = nil } }
    }
}

struct IncomingBanner: View {
    let tx: ChainTx
    let dismiss: () -> Void
    @State private var pop = false
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Brand.mint).frame(width: 48, height: 48)
                Image(systemName: "arrow.down").font(.ln(20, .heavy)).foregroundColor(Brand.mintInk)
            }
            .scaleEffect(pop ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 2) {
                Text("Incoming payment").font(.ln(16, .bold)).foregroundColor(Brand.ink)
                Text(amountText(tx)).font(.ln(14, .semibold)).foregroundColor(Brand.mintInk)
            }
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.ln(14, .bold)).foregroundColor(Brand.muted)
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.mintInk.opacity(0.5), lineWidth: 2))
        .transition(.move(edge: .top).combined(with: .opacity))
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { pop = true } }
    }
}

func amountText(_ tx: ChainTx) -> String {
    var parts: [String] = []
    if abs(tx.solDelta) > 0.0000000001 { parts.append(String(format: "%@%.6f SOL", tx.solDelta >= 0 ? "+" : "−", abs(tx.solDelta))) }
    if abs(tx.usdcDelta) > 0.0000001 { parts.append(String(format: "%@%.2f USDC", tx.usdcDelta >= 0 ? "+" : "−", abs(tx.usdcDelta))) }
    return parts.isEmpty ? "No balance change" : parts.joined(separator: "  ")
}

struct TxRow: View {
    let tx: ChainTx
    let hide: Bool
    let expanded: Bool
    let toggle: () -> Void
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 14) {
                    Image(systemName: tx.incoming ? "arrow.down.left" : "arrow.up.right")
                        .font(.ln(17, .bold))
                        .foregroundColor(tx.incoming ? Brand.mintInk : Brand.warnInk)
                        .frame(width: 46, height: 46)
                        .background(tx.incoming ? Brand.mint : Brand.warnBg, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tx.ok ? (tx.incoming ? "Received" : "Sent") : "Failed")
                            .font(.ln(16, .semibold)).foregroundColor(Brand.ink)
                        Text(tx.time.formatted(date: .abbreviated, time: .shortened))
                            .font(.ln(13)).foregroundColor(Brand.muted)
                    }
                    Spacer()
                    Text(hide ? "•••" : amountText(tx))
                        .font(.ln(14, .bold, rounded: true))
                        .foregroundColor(tx.incoming ? Brand.mintInk : Brand.ink)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.down")
                        .font(.ln(13, .bold)).foregroundColor(Brand.muted)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                VStack(alignment: .leading, spacing: 10) {
                    Divider().padding(.top, 12)
                    detail("Status", tx.ok ? "Confirmed" : "Failed")
                    detail("Signature", String(tx.signature.prefix(10)) + "…" + String(tx.signature.suffix(10)))
                    Button(action: open) {
                        HStack {
                            Image(systemName: "safari.fill")
                            Text("Show on blockchain")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                        }
                        .font(.ln(15, .bold))
                        .foregroundColor(Brand.cream)
                        .padding(.horizontal, 16).frame(height: 48)
                        .background(Brand.spruce, in: Capsule())
                    }
                    .buttonStyle(PressScale())
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
    }

    private func detail(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.ln(13)).foregroundColor(Brand.muted)
            Spacer()
            Text(v).font(.ln(13, .semibold, mono: k == "Signature")).foregroundColor(Brand.ink)
        }
    }
}

struct ReceiveSheet: View {
    let address: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @State private var appear = false

    var body: some View {
        VStack(spacing: 20) {
            Capsule().fill(Brand.line).frame(width: 44, height: 5).padding(.top, 10)
            Text("Receive").font(.ln(28, .heavy, rounded: true)).foregroundColor(Brand.ink)
            Text("Send SOL or USDC on the Solana network to this address. Only Solana. Other networks will lose the money.")
                .font(.ln(15)).foregroundColor(Brand.muted).multilineTextAlignment(.center).padding(.horizontal, 24)
            Image(uiImage: qrImage("solana:\(address)"))
                .interpolation(.none).resizable().scaledToFit()
                .padding(20)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 30))
                .frame(width: 280, height: 280)
                .shadow(color: .black.opacity(0.12), radius: 20, y: 10)
                .scaleEffect(appear ? 1 : 0.6).opacity(appear ? 1 : 0)
            Text(address)
                .font(.ln(14, .medium, mono: true)).foregroundColor(Brand.ink)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
                .textSelection(.enabled)
            HStack(spacing: 12) {
                PrimaryButton(title: copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = address
                    Haptics.success()
                    withAnimation { copied = true }
                }
                ShareLink(item: address) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.ln(17, .bold, rounded: true))
                        .foregroundColor(Brand.cream)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Brand.spruce, in: Capsule())
                }
            }
            .padding(.horizontal, 20)
            Spacer()
        }
        .background(Brand.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { appear = true } }
    }
}
