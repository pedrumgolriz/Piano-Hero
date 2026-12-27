import Foundation
import Combine

// MARK: - Daily Practice Streak & Band Profile Store

struct PracticeSessionRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    let songId: String
    let songTitle: String
    let mode: String
    let accuracy: Double
    let score: Int
    let durationSeconds: Double
    let date: Date
}

struct BandProfileData: Codable {
    var dailyMinutes: [String: Double] = [:]
    var dailySongsCompleted: [String: Int] = [:]
    var totalSecondsPlayed: Double = 0
    var totalSongsCompleted: Int = 0
    var totalNotesHit: Int = 0
    var accuracySum: Double = 0
    var accuracyCount: Int = 0
    var highestStreak: Int = 0
    var longestDailyStreak: Int = 0
    var recentSessions: [PracticeSessionRecord] = []
}

struct DailyActivityPoint: Identifiable {
    let id: String
    let dayLabel: String
    let minutes: Double
    let isToday: Bool
}

@MainActor
final class BandProfileManager: ObservableObject {
    private static let storageKey = "PianoHero.BandProfile"

    @Published private(set) var data: BandProfileData
    private var profileId: UUID?

    private var activeStorageKey: String {
        profileId.map { PlayerProfileStore.bandProfileStorageKey(for: $0) } ?? Self.storageKey
    }

    init(profileId: UUID? = nil) {
        self.profileId = profileId
        let key = profileId.map { PlayerProfileStore.bandProfileStorageKey(for: $0) } ?? Self.storageKey
        if let raw = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(BandProfileData.self, from: raw) {
            self.data = decoded
        } else {
            self.data = BandProfileData()
        }
    }

    func switchProfile(to id: UUID) {
        profileId = id
        let key = PlayerProfileStore.bandProfileStorageKey(for: id)
        if let raw = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(BandProfileData.self, from: raw) {
            self.data = decoded
        } else {
            self.data = BandProfileData()
        }
    }

    static func currentDailyStreak(for profileId: UUID) -> Int {
        let key = PlayerProfileStore.bandProfileStorageKey(for: profileId)
        guard let raw = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(BandProfileData.self, from: raw) else {
            return 0
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func qualifies(_ k: String) -> Bool {
            (decoded.dailySongsCompleted[k] ?? 0) >= 1 || (decoded.dailyMinutes[k] ?? 0) >= 1.0
        }
        var cursor = today
        if !qualifies(dayKey(for: today, calendar: cal)) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return 0 }
            if !qualifies(dayKey(for: yesterday, calendar: cal)) { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while qualifies(dayKey(for: cursor, calendar: cal)) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    // MARK: - Calendar Helpers

    private static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    private func dayQualifies(_ key: String) -> Bool {
        (data.dailySongsCompleted[key] ?? 0) >= 1 || (data.dailyMinutes[key] ?? 0) >= 1.0
    }

    // MARK: - Computed Metrics

    var currentDailyStreak: Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let todayKey = Self.dayKey(for: today, calendar: cal)
        var cursor = today
        if !dayQualifies(todayKey) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return 0 }
            let yKey = Self.dayKey(for: yesterday, calendar: cal)
            if !dayQualifies(yKey) { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while true {
            let key = Self.dayKey(for: cursor, calendar: cal)
            if dayQualifies(key) {
                streak += 1
                guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else {
                break
            }
        }
        return streak
    }

    var longestDailyStreak: Int {
        max(data.longestDailyStreak, currentDailyStreak)
    }

    var minutesToday: Double {
        let key = Self.dayKey(for: Date())
        return data.dailyMinutes[key] ?? 0
    }

    var totalMinutes: Double {
        data.totalSecondsPlayed / 60.0
    }

    var averageAccuracy: Double {
        guard data.accuracyCount > 0 else { return 0 }
        return data.accuracySum / Double(data.accuracyCount)
    }

    var last7Days: [DailyActivityPoint] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let df = DateFormatter()
        df.dateFormat = "EEE"
        return (-6...0).compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: offset, to: today) else { return nil }
            let key = Self.dayKey(for: date, calendar: cal)
            return DailyActivityPoint(
                id: key,
                dayLabel: df.string(from: date).uppercased(),
                minutes: data.dailyMinutes[key] ?? 0,
                isToday: offset == 0
            )
        }
    }

    // MARK: - Recording

    func recordActivePlayTime(seconds: Double) {
        guard seconds > 0.1 else { return }
        let key = Self.dayKey(for: Date())
        data.dailyMinutes[key, default: 0] += seconds / 60.0
        data.totalSecondsPlayed += seconds
        let current = currentDailyStreak
        if current > data.longestDailyStreak {
            data.longestDailyStreak = current
        }
        save()
    }

    func recordCompletedSession(
        songId: String,
        songTitle: String,
        mode: GameMode,
        accuracy: Double,
        score: Int,
        notesHit: Int,
        maxStreak: Int,
        durationSeconds: Double
    ) {
        let now = Date()
        let key = Self.dayKey(for: now)
        data.dailySongsCompleted[key, default: 0] += 1
        data.totalSongsCompleted += 1
        data.totalNotesHit += max(0, notesHit)
        data.accuracySum += accuracy
        data.accuracyCount += 1
        if maxStreak > data.highestStreak {
            data.highestStreak = maxStreak
        }
        let session = PracticeSessionRecord(
            songId: songId,
            songTitle: songTitle,
            mode: mode.rawValue,
            accuracy: accuracy,
            score: score,
            durationSeconds: durationSeconds,
            date: now
        )
        data.recentSessions.insert(session, at: 0)
        if data.recentSessions.count > 10 {
            data.recentSessions = Array(data.recentSessions.prefix(10))
        }
        let current = currentDailyStreak
        if current > data.longestDailyStreak {
            data.longestDailyStreak = current
        }
        save()
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(encoded, forKey: activeStorageKey)
        }
    }

    /// Populates realistic sample stats only in screenshot demo mode (never persisted).
    func loadDemoPreview() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let sampleMins: [Double] = [14.0, 22.5, 8.0, 31.0, 19.0, 27.5, 16.0]
        var minsMap: [String: Double] = [:]
        var songsMap: [String: Int] = [:]
        for (idx, m) in sampleMins.enumerated() {
            if let d = cal.date(byAdding: .day, value: idx - 6, to: today) {
                let k = Self.dayKey(for: d, calendar: cal)
                minsMap[k] = m
                songsMap[k] = idx >= 2 ? 2 : 1
            }
        }
        data = BandProfileData(
            dailyMinutes: minsMap,
            dailySongsCompleted: songsMap,
            totalSecondsPlayed: 138.0 * 60.0,
            totalSongsCompleted: 18,
            totalNotesHit: 4820,
            accuracySum: 18.0 * 93.4,
            accuracyCount: 18,
            highestStreak: 142,
            longestDailyStreak: 7,
            recentSessions: [
                PracticeSessionRecord(songId: "builtin-fur-elise", songTitle: "Für Elise", mode: "Play", accuracy: 96.4, score: 42800, durationSeconds: 185, date: Date().addingTimeInterval(-600)),
                PracticeSessionRecord(songId: "builtin-fur-elise", songTitle: "Für Elise", mode: "Practice", accuracy: 94.1, score: 38500, durationSeconds: 165, date: Date().addingTimeInterval(-3600)),
                PracticeSessionRecord(songId: "joplin-maple-leaf-rag", songTitle: "Maple Leaf Rag", mode: "Play", accuracy: 91.8, score: 71200, durationSeconds: 195, date: Date().addingTimeInterval(-86400)),
                PracticeSessionRecord(songId: "debussy-clair-de-lune", songTitle: "Clair de Lune", mode: "Practice", accuracy: 89.5, score: 54900, durationSeconds: 295, date: Date().addingTimeInterval(-172800))
            ]
        )
    }
}
