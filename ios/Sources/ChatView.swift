import SwiftUI

enum LanternAPI {
    static let base = URL(string: "https://api.lantern.minz.email")!
}

struct ChatLine: Identifiable, Equatable {
    let id = UUID()
    let role: String   // "user" or "assistant"
    var text: String
    var ticket: String? = nil
}

@MainActor
final class ChatModel: ObservableObject {
    @Published var lines: [ChatLine] = [
        ChatLine(role: "assistant", text: "Hi, I'm the Lantern assistant. I can explain how offline payments work, help you set up an authenticator app, or open a support ticket with a real person. What do you need?")
    ]
    @Published var thinking = false

    func send(_ text: String, name: String, email: String) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !thinking else { return }
        withAnimation(.spring(response: 0.35)) { lines.append(ChatLine(role: "user", text: clean)) }
        thinking = true
        defer { thinking = false }
        var history = lines.dropFirst().map { ["role": $0.role, "content": $0.text] }
        if !name.isEmpty || !email.isEmpty, var first = history.first {
            first["content"] = "(My name is \(name), my email is \(email).)\n" + (first["content"] ?? "")
            history[0] = first
        }
        var req = URLRequest(url: LanternAPI.base.appendingPathComponent("v1/chat"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 60
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["messages": history, "name": name, "email": email])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                let msg = (json?["detail"] as? String) ?? "Something went wrong."
                reply(msg + " You can also email paylantern@gmail.com.")
                return
            }
            let text = (json?["reply"] as? String) ?? "Sorry, I didn't catch that."
            let ticket = (json?["ticket"] as? [String: Any])?["ticket_id"] as? String
            reply(text, ticket: ticket)
            if let ticket { TicketStore.add(ticket, token: ((json?["ticket"] as? [String: Any])?["token"] as? String) ?? "") }
        } catch {
            reply("I can't connect right now. Check your internet, or email paylantern@gmail.com.")
        }
    }

    private func reply(_ text: String, ticket: String? = nil) {
        Haptics.tap()
        withAnimation(.spring(response: 0.35)) { lines.append(ChatLine(role: "assistant", text: text, ticket: ticket)) }
    }
}

enum TicketStore {
    static func add(_ id: String, token: String) {
        var all = UserDefaults.standard.dictionary(forKey: "tickets") as? [String: String] ?? [:]
        all[id] = token
        UserDefaults.standard.set(all, forKey: "tickets")
    }
    static var all: [String: String] { UserDefaults.standard.dictionary(forKey: "tickets") as? [String: String] ?? [:] }
}

struct ChatView: View {
    var initialQuestion: String? = nil
    @EnvironmentObject var app: AppState
    @StateObject private var model = ChatModel()
    @State private var input = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    private let suggestions = ["How do offline payments work?", "Help me set up an authenticator app",
                               "How do I add money to my wallet?", "I want to talk to a human"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(model.lines) { line in
                                Bubble(line: line).id(line.id)
                            }
                            if model.thinking { TypingDots().frame(maxWidth: .infinity, alignment: .leading) }
                            if model.lines.count == 1 {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(suggestions, id: \.self) { s in
                                        Button { go(s) } label: {
                                            Text(s).font(.ln(15, .semibold)).foregroundColor(Brand.strong)
                                                .padding(.horizontal, 14).padding(.vertical, 10)
                                                .background(Brand.card, in: Capsule())
                                                .overlay(Capsule().stroke(Brand.line))
                                        }
                                        .buttonStyle(PressScale())
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 6)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(16)
                    }
                    .onChange(of: model.lines.count) { _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onChange(of: model.thinking) { _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }
                HStack(spacing: 10) {
                    TextField("Ask anything…", text: $input, axis: .vertical)
                        .font(.ln(16))
                        .lineLimit(1...4)
                        .focused($focused)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                    Button { go(input) } label: {
                        Image(systemName: "arrow.up")
                            .font(.ln(18, .heavy))
                            .foregroundColor(Color(hex: 0x121614))
                            .frame(width: 46, height: 46)
                            .background(Brand.ember, in: Circle())
                    }
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.thinking)
                    .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                }
                .padding(12)
                .background(Brand.paper)
            }
            .background(Brand.paper.ignoresSafeArea())
            .onAppear {
                if let q = initialQuestion, model.lines.count == 1 { go(q) }
            }
            .navigationTitle("Lantern assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.font(.ln(16, .semibold)).foregroundColor(Brand.ember)
                }
            }
        }
    }

    private func go(_ text: String) {
        let t = text
        input = ""
        Task { await model.send(t, name: app.account?.name ?? "", email: app.account?.email ?? "") }
    }
}

struct Bubble: View {
    let line: ChatLine
    var body: some View {
        let mine = line.role == "user"
        HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: 40) }
            if !mine {
                LanternMark(light: true)
                    .frame(width: 18)
                    .padding(7)
                    .background(Brand.spruce, in: Circle())
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(.init(line.text))
                    .font(.ln(16))
                    .foregroundColor(mine ? Brand.cream : Brand.ink)
                    .textSelection(.enabled)
                if let t = line.ticket {
                    HStack(spacing: 8) {
                        Image(systemName: "ticket.fill")
                        Text("Ticket \(t) · confirmation emailed")
                    }
                    .font(.ln(13, .bold))
                    .foregroundColor(Brand.mintInk)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Brand.mint, in: Capsule())
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(mine ? Brand.spruce : Brand.card, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(mine ? Color.clear : Brand.line))
            if !mine { Spacer(minLength: 30) }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct TypingDots: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Brand.muted).frame(width: 8, height: 8)
                    .scaleEffect(on ? 1 : 0.5)
                    .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Brand.card, in: Capsule())
        .onAppear { on = true }
    }
}
