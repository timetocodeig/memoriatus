import Foundation

/// Headless checks run with `Memoriatus --self-test`.
/// CI runs this on every build before packaging the DMG, so a broken
/// crypto or spacing change fails the build instead of shipping.
enum SelfTest {
    static func run() -> Int32 {
        var failures = 0
        func check(_ name: String, _ condition: Bool) {
            print("\(condition ? "PASS" : "FAIL") \(name)")
            if !condition { failures += 1 }
        }

        // PBKDF2-HMAC-SHA256 known vector: password/salt, 1 iteration.
        let vector = PasswordHash.derive(password: "password",
                                         salt: Data("salt".utf8), iterations: 1)
        check("pbkdf2 known vector",
              vector.map { String(format: "%02x", $0) }.joined()
                == "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")

        // Verifier accepts the right password, rejects a wrong one.
        let salt = PasswordHash.randomBytes(16)
        let hash = PasswordHash.derive(password: "correct horse", salt: salt, iterations: 1000)
        let profile = Profile(name: "test", email: "",
                              saltBase64: salt.base64EncodedString(),
                              hashBase64: hash.base64EncodedString(),
                              iterations: 1000)
        check("verifier accepts correct password",
              PasswordHash.verify(password: "correct horse", profile: profile))
        check("verifier rejects wrong password",
              !PasswordHash.verify(password: "wrong horse", profile: profile))

        // Spacing ladder climbs and caps.
        let now = Date()
        let day: TimeInterval = 86_400
        check("spacing streak 0 is today",
              abs(Spacing.nextDue(streak: 0, now: now).timeIntervalSince(now)) < day)
        check("spacing streak 3 is about a week",
              abs(Spacing.nextDue(streak: 3, now: now).timeIntervalSince(now) - 7 * day) < day)
        check("spacing caps at the top rung",
              Spacing.nextDue(streak: 99, now: now) == Spacing.nextDue(streak: 7, now: now))

        // Vault model JSON roundtrip keeps hashes, never a password field.
        var vault = Vault()
        vault.apps.append(AppEntry(name: "Example", colorIndex: 1, profiles: [profile]))
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        if let data = try? encoder.encode(vault),
           let decoded = try? decoder.decode(Vault.self, from: data) {
            check("vault json roundtrip", decoded.apps.first?.profiles.first?.id == profile.id)
            check("vault json has no password field",
                  !(String(data: data, encoding: .utf8)?.contains("\"password\"") ?? true))
        } else {
            check("vault json roundtrip", false)
        }

        // AES-GCM vault encryption roundtrip through the Keychain key.
        do {
            let plain = Data("memoriatus self test".utf8)
            let sealed = try VaultCrypto.encrypt(plain)
            check("vault encryption roundtrip", try VaultCrypto.decrypt(sealed) == plain)
            check("vault ciphertext hides plaintext", sealed.range(of: plain) == nil)
        } catch {
            check("vault encryption roundtrip (\(error))", false)
        }

        print(failures == 0 ? "SELF-TEST OK" : "SELF-TEST FAILED (\(failures))")
        return failures == 0 ? 0 : 1
    }
}
