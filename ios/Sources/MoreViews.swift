import SwiftUI

struct ActivityView: View {
    @EnvironmentObject var app: AppState
    @State private var filter = 0   // 0 all, 1 in, 2 out, 3 settling
    @State private var showSettings = false

    private var shown: [Entry] {
        app.entries.filter {
            switch filter {
            case 1: return $0.incoming
            case 2: return !$0.incoming
            case 3: return !$0.settled
            default: return true
            }
        }
    }
    private var totalIn: Int { app.entries.filter(\.incoming).map(\.cents).reduce(0, +) }
    private var totalOut: Int { app.entries.filter { !$0.incoming }.map(\.cents).reduce(0, +) }
    private var pending: Int { app.entries.filter { !$0.settled }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        stat("Received", euros(totalIn), "arrow.down.left", Brand.mint, Brand.mintInk)
                        stat("Paid", euros(totalOut), "arrow.up.right", Brand.peach, Brand.peachInk)
                    }
                    if pending > 0 {
                        HStack(spacing: 12) {
                            Image(systemName: "wifi.slash").font(.ln(20, .bold))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(pending) waiting to settle").font(.ln(16, .bold))
                                Text("They go through when you're back online.").font(.ln(13))
                            }
                            Spacer()
                            Button {
                                Haptics.success()
                                app.settleAll()
                            } label: {
                                Text("Go online").font(.ln(14, .bold))
                                    .padding(.horizontal, 14).frame(height: 38)
                                    .background(Brand.warnInk.opacity(0.15), in: Capsule())
                            }
                        }
                        .foregroundColor(Brand.warnInk)
                        .padding(16)
                        .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 22))
                    }
                    Picker("Filter", selection: $filter) {
                        Text("All").tag(0)
                        Text("In").tag(1)
                        Text("Out").tag(2)
                        Text("Settling").tag(3)
                    }
                    .pickerStyle(.segmented)
                    if shown.isEmpty {
                        VStack(spacing: 12) {
                            LanternMark(flicker: true).frame(width: 80)
                            Text("Nothing here yet").font(.ln(20, .bold, rounded: true)).foregroundColor(Brand.ink)
                            Text("Offline payments you make or take show up here.")
                                .font(.ln(15)).foregroundColor(Brand.muted).multilineTextAlignment(.center)
                        }
                        .padding(.top, 50)
                    }
                    ForEach(shown) { e in
                        HStack(spacing: 14) {
                            Image(systemName: e.incoming ? "arrow.down.left" : "arrow.up.right")
                                .font(.ln(17, .bold))
                                .foregroundColor(e.incoming ? Brand.mintInk : Brand.peachInk)
                                .frame(width: 48, height: 48)
                                .background(e.incoming ? Brand.mint : Brand.peach, in: RoundedRectangle(cornerRadius: 15))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.other).font(.ln(16, .semibold)).foregroundColor(Brand.ink).lineLimit(1)
                                Text(e.date.formatted(date: .abbreviated, time: .shortened)).font(.ln(13)).foregroundColor(Brand.muted)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 5) {
                                Text((e.incoming ? "+" : "−") + euros(e.cents))
                                    .font(.ln(17, .bold, rounded: true))
                                    .foregroundColor(e.incoming ? Brand.mintInk : Brand.ink)
                                HStack(spacing: 4) {
                                    Image(systemName: e.settled ? "checkmark.circle.fill" : "clock.fill")
                                    Text(e.settled ? "Settled" : "Settling")
                                }
                                .font(.ln(11, .bold))
                                .foregroundColor(e.settled ? Brand.mintInk : Brand.warnInk)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(e.settled ? Brand.mint : Brand.warnBg, in: Capsule())
                            }
                        }
                        .padding(14)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Text("This list shows offline Lantern payments. Real on-chain transactions are in the Wallet tab.")
                        .font(.ln(12)).foregroundColor(Brand.muted).multilineTextAlignment(.center).padding(.top, 6)
                }
                .padding(20)
                .animation(.spring(response: 0.35), value: filter)
            }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Activity")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill").foregroundColor(Brand.ink) }
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private func stat(_ title: String, _ value: String, _ icon: String, _ bg: Color, _ fg: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.ln(16, .bold)).foregroundColor(fg)
                .frame(width: 38, height: 38).background(bg, in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.ln(13, .semibold)).foregroundColor(Brand.muted)
            Text(value).font(.ln(24, .heavy, rounded: true)).foregroundColor(Brand.ink)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
    }
}

struct SupportView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.openURL) private var openURL
    @State private var showChat = false
    @State private var showSettings = false
    @State private var open: Int? = nil

    private let topics: [(String, String, String)] = [
        ("airplane", "Paying offline", "How do offline payments work?"),
        ("lock.shield.fill", "Authenticator", "Help me set up an authenticator app"),
        ("wallet.pass.fill", "Add money", "How do I add money to my wallet?"),
        ("person.fill.questionmark", "Talk to a human", "I want to talk to a human"),
    ]

    private let faqs: [(String, String)] = [
        ("How can I pay with no signal?",
         "Lantern signs the payment on your phone and shows it as a QR code. The seller's phone checks it without internet. Whichever phone gets signal first sends it to Solana."),
        ("Is my money safe?",
         "Your keys never leave your phone and Lantern never holds your money. Back up your wallet key in Settings, and keep only small amounts in your offline pocket."),
        ("How do I add money?",
         "Open the Wallet tab and tap Receive. Send SOL or USDC on the Solana network to that address. It shows up within seconds."),
        ("What if a payment doesn't settle?",
         "Sellers set a limit for unsettled payments, so the risk stays small. Every payment's status is in Activity."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Button { showChat = true } label: {
                        HStack(spacing: 14) {
                            LanternMark(light: true, flicker: true).frame(width: 46)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Ask the Lantern assistant").font(.ln(18, .bold, rounded: true)).foregroundColor(Brand.cream)
                                Text("Answers in seconds. Can open a ticket with a real person.")
                                    .font(.ln(13)).foregroundColor(Brand.fog).multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "arrow.right.circle.fill").font(.ln(28)).foregroundColor(Brand.ember)
                        }
                        .padding(20)
                        .background(HeroBackground())
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                        .shadow(color: Brand.spruce.opacity(0.3), radius: 18, y: 10)
                    }
                    .buttonStyle(PressScale())

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(topics.indices, id: \.self) { i in
                            let t = topics[i]
                            Button { showChat = true; pendingQuestion = t.2 } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    Image(systemName: t.0).font(.ln(20, .bold)).foregroundColor(Brand.ember)
                                    Text(t.1).font(.ln(15, .bold)).foregroundColor(Brand.ink)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                            }
                            .buttonStyle(PressScale())
                        }
                    }

                    Text("Common questions").font(.ln(19, .bold, rounded: true)).foregroundColor(Brand.ink).padding(.top, 4)
                    VStack(spacing: 0) {
                        ForEach(faqs.indices, id: \.self) { i in
                            let q = faqs[i]
                            Button {
                                Haptics.tap()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { open = open == i ? nil : i }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(q.0).font(.ln(16, .semibold)).foregroundColor(Brand.ink).multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName: "plus").font(.ln(14, .bold)).foregroundColor(Brand.ember)
                                            .rotationEffect(.degrees(open == i ? 45 : 0))
                                    }
                                    if open == i {
                                        Text(q.1).font(.ln(15)).foregroundColor(Brand.muted).multilineTextAlignment(.leading)
                                            .transition(.opacity)
                                    }
                                }
                                .padding(16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if i < faqs.count - 1 { Divider().padding(.leading, 16) }
                        }
                    }
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))

                    PrimaryButton(title: "Email support", icon: "envelope.fill", color: Brand.spruce, textColor: Brand.cream) {
                        if let url = URL(string: "mailto:paylantern@gmail.com?subject=Lantern%20help") { openURL(url) }
                    }
                    Text("paylantern@gmail.com · every request gets a ticket number")
                        .font(.ln(12)).foregroundColor(Brand.muted).frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(Brand.paper.ignoresSafeArea())
            .navigationTitle("Help")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill").foregroundColor(Brand.ink) }
                }
            }
        }
        .sheet(isPresented: $showChat) { ChatView(initialQuestion: pendingQuestion).onDisappear { pendingQuestion = nil } }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    @State private var pendingQuestion: String? = nil
}
