import Foundation
import CommonCrypto
import CryptoKit
import Security

enum PasswordHash {
    /// OWASP-recommended iteration count for PBKDF2-HMAC-SHA256.
    static let iterations = 600_000
    static let keyLength = 32
    static let saltLength = 16

    static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        precondition(status == errSecSuccess, "secure random failed")
        return Data(bytes)
    }

    static func derive(password: String, salt: Data, iterations: Int) -> Data {
        let passwordBytes = password.utf8.map { Int8(bitPattern: $0) }
        var derived = [UInt8](repeating: 0, count: keyLength)
        let status = salt.withUnsafeBytes { saltPtr in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passwordBytes, passwordBytes.count,
                saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(iterations),
                &derived, keyLength
            )
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return Data(derived)
    }

    static func makeVerifier(password: String) -> (salt: Data, hash: Data, iterations: Int) {
        let salt = randomBytes(saltLength)
        let hash = derive(password: password, salt: salt, iterations: iterations)
        return (salt, hash, iterations)
    }

    static func verify(password: String, profile: Profile) -> Bool {
        guard let salt = Data(base64Encoded: profile.saltBase64),
              let expected = Data(base64Encoded: profile.hashBase64) else { return false }
        let actual = derive(password: password, salt: salt, iterations: profile.iterations)
        return constantTimeEqual(actual, expected)
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }
}

/// The vault file (app names, profile names, emails, password hashes)
/// is AES-GCM encrypted with a random key held in the macOS Keychain,
/// readable only while this Mac is unlocked.
enum VaultCrypto {
    private static let service = "com.memoriatus.vault"
    private static let account = "vault-key"

    private static func loadOrCreateKey() -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        let keyData = PasswordHash.randomBytes(32)
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(deleteQuery as CFDictionary)
        let status = SecItemAdd(add as CFDictionary, nil)
        precondition(status == errSecSuccess, "could not store vault key in Keychain (\(status))")
        return SymmetricKey(data: keyData)
    }

    static func encrypt(_ plaintext: Data) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: loadOrCreateKey())
        guard let combined = sealed.combined else { throw CryptoError.sealFailed }
        return combined
    }

    static func decrypt(_ combined: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(box, using: loadOrCreateKey())
    }

    enum CryptoError: Error { case sealFailed }
}
