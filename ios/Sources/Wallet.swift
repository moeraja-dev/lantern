import Foundation
import CryptoKit
import Security

enum Base58 {
    private static let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")

    static func encode(_ bytes: [UInt8]) -> String {
        var zeros = 0
        while zeros < bytes.count && bytes[zeros] == 0 { zeros += 1 }
        var b58: [UInt8] = []
        for byte in bytes {
            var carry = Int(byte)
            var i = 0
            while i < b58.count {
                carry += 256 * Int(b58[i])
                b58[i] = UInt8(carry % 58)
                carry /= 58
                i += 1
            }
            while carry > 0 {
                b58.append(UInt8(carry % 58))
                carry /= 58
            }
        }
        var out = String(repeating: "1", count: zeros)
        for d in b58.reversed() { out.append(alphabet[Int(d)]) }
        return out
    }

    static func decode(_ string: String) -> [UInt8]? {
        var zeros = 0
        let chars = Array(string)
        while zeros < chars.count && chars[zeros] == "1" { zeros += 1 }
        var bytes: [UInt8] = []
        for c in chars {
            guard let value = alphabet.firstIndex(of: c) else { return nil }
            var carry = value
            var i = 0
            while i < bytes.count {
                carry += 58 * Int(bytes[i])
                bytes[i] = UInt8(carry & 0xFF)
                carry >>= 8
                i += 1
            }
            while carry > 0 {
                bytes.append(UInt8(carry & 0xFF))
                carry >>= 8
            }
        }
        return Array(repeating: 0, count: zeros) + bytes.reversed()
    }
}

enum Keychain {
    static func save(_ data: Data, key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(_ key: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
}

/// A payment signed on the buyer's phone with no internet.
struct PayIntent: Codable, Equatable {
    var v = 1
    var from: String      // buyer's Solana address (base58 public key)
    var to: String        // seller name
    var amt: Int          // cents
    var cur = "EUR"
    var n: String         // one-time nonce, stops the same code being used twice
    var ts: Int           // unix time
    var sig: String?      // base58 Ed25519 signature

    var message: String { "lantern|v\(v)|\(from)|\(to)|\(amt)|\(cur)|\(n)|\(ts)" }

    var qrString: String {
        var copy = self
        copy.sig = sig
        let data = (try? JSONEncoder().encode(copy)) ?? Data()
        return "LANTERN1:" + data.base64EncodedString()
    }

    static func parse(_ s: String) -> PayIntent? {
        guard s.hasPrefix("LANTERN1:") else { return nil }
        let b64 = String(s.dropFirst("LANTERN1:".count))
        guard let data = Data(base64Encoded: b64) else { return nil }
        return try? JSONDecoder().decode(PayIntent.self, from: data)
    }
}

final class Wallet {
    private let key: Curve25519.Signing.PrivateKey

    init() {
        if let d = Keychain.load("lantern.signing.key"),
           let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: d) {
            key = k
        } else {
            key = Curve25519.Signing.PrivateKey()
            Keychain.save(key.rawRepresentation, key: "lantern.signing.key")
        }
    }

    /// Solana addresses are the base58 of the 32-byte Ed25519 public key.
    var address: String { Base58.encode([UInt8](key.publicKey.rawRepresentation)) }

    /// 64-byte Solana secret key (seed + public key) in base58, the format Phantom and Solflare import.
    var exportSecret: String {
        Base58.encode([UInt8](key.rawRepresentation) + [UInt8](key.publicKey.rawRepresentation))
    }

    var shortAddress: String {
        let a = address
        return String(a.prefix(4)) + "…" + String(a.suffix(4))
    }

    func sign(to: String, cents: Int) -> PayIntent {
        var bytes = [UInt8](repeating: 0, count: 12)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        var intent = PayIntent(from: address, to: to, amt: cents, n: Base58.encode(bytes),
                               ts: Int(Date().timeIntervalSince1970))
        if let sig = try? key.signature(for: Data(intent.message.utf8)) {
            intent.sig = Base58.encode([UInt8](sig))
        }
        return intent
    }

    static func verify(_ p: PayIntent) -> Bool {
        guard let s = p.sig, let sig = Base58.decode(s), let pub = Base58.decode(p.from),
              pub.count == 32,
              let pk = try? Curve25519.Signing.PublicKey(rawRepresentation: Data(pub)) else { return false }
        return pk.isValidSignature(Data(sig), for: Data(p.message.utf8))
    }
}
