import Foundation
import SwiftUI

/// One on-chain transaction that touched this wallet.
struct ChainTx: Identifiable, Codable, Equatable {
    var id: String { signature }
    let signature: String
    let time: Date
    let solDelta: Double      // + received, - sent (includes fee when sending)
    let usdcDelta: Double
    let ok: Bool

    var incoming: Bool { solDelta > 0 || usdcDelta > 0 }
    var explorerURL: URL { URL(string: "https://solscan.io/tx/\(signature)")! }
}

enum SolanaError: Error { case bad(String) }

@MainActor
final class SolanaService: ObservableObject {
    static let usdcMint = "EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v"

    @Published var sol: Double? = nil
    @Published var usdc: Double? = nil
    @Published var price: Double? = nil      // price of 1 SOL in the display currency
    @Published var txs: [ChainTx] = []
    @Published var loading = false
    @Published var error: String? = nil
    @Published var incoming: ChainTx? = nil   // set when a new incoming payment arrives

    let address: String
    private let rpc = URL(string: "https://api.mainnet-beta.solana.com")!
    private var known: Set<String> = []
    private var firstLoad = true
    private let cacheKey: String

    init(address: String) {
        self.address = address
        cacheKey = "chaintx." + address
        if let d = UserDefaults.standard.data(forKey: cacheKey),
           let saved = try? JSONDecoder().decode([ChainTx].self, from: d) {
            txs = saved
            known = Set(saved.map(\.signature))
            firstLoad = saved.isEmpty
        }
    }

    var currency: String { UserDefaults.standard.string(forKey: "currency") ?? "EUR" }

    var totalValue: Double? {
        guard let sol, let price else { return nil }
        let usdcValue = (usdc ?? 0) * (currency == "USD" ? 1 : (currency == "GBP" ? 0.79 : 0.92))
        return sol * price + usdcValue
    }

    func fiat(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        f.maximumFractionDigits = value < 1 && value > 0 ? 4 : 2
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    // MARK: networking

    private func call(_ method: String, _ params: [Any]) async throws -> Any {
        var req = URLRequest(url: rpc)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 20
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": method, "params": params]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 429 {
            throw SolanaError.bad("The Solana network is busy. Trying again shortly.")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SolanaError.bad("Unexpected reply from Solana")
        }
        if let err = json["error"] as? [String: Any] {
            throw SolanaError.bad((err["message"] as? String) ?? "Solana error")
        }
        return json["result"] ?? NSNull()
    }

    func refresh() async {
        loading = true
        defer { loading = false }
        do {
            let bal = try await call("getBalance", [address, ["commitment": "confirmed"]])
            if let dict = bal as? [String: Any], let value = dict["value"] as? NSNumber {
                sol = value.doubleValue / 1_000_000_000
            }
            let tok = try await call("getTokenAccountsByOwner",
                                     [address, ["mint": Self.usdcMint], ["encoding": "jsonParsed", "commitment": "confirmed"]])
            var total = 0.0
            if let dict = tok as? [String: Any], let list = dict["value"] as? [[String: Any]] {
                for acc in list {
                    let amount = (((((acc["account"] as? [String: Any])?["data"] as? [String: Any])?["parsed"]
                                    as? [String: Any])?["info"] as? [String: Any])?["tokenAmount"] as? [String: Any])?["uiAmount"]
                    total += (amount as? NSNumber)?.doubleValue ?? 0
                }
            }
            usdc = total
            try await loadHistory()
            error = nil
        } catch SolanaError.bad(let msg) {
            error = msg
        } catch {
            self.error = "Can't reach the Solana network. Check your internet."
        }
        await loadPrice()
    }

    private func loadHistory() async throws {
        let res = try await call("getSignaturesForAddress", [address, ["limit": 20, "commitment": "confirmed"]])
        guard let list = res as? [[String: Any]] else { return }
        var fresh: [ChainTx] = []
        for item in list.prefix(20) {
            guard let sig = item["signature"] as? String, !known.contains(sig) else { continue }
            if fresh.count >= 8 { break }
            if let tx = try await loadTx(sig, fallbackTime: (item["blockTime"] as? NSNumber)?.doubleValue) {
                fresh.append(tx)
            }
            known.insert(sig)
        }
        guard !fresh.isEmpty else { firstLoad = false; return }
        let merged = (fresh + txs).sorted { $0.time > $1.time }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { txs = Array(merged.prefix(50)) }
        if !firstLoad, let newest = fresh.filter({ $0.incoming && $0.ok }).sorted(by: { $0.time > $1.time }).first {
            Haptics.success()
            withAnimation(.spring()) { incoming = newest }
        }
        firstLoad = false
        if let d = try? JSONEncoder().encode(txs) { UserDefaults.standard.set(d, forKey: cacheKey) }
    }

    private func loadTx(_ sig: String, fallbackTime: Double?) async throws -> ChainTx? {
        let res = try await call("getTransaction", [sig, ["encoding": "jsonParsed", "maxSupportedTransactionVersion": 0,
                                                          "commitment": "confirmed"]])
        guard let tx = res as? [String: Any], let meta = tx["meta"] as? [String: Any] else { return nil }
        let keys = (((tx["transaction"] as? [String: Any])?["message"] as? [String: Any])?["accountKeys"] as? [Any]) ?? []
        var index: Int? = nil
        for (i, k) in keys.enumerated() {
            let key = (k as? [String: Any])?["pubkey"] as? String ?? (k as? String)
            if key == address { index = i; break }
        }
        var solDelta = 0.0
        if let i = index,
           let pre = meta["preBalances"] as? [NSNumber], let post = meta["postBalances"] as? [NSNumber],
           i < pre.count, i < post.count {
            solDelta = (post[i].doubleValue - pre[i].doubleValue) / 1_000_000_000
        }
        func usdcFor(_ field: String) -> Double {
            let arr = (meta[field] as? [[String: Any]]) ?? []
            return arr.filter { ($0["owner"] as? String) == address && ($0["mint"] as? String) == Self.usdcMint }
                .map { (($0["uiTokenAmount"] as? [String: Any])?["uiAmount"] as? NSNumber)?.doubleValue ?? 0 }
                .reduce(0, +)
        }
        let usdcDelta = usdcFor("postTokenBalances") - usdcFor("preTokenBalances")
        let t = (tx["blockTime"] as? NSNumber)?.doubleValue ?? fallbackTime ?? Date().timeIntervalSince1970
        let ok = meta["err"] == nil || meta["err"] is NSNull
        return ChainTx(signature: sig, time: Date(timeIntervalSince1970: t), solDelta: solDelta, usdcDelta: usdcDelta, ok: ok)
    }

    func loadPrice() async {
        let cur = currency.lowercased()
        guard let url = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=solana&vs_currencies=\(cur)") else { return }
        guard let result = try? await URLSession.shared.data(from: url) else { return }
        if let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
           let solana = json["solana"] as? [String: Any],
           let p = solana[cur] as? NSNumber {
            price = p.doubleValue
        }
    }
}
