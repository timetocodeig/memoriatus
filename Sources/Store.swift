import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var vault = Vault()
    @Published var loadError: String? = nil
    @Published var isLoaded = false

    private var vaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Memoriatus", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vault.bin")
    }

    // Deliberately empty: the window must appear before any Keychain or
    // disk work. loadIfNeeded() runs after the first frame.
    init() {}

    func loadIfNeeded() {
        guard !isLoaded else { return }
        let url = vaultURL
        Task.detached(priority: .userInitiated) { [weak self] in
            var loaded: Vault? = nil
            var failure: String? = nil
            if FileManager.default.fileExists(atPath: url.path) {
                do {
                    let combined = try Data(contentsOf: url)
                    let plain = try VaultCrypto.decrypt(combined)
                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .iso8601
                    loaded = try decoder.decode(Vault.self, from: plain)
                } catch {
                    // Never overwrite a vault we could not read.
                    failure = "Your vault could not be decrypted on this Mac. Nothing was changed. (\(error.localizedDescription))"
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                if let loaded { self.vault = loaded }
                self.loadError = failure
                self.isLoaded = true
            }
        }
    }

    func save() {
        guard loadError == nil, isLoaded else { return }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            let plain = try encoder.encode(vault)
            let combined = try VaultCrypto.encrypt(plain)
            let url = vaultURL
            if FileManager.default.fileExists(atPath: url.path) {
                let backup = url.appendingPathExtension("bak")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.copyItem(at: url, to: backup)
            }
            try combined.write(to: url, options: [.atomic])
        } catch {
            loadError = "Saving failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Apps and profiles

    func addApp(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        vault.apps.append(AppEntry(name: trimmed, colorIndex: vault.apps.count % Palette.count))
        save()
    }

    func deleteApp(_ app: AppEntry) {
        vault.apps.removeAll { $0.id == app.id }
        save()
    }

    func addProfile(appID: UUID, name: String, email: String,
                    verifier: (salt: Data, hash: Data, iterations: Int)) {
        guard let idx = vault.apps.firstIndex(where: { $0.id == appID }) else { return }
        let profile = Profile(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            saltBase64: verifier.salt.base64EncodedString(),
            hashBase64: verifier.hash.base64EncodedString(),
            iterations: verifier.iterations
        )
        vault.apps[idx].profiles.append(profile)
        save()
    }

    func deleteProfile(appID: UUID, profileID: UUID) {
        guard let idx = vault.apps.firstIndex(where: { $0.id == appID }) else { return }
        vault.apps[idx].profiles.removeAll { $0.id == profileID }
        save()
    }

    func changePassword(appID: UUID, profileID: UUID,
                        verifier: (salt: Data, hash: Data, iterations: Int)) {
        guard let a = vault.apps.firstIndex(where: { $0.id == appID }),
              let p = vault.apps[a].profiles.firstIndex(where: { $0.id == profileID }) else { return }
        vault.apps[a].profiles[p].saltBase64 = verifier.salt.base64EncodedString()
        vault.apps[a].profiles[p].hashBase64 = verifier.hash.base64EncodedString()
        vault.apps[a].profiles[p].iterations = verifier.iterations
        vault.apps[a].profiles[p].streak = 0
        vault.apps[a].profiles[p].nextDueAt = Date()
        save()
    }

    func recordResult(appID: UUID, profileID: UUID, correct: Bool) {
        guard let a = vault.apps.firstIndex(where: { $0.id == appID }),
              let p = vault.apps[a].profiles.firstIndex(where: { $0.id == profileID }) else { return }
        vault.apps[a].profiles[p].attempts += 1
        vault.apps[a].profiles[p].lastTestedAt = Date()
        if correct {
            vault.apps[a].profiles[p].correct += 1
            vault.apps[a].profiles[p].streak += 1
        } else {
            vault.apps[a].profiles[p].streak = 0
        }
        vault.apps[a].profiles[p].nextDueAt = Spacing.nextDue(streak: vault.apps[a].profiles[p].streak)
        save()
    }

    // MARK: - Queries

    struct Target: Identifiable, Hashable {
        var app: AppEntry
        var profile: Profile
        var id: UUID { profile.id }
    }

    var allTargets: [Target] {
        vault.apps.flatMap { app in app.profiles.map { Target(app: app, profile: $0) } }
    }

    var dueTargets: [Target] { allTargets.filter { $0.profile.isDue } }

    func randomTarget(dueOnly: Bool) -> Target? {
        let pool = dueOnly && !dueTargets.isEmpty ? dueTargets : allTargets
        return pool.randomElement()
    }

    func target(appID: UUID, profileID: UUID) -> Target? {
        guard let app = vault.apps.first(where: { $0.id == appID }),
              let profile = app.profiles.first(where: { $0.id == profileID }) else { return nil }
        return Target(app: app, profile: profile)
    }
}

enum Palette {
    // Imperial palette: vermilion, gold, jade, lapis, plum.
    static let colors: [Color] = [
        Color(red: 0.92, green: 0.16, blue: 0.14),
        Color(red: 0.98, green: 0.78, blue: 0.28),
        Color(red: 0.16, green: 0.72, blue: 0.55),
        Color(red: 0.20, green: 0.45, blue: 0.95),
        Color(red: 0.98, green: 0.50, blue: 0.12),
        Color(red: 0.78, green: 0.22, blue: 0.55),
        Color(red: 0.85, green: 0.72, blue: 0.38),
        Color(red: 0.55, green: 0.25, blue: 0.85)
    ]
    static var count: Int { colors.count }
    static func color(_ index: Int) -> Color { colors[((index % count) + count) % count] }
}
