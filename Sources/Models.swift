import Foundation

struct Profile: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var email: String = ""
    // Only a salted slow hash of the password is ever stored.
    // The password itself is never saved and cannot be revealed.
    var saltBase64: String
    var hashBase64: String
    var iterations: Int
    var createdAt: Date = Date()
    var lastTestedAt: Date? = nil
    var nextDueAt: Date = Date()
    var streak: Int = 0
    var attempts: Int = 0
    var correct: Int = 0

    var isDue: Bool { nextDueAt <= Date() }

    var dueLabel: String {
        if isDue { return "due now" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()),
                                                   to: Calendar.current.startOfDay(for: nextDueAt)).day ?? 0
        if days <= 1 { return "due tomorrow" }
        return "due in \(days) days"
    }
}

struct AppEntry: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var colorIndex: Int = 0
    var profiles: [Profile] = []
}

struct Vault: Codable {
    var apps: [AppEntry] = []
}

/// Spacing ladder, in days. A correct recall climbs it; a miss drops
/// back to the start so the profile returns the same day.
enum Spacing {
    static let ladderDays = [0, 1, 3, 7, 14, 30, 60, 120]

    static func nextDue(streak: Int, now: Date = Date()) -> Date {
        let idx = min(max(streak, 0), ladderDays.count - 1)
        return Calendar.current.date(byAdding: .day, value: ladderDays[idx], to: now) ?? now
    }
}
