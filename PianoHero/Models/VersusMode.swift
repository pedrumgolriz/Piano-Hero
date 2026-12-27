import Foundation

// MARK: - Turn-Based Versus Mode Models

enum VersusMatchLength: String, CaseIterable, Identifiable {
    case showdown60s = "60s Showdown"
    case fullSong = "Full Song"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .showdown60s: return "60 seconds of the song's main part — punchy head-to-head!"
        case .fullSong: return "Play the entire song from start to finish"
        }
    }

    var badgeText: String {
        self == .showdown60s ? "60s SHOWDOWN" : "FULL SONG"
    }
}

struct VersusTurnResult: Identifiable, Hashable {
    var id: UUID { player.id }
    let player: PlayerProfile
    let score: Int
    let accuracy: Double
    let stars: Int
    let grade: String
    let maxStreak: Int
    let perfectCount: Int
    let greatCount: Int
    let goodCount: Int
    let missCount: Int
    let recordOutcome: SongRecordOutcome?
}

enum VersusPhase: Equatable {
    case handoff
    case playing
    case turnRecap
    case finalResults
}

struct VersusSession {
    let song: Song
    let players: [PlayerProfile]
    let matchLength: VersusMatchLength
    var currentTurnIndex: Int = 0
    var phase: VersusPhase = .handoff
    var results: [VersusTurnResult] = []

    var currentPlayer: PlayerProfile {
        players[min(currentTurnIndex, max(0, players.count - 1))]
    }

    var nextPlayer: PlayerProfile? {
        let next = currentTurnIndex + 1
        return next < players.count ? players[next] : nil
    }

    var lastResult: VersusTurnResult? {
        results.last
    }

    var rankedResults: [VersusTurnResult] {
        results.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            if a.accuracy != b.accuracy { return a.accuracy > b.accuracy }
            return a.maxStreak > b.maxStreak
        }
    }

    var leaderSoFar: VersusTurnResult? {
        rankedResults.first
    }

    var winner: VersusTurnResult? {
        rankedResults.first
    }

    var isTie: Bool {
        let ranked = rankedResults
        guard ranked.count >= 2 else { return false }
        return ranked[0].score == ranked[1].score
    }

    var victoryMargin: Int {
        let ranked = rankedResults
        guard ranked.count >= 2 else { return 0 }
        return max(0, ranked[0].score - ranked[1].score)
    }

    func rematchSession() -> VersusSession {
        VersusSession(
            song: song,
            players: players,
            matchLength: matchLength,
            currentTurnIndex: 0,
            phase: .handoff,
            results: []
        )
    }
}
