import Foundation
import SwiftUI
import Combine

// MARK: - Player Profile Model

struct PlayerProfile: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var avatarEmoji: String
    var accentHex: String
    let createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        avatarEmoji: String = "🎹",
        accentHex: String = "38BDF8",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.avatarEmoji = avatarEmoji
        self.accentHex = accentHex
        self.createdAt = createdAt
    }

    var accentColor: Color { Color(hex: accentHex) }

    static let avatarPresets: [String] = [
        "🎹", "🎸", "🔥", "⚡", "🌟", "🎵",
        "🦊", "🐉", "👑", "🎧", "🚀", "🎼"
    ]

    static let colorPresets: [(name: String, hex: String)] = [
        ("Cyan", "38BDF8"),
        ("Amber", "F59E0B"),
        ("Magenta", "EC4899"),
        ("Emerald", "22C55E"),
        ("Violet", "A855F7"),
        ("Coral", "EF4444"),
        ("Teal", "14B8A6"),
        ("Orange", "F97316")
    ]
}

// MARK: - Shared Song Leaderboard Types

struct LeaderboardEntry: Identifiable, Equatable {
    var id: UUID { profile.id }
    let profile: PlayerProfile
    let record: SongHighScore
}

struct SongRecordOutcome: Equatable, Hashable {
    let isNewPersonalBest: Bool
    let isNewOverallLeader: Bool
    let previousLeaderName: String?
    let previousLeaderScore: Int?
    let dethronedOtherPlayer: Bool
}

struct PlayerProfileRanking: Identifiable {
    var id: UUID { profile.id }
    let profile: PlayerProfile
    let crowns: Int
    let totalStars: Int
    let songsPlayed: Int
    let careerStars: Int
    let lessonsCompleted: Int
    let dailyStreak: Int
}

// MARK: - Multi-Profile Store

@MainActor
final class PlayerProfileStore: ObservableObject {
    private static let profilesKey = "PianoHero.Profiles.v1"
    private static let activeProfileIdKey = "PianoHero.ActiveProfileId.v1"
    private static let scoresByProfileKey = "PianoHero.ProfileHighScores.v1"

    // Legacy keys migrated into default Player 1 on first multi-profile launch
    private static let legacyCareerKey = "PianoHero.CareerProgress.v1"
    private static let legacyBandProfileKey = "PianoHero.BandProfile"
    private static let legacyLearningKey = "PianoHero.Learning.CompletedLessons"

    static func careerStorageKey(for profileId: UUID) -> String {
        "PianoHero.CareerProgress.v1.\(profileId.uuidString)"
    }

    static func bandProfileStorageKey(for profileId: UUID) -> String {
        "PianoHero.BandProfile.\(profileId.uuidString)"
    }

    static func learningStorageKey(for profileId: UUID) -> String {
        "PianoHero.Learning.CompletedLessons.\(profileId.uuidString)"
    }

    @Published private(set) var profiles: [PlayerProfile]
    @Published private(set) var activeProfileId: UUID
    @Published private(set) var scoresByProfile: [UUID: [String: SongHighScore]]

    init() {
        let defaults = UserDefaults.standard

        if let data = defaults.data(forKey: Self.profilesKey),
           let decoded = try? JSONDecoder().decode([PlayerProfile].self, from: data),
           !decoded.isEmpty {
            self.profiles = decoded
            if let savedActive = defaults.string(forKey: Self.activeProfileIdKey),
               let uuid = UUID(uuidString: savedActive),
               decoded.contains(where: { $0.id == uuid }) {
                self.activeProfileId = uuid
            } else {
                self.activeProfileId = decoded[0].id
            }

            if let scoresData = defaults.data(forKey: Self.scoresByProfileKey),
               let rawMap = try? JSONDecoder().decode([String: [String: SongHighScore]].self, from: scoresData) {
                var parsed: [UUID: [String: SongHighScore]] = [:]
                for (k, v) in rawMap {
                    if let uid = UUID(uuidString: k) {
                        parsed[uid] = v
                    }
                }
                self.scoresByProfile = parsed
            } else {
                self.scoresByProfile = [:]
            }
        } else {
            // First launch with multi-profile support: create default Player 1 and migrate all existing progress!
            let defaultProfile = PlayerProfile(
                name: "Player 1",
                avatarEmoji: "🎹",
                accentHex: "38BDF8"
            )
            self.profiles = [defaultProfile]
            self.activeProfileId = defaultProfile.id

            let legacyScores = HighScoreStore.loadAll()
            self.scoresByProfile = legacyScores.isEmpty ? [:] : [defaultProfile.id: legacyScores]

            // Migrate legacy Career, BandProfile, and Learning progress into default profile's scoped keys
            let careerScoped = Self.careerStorageKey(for: defaultProfile.id)
            if defaults.data(forKey: careerScoped) == nil,
               let legacyCareer = defaults.data(forKey: Self.legacyCareerKey) {
                defaults.set(legacyCareer, forKey: careerScoped)
            }

            let bandScoped = Self.bandProfileStorageKey(for: defaultProfile.id)
            if defaults.data(forKey: bandScoped) == nil,
               let legacyBand = defaults.data(forKey: Self.legacyBandProfileKey) {
                defaults.set(legacyBand, forKey: bandScoped)
            }

            let learningScoped = Self.learningStorageKey(for: defaultProfile.id)
            if defaults.stringArray(forKey: learningScoped) == nil,
               let legacyLearning = defaults.stringArray(forKey: Self.legacyLearningKey) {
                defaults.set(legacyLearning, forKey: learningScoped)
            }

            saveProfiles()
            saveActiveProfileId()
            saveScores()
        }
    }

    var activeProfile: PlayerProfile {
        profiles.first(where: { $0.id == activeProfileId }) ?? profiles[0]
    }

    var activeHighScores: [String: SongHighScore] {
        scoresByProfile[activeProfileId] ?? [:]
    }

    func profile(for id: UUID) -> PlayerProfile? {
        profiles.first(where: { $0.id == id })
    }

    func highScores(for profileId: UUID) -> [String: SongHighScore] {
        scoresByProfile[profileId] ?? [:]
    }

    // MARK: - Profile Management

    func switchProfile(to id: UUID) {
        guard profiles.contains(where: { $0.id == id }), id != activeProfileId else { return }
        activeProfileId = id
        saveActiveProfileId()
    }

    @discardableResult
    func addProfile(name: String, avatarEmoji: String, accentHex: String) -> PlayerProfile {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Player \(profiles.count + 1)" : trimmed
        let profile = PlayerProfile(
            name: finalName,
            avatarEmoji: avatarEmoji.isEmpty ? "🎹" : avatarEmoji,
            accentHex: accentHex
        )
        profiles.append(profile)
        saveProfiles()
        return profile
    }

    func updateProfile(_ id: UUID, name: String, avatarEmoji: String, accentHex: String) {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            profiles[idx].name = trimmed
        }
        if !avatarEmoji.isEmpty {
            profiles[idx].avatarEmoji = avatarEmoji
        }
        profiles[idx].accentHex = accentHex
        saveProfiles()
    }

    func deleteProfile(_ id: UUID) {
        guard profiles.count > 1,
              let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles.remove(at: idx)
        scoresByProfile.removeValue(forKey: id)

        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Self.careerStorageKey(for: id))
        defaults.removeObject(forKey: Self.bandProfileStorageKey(for: id))
        defaults.removeObject(forKey: Self.learningStorageKey(for: id))

        if activeProfileId == id {
            activeProfileId = profiles[0].id
            saveActiveProfileId()
        }
        saveProfiles()
        saveScores()
    }

    // MARK: - Shared Song Scores & Leaderboards

    @discardableResult
    func recordScore(profileId: UUID, songId: String, score: SongHighScore) -> SongRecordOutcome {
        let previousLeader = leader(for: songId)
        var profileScores = scoresByProfile[profileId] ?? [:]
        let previousPersonal = profileScores[songId]
        let isNewPersonalBest = (previousPersonal == nil) || (score.bestScore > (previousPersonal?.bestScore ?? -1))

        if let existing = previousPersonal {
            let merged = SongHighScore(
                bestScore: max(existing.bestScore, score.bestScore),
                bestAccuracy: max(existing.bestAccuracy, score.bestAccuracy),
                bestStars: max(existing.bestStars, score.bestStars),
                bestGrade: score.bestScore >= existing.bestScore ? score.bestGrade : existing.bestGrade,
                maxStreak: max(existing.maxStreak, score.maxStreak)
            )
            profileScores[songId] = merged
        } else {
            profileScores[songId] = score
        }

        scoresByProfile[profileId] = profileScores
        saveScores()

        if profileId == activeProfileId {
            HighScoreStore.save(songId: songId, score: score)
        }

        let newLeader = leader(for: songId)
        let isNewOverallLeader = newLeader?.profile.id == profileId && isNewPersonalBest
        let dethronedOtherPlayer: Bool
        if let prev = previousLeader, prev.profile.id != profileId, score.bestScore > prev.record.bestScore {
            dethronedOtherPlayer = true
        } else {
            dethronedOtherPlayer = false
        }

        return SongRecordOutcome(
            isNewPersonalBest: isNewPersonalBest,
            isNewOverallLeader: isNewOverallLeader,
            previousLeaderName: previousLeader?.profile.name,
            previousLeaderScore: previousLeader?.record.bestScore,
            dethronedOtherPlayer: dethronedOtherPlayer
        )
    }

    /// Returns all profiles who have a recorded Play Mode score on songId, sorted highest score first.
    func leaderboard(for songId: String) -> [LeaderboardEntry] {
        var entries: [LeaderboardEntry] = []
        for profile in profiles {
            if let rec = scoresByProfile[profile.id]?[songId] {
                entries.append(LeaderboardEntry(profile: profile, record: rec))
            }
        }
        return entries.sorted { a, b in
            if a.record.bestScore != b.record.bestScore {
                return a.record.bestScore > b.record.bestScore
            }
            if a.record.bestAccuracy != b.record.bestAccuracy {
                return a.record.bestAccuracy > b.record.bestAccuracy
            }
            return a.profile.name.localizedCaseInsensitiveCompare(b.profile.name) == .orderedAscending
        }
    }

    func leader(for songId: String) -> LeaderboardEntry? {
        leaderboard(for: songId).first
    }

    func allSongIdsWithScores() -> [String] {
        var ids = Set<String>()
        for map in scoresByProfile.values {
            for k in map.keys { ids.insert(k) }
        }
        return Array(ids)
    }

    func crownCount(for profileId: UUID) -> Int {
        var crowns = 0
        for songId in allSongIdsWithScores() {
            if leader(for: songId)?.profile.id == profileId {
                crowns += 1
            }
        }
        return crowns
    }

    func allProfileRankings() -> [PlayerProfileRanking] {
        let songIds = allSongIdsWithScores()
        var crownCounts: [UUID: Int] = [:]
        for sid in songIds {
            if let top = leader(for: sid) {
                crownCounts[top.profile.id, default: 0] += 1
            }
        }

        return profiles.map { profile in
            let scores = scoresByProfile[profile.id] ?? [:]
            let totalStars = scores.values.reduce(0) { $0 + $1.bestStars }
            return PlayerProfileRanking(
                profile: profile,
                crowns: crownCounts[profile.id] ?? 0,
                totalStars: totalStars,
                songsPlayed: scores.count,
                careerStars: CareerManager.totalStars(for: profile.id),
                lessonsCompleted: LearningProgressStore.completedCount(for: profile.id),
                dailyStreak: BandProfileManager.currentDailyStreak(for: profile.id)
            )
        }.sorted { a, b in
            if a.crowns != b.crowns { return a.crowns > b.crowns }
            if a.totalStars != b.totalStars { return a.totalStars > b.totalStars }
            if a.careerStars != b.careerStars { return a.careerStars > b.careerStars }
            return a.profile.name.localizedCaseInsensitiveCompare(b.profile.name) == .orderedAscending
        }
    }

    // MARK: - Persistence

    private func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: Self.profilesKey)
        }
    }

    private func saveActiveProfileId() {
        UserDefaults.standard.set(activeProfileId.uuidString, forKey: Self.activeProfileIdKey)
    }

    private func saveScores() {
        var stringKeyed: [String: [String: SongHighScore]] = [:]
        for (k, v) in scoresByProfile {
            stringKeyed[k.uuidString] = v
        }
        if let data = try? JSONEncoder().encode(stringKeyed) {
            UserDefaults.standard.set(data, forKey: Self.scoresByProfileKey)
        }
    }
}
