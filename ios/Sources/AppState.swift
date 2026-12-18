import SwiftUI
import CryptoKit

enum Role: String, Codable, CaseIterable {
    case buyer, seller, both
    var title: String {
        switch self {
        case .buyer: return "I want to pay"
        case .seller: return "I want to get paid"
        case .both: return "Both"
        }
    }
    var detail: String {
        switch self {
        case .buyer: return "Pay at stalls and shops, even with no signal."
        case .seller: return "Turn your phone into a till. Scan and get paid."
        case .both: return "Pay and get paid from one app."
        }
    }
    var icon: String {
        switch self {
        case .buyer: return "creditcard.fill"
        case .seller: return "storefront.fill"
        case .both: return "arrow.left.arrow.right"
        }
    }
    var canBuy: Bool { self != .seller }
    var canSell: Bool { self != .buyer }
}

struct Account: Codable {
    var name: String
    var email: String
    var phone: String
    var salt: String
    var passHash: String
    var role: Role
    var shopName: String
}

struct Entry: Identifiable, Codable {
    var id = UUID()
    var incoming: Bool
    var cents: Int
    var other: String
    var date: Date
    var settled: Bool
}

enum AuthRoute: Equatable {
    case welcome, role, signUp, login, twoFactor, forgot, forgotSent, reset
}

final class AppState: ObservableObject {
    @Published var route: AuthRoute = .welcome
    @Published var signedIn = false
    @Published var pendingRole: Role = .both
    @Published var account: Account?
    @Published var twoFactorCode = ""
    @Published var resetEmail = ""
    @Published var pocketCents = 4000
    @Published var entries: [Entry] = []
    @Published var usedNonces: Set<String> = []

    let wallet = Wallet()
    private let store = UserDefaults.standard

    init() {
        if let d = store.data(forKey: "account"), let a = try? JSONDecoder().decode(Account.self, from: d) {
            account = a
            route = .login
        }
        if let d = store.data(forKey: "entries"), let e = try? JSONDecoder().decode([Entry].self, from: d) {
            entries = e
        }
        if store.object(forKey: "pocket") != nil { pocketCents = store.integer(forKey: "pocket") }
        usedNonces = Set(store.stringArray(forKey: "nonces") ?? [])
    }

    func save() {
        if let a = account, let d = try? JSONEncoder().encode(a) { store.set(d, forKey: "account") }
        if let d = try? JSONEncoder().encode(entries) { store.set(d, forKey: "entries") }
        store.set(pocketCents, forKey: "pocket")
        store.set(Array(usedNonces), forKey: "nonces")
    }

    static func hash(_ password: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + password).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func signUp(name: String, email: String, phone: String, password: String, shop: String) {
        let salt = UUID().uuidString
        account = Account(name: name, email: email.lowercased(), phone: phone, salt: salt,
                          passHash: AppState.hash(password, salt: salt), role: pendingRole,
                          shopName: shop.isEmpty ? name : shop)
        save()
        sendTwoFactor()
    }

    func checkLogin(email: String, password: String) -> Bool {
        guard let a = account, a.email == email.lowercased() else { return false }
        return AppState.hash(password, salt: a.salt) == a.passHash
    }

    func sendTwoFactor() {
        twoFactorCode = String(format: "%06d", Int.random(in: 0...999_999))
        go(.twoFactor)
    }

    func resetPassword(_ newPassword: String) {
        guard var a = account else { return }
        a.salt = UUID().uuidString
        a.passHash = AppState.hash(newPassword, salt: a.salt)
        account = a
        save()
        go(.login)
    }

    func go(_ r: AuthRoute) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { route = r }
    }

    func finishAuth() {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { signedIn = true }
    }

    func signOut() {
        withAnimation { signedIn = false; route = .login }
    }

    func settleAll() {
        withAnimation(.spring()) {
            for i in entries.indices { entries[i].settled = true }
        }
        save()
    }
}
