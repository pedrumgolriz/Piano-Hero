import Foundation
import SwiftUI

// MARK: - Arcade-style Career Mode Data & Progression

struct CareerGig: Identifiable, Hashable {
    let songId: String
    let isEncore: Bool
    let subtitle: String

    var id: String { songId }
}

struct CareerVenue: Identifiable, Hashable {
    let id: String
    let tierNumber: Int
    let name: String
    let tagline: String
    let icon: String
    let accentHex: String
    let songs: [CareerGig] // 4 main gigs + 1 Encore

    var mainGigs: [CareerGig] { songs.filter { !$0.isEncore } }
    var encoreGig: CareerGig? { songs.first(where: { $0.isEncore }) }
    var maxStars: Int { songs.count * 5 }
    var accentColor: Color { Color(hex: accentHex) }
}

struct CareerSongRecord: Codable, Hashable {
    var bestStars: Int
    var bestScore: Int
    var bestAccuracy: Double
    var cleared: Bool
}

struct CareerCompletionOutcome: Equatable {
    let venueId: String
    let venueName: String
    let gigCleared: Bool
    let newlyCleared: Bool
    let encoreUnlocked: Bool
    let nextVenueUnlockedName: String?
    let starsEarned: Int
    let fansGained: Int
}

struct CareerProgressData: Codable {
    var records: [String: CareerSongRecord] = [:]
    var unlockAllVenues: Bool = false
}

enum CareerRank: String {
    case bedroomBeginner = "Bedroom Beginner"
    case openMicRegular = "Open Mic Regular"
    case loungePianist = "Lounge Pianist"
    case arenaHeadliner = "Arena Headliner"
    case symphonyVirtuoso = "Symphony Virtuoso"
    case pianoHeroLegend = "Piano Hero Legend"

    var icon: String {
        switch self {
        case .bedroomBeginner: return "music.note"
        case .openMicRegular: return "mic.fill"
        case .loungePianist: return "pianokeys"
        case .arenaHeadliner: return "flame.fill"
        case .symphonyVirtuoso: return "sparkles"
        case .pianoHeroLegend: return "crown.fill"
        }
    }

    var color: Color {
        switch self {
        case .bedroomBeginner: return Color(red: 0.25, green: 0.90, blue: 0.55)
        case .openMicRegular: return Color(red: 0.25, green: 0.88, blue: 1.0)
        case .loungePianist: return Color(red: 0.72, green: 0.50, blue: 1.0)
        case .arenaHeadliner: return Color(red: 1.0, green: 0.56, blue: 0.16)
        case .symphonyVirtuoso: return Color(red: 1.0, green: 0.82, blue: 0.20)
        case .pianoHeroLegend: return Color(red: 1.0, green: 0.24, blue: 0.66)
        }
    }

    static func forStars(_ stars: Int) -> CareerRank {
        switch stars {
        case 0..<15:   return .bedroomBeginner
        case 15..<35:  return .openMicRegular
        case 35..<60:  return .loungePianist
        case 60..<90:  return .arenaHeadliner
        case 90..<120: return .symphonyVirtuoso
        default:       return .pianoHeroLegend
        }
    }
}

@MainActor
final class CareerManager: ObservableObject {
    static let storageKey = "PianoHero.CareerProgress"

    /// 6 Iconic Arcade-style Venues using 100% verified Public Domain catalog.json song IDs
    static let venues: [CareerVenue] = [
        CareerVenue(
            id: "venue-1-basement",
            tierNumber: 1,
            name: "Basement Practice",
            tagline: "Warm up your fingers and nail your first timeless melodies",
            icon: "house.fill",
            accentHex: "2EE68A",
            songs: [
                CareerGig(songId: "builtin-twinkle", isEncore: false, subtitle: "Opening Warmup"),
                CareerGig(songId: "bach-minuet-in-g", isEncore: false, subtitle: "Baroque Two-Hand Flow"),
                CareerGig(songId: "pachelbel-canon-in-d", isEncore: false, subtitle: "Timeless Chord Progression"),
                CareerGig(songId: "schumann-happy-farmer", isEncore: false, subtitle: "Cheerful Left-Hand Melody"),
                CareerGig(songId: "beethoven-moonlight-1", isEncore: true, subtitle: "ENCORE • Moonlight Showcase")
            ]
        ),
        CareerVenue(
            id: "venue-2-coffeehouse",
            tierNumber: 2,
            name: "Coffeehouse Acoustic",
            tagline: "Expressive café preludes and lyrical romantic miniatures",
            icon: "cup.and.saucer.fill",
            accentHex: "38D9FF",
            songs: [
                CareerGig(songId: "satie-gymnopedie-1", isEncore: false, subtitle: "Parisian Café Chill"),
                CareerGig(songId: "chopin-prelude-e-minor", isEncore: false, subtitle: "Expressive Chords"),
                CareerGig(songId: "schumann-traumerei", isEncore: false, subtitle: "Evening Reverie"),
                CareerGig(songId: "schubert-ave-maria", isEncore: false, subtitle: "Classic Cantabile Melody"),
                CareerGig(songId: "debussy-arabesque-1", isEncore: true, subtitle: "ENCORE • Flowing Arpeggios")
            ]
        ),
        CareerVenue(
            id: "venue-3-ragtime-lounge",
            tierNumber: 3,
            name: "Ragtime & Parlor Lounge",
            tagline: "Syncopated Scott Joplin rags and playful concert dances",
            icon: "music.quarternote.3",
            accentHex: "B366FF",
            songs: [
                CareerGig(songId: "debussy-golliwoggs-cakewalk", isEncore: false, subtitle: "Syncopated Opener"),
                CareerGig(songId: "bizet-habanera", isEncore: false, subtitle: "Rhythmic Bass Groove"),
                CareerGig(songId: "tchaikovsky-sugar-plum", isEncore: false, subtitle: "Delicate Staccato"),
                CareerGig(songId: "joplin-entertainer", isEncore: false, subtitle: "Scott Joplin Classic"),
                CareerGig(songId: "joplin-maple-leaf-rag", isEncore: true, subtitle: "ENCORE • King of Ragtime")
            ]
        ),
        CareerVenue(
            id: "venue-4-romantic-theater",
            tierNumber: 4,
            name: "Romantic Theater",
            tagline: "Iconic concert-hall favorites and dramatic showstoppers",
            icon: "flame.fill",
            accentHex: "FF7A26",
            songs: [
                CareerGig(songId: "builtin-fur-elise", isEncore: false, subtitle: "Beethoven's Signature"),
                CareerGig(songId: "chopin-nocturne-op9-2", isEncore: false, subtitle: "Velvet Nocturne"),
                CareerGig(songId: "debussy-clair-de-lune", isEncore: false, subtitle: "Impressionist Masterpiece"),
                CareerGig(songId: "grieg-mountain-king", isEncore: false, subtitle: "Accelerating Crescendo"),
                CareerGig(songId: "mozart-alla-turca", isEncore: true, subtitle: "ENCORE • Turkish March")
            ]
        ),
        CareerVenue(
            id: "venue-5-symphony-hall",
            tierNumber: 5,
            name: "Symphony Hall",
            tagline: "Grand orchestral transcriptions and sweeping waltzes",
            icon: "sparkles",
            accentHex: "FFD12E",
            songs: [
                CareerGig(songId: "builtin-chopin-waltz-csharp", isEncore: false, subtitle: "Chopin Virtuoso Waltz"),
                CareerGig(songId: "bach-jesu-joy", isEncore: false, subtitle: "Baroque Triplet Drive"),
                CareerGig(songId: "builtin-1812-overture", isEncore: false, subtitle: "Cannon-Fire Overture"),
                CareerGig(songId: "tchaikovsky-waltz-flowers", isEncore: false, subtitle: "Grand Orchestral Waltz"),
                CareerGig(songId: "brahms-hungarian-dance-5", isEncore: true, subtitle: "ENCORE • Gypsy Fire")
            ]
        ),
        CareerVenue(
            id: "venue-6-carnegie",
            tierNumber: 6,
            name: "Carnegie Encore",
            tagline: "Virtuoso showstoppers for true Piano Hero Legends",
            icon: "crown.fill",
            accentHex: "FF2E93",
            songs: [
                CareerGig(songId: "beethoven-moonlight-3", isEncore: false, subtitle: "Presto Agitato Storm"),
                CareerGig(songId: "chopin-fantaisie-impromptu", isEncore: false, subtitle: "Polyrhythmic Virtuoso"),
                CareerGig(songId: "rimsky-bumblebee", isEncore: false, subtitle: "Chromatic Speed Test"),
                CareerGig(songId: "liszt-la-campanella", isEncore: false, subtitle: "The Little Bell"),
                CareerGig(songId: "builtin-hungarian-rhapsody-2", isEncore: true, subtitle: "GRAND ENCORE • Legend Finale")
            ]
        )
    ]

    static let allSongIds: [String] = venues.flatMap { $0.songs.map { $0.songId } }
    static let maxTotalStars: Int = venues.reduce(0) { $0 + $1.maxStars } // 150

    @Published private(set) var progress: CareerProgressData
    private var profileId: UUID?

    private var activeStorageKey: String {
        profileId.map { PlayerProfileStore.careerStorageKey(for: $0) } ?? Self.storageKey
    }

    init(profileId: UUID? = nil) {
        self.profileId = profileId
        let key = profileId.map { PlayerProfileStore.careerStorageKey(for: $0) } ?? Self.storageKey
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(CareerProgressData.self, from: data) {
            self.progress = decoded
        } else {
            self.progress = CareerProgressData()
        }
    }

    func switchProfile(to id: UUID) {
        profileId = id
        let key = PlayerProfileStore.careerStorageKey(for: id)
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(CareerProgressData.self, from: data) {
            self.progress = decoded
        } else {
            self.progress = CareerProgressData()
        }
    }

    static func totalStars(for profileId: UUID) -> Int {
        let key = PlayerProfileStore.careerStorageKey(for: profileId)
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(CareerProgressData.self, from: data) else {
            return 0
        }
        return venues.reduce(0) { sum, v in
            sum + v.songs.reduce(0) { $0 + (decoded.records[$1.songId]?.bestStars ?? 0) }
        }
    }

    var unlockAllVenues: Bool {
        get { progress.unlockAllVenues }
        set {
            progress.unlockAllVenues = newValue
            save()
        }
    }

    var totalStars: Int {
        Self.venues.reduce(0) { total, v in
            total + starsEarned(in: v)
        }
    }

    var rank: CareerRank {
        CareerRank.forStars(totalStars)
    }

    var totalFans: Int {
        var fans = 0
        for v in Self.venues {
            let tierBoost = v.tierNumber * 1_250
            for gig in v.songs {
                if let rec = progress.records[gig.songId] {
                    fans += rec.bestStars * (320 + tierBoost / 2)
                    if rec.cleared { fans += gig.isEncore ? tierBoost * 2 : tierBoost }
                }
            }
        }
        return fans
    }

    func record(for songId: String) -> CareerSongRecord? {
        progress.records[songId]
    }

    func isCleared(songId: String) -> Bool {
        progress.records[songId]?.cleared == true
    }

    func starsEarned(in venue: CareerVenue) -> Int {
        venue.songs.reduce(0) { $0 + (progress.records[$1.songId]?.bestStars ?? 0) }
    }

    func mainGigsClearedCount(in venue: CareerVenue) -> Int {
        venue.mainGigs.filter { isCleared(songId: $0.songId) }.count
    }

    func isVenueUnlocked(_ venue: CareerVenue) -> Bool {
        if progress.unlockAllVenues || venue.tierNumber == 1 { return true }
        guard let prev = Self.venues.first(where: { $0.tierNumber == venue.tierNumber - 1 }) else {
            return true
        }
        // Previous venue's Encore cleared OR at least 15 stars earned in previous venue
        if let encore = prev.encoreGig, isCleared(songId: encore.songId) {
            return true
        }
        return starsEarned(in: prev) >= 15
    }

    func isEncoreUnlocked(in venue: CareerVenue) -> Bool {
        if progress.unlockAllVenues { return true }
        guard isVenueUnlocked(venue) else { return false }
        return mainGigsClearedCount(in: venue) >= 3
    }

    func isGigUnlocked(_ gig: CareerGig, in venue: CareerVenue) -> Bool {
        if progress.unlockAllVenues { return true }
        guard isVenueUnlocked(venue) else { return false }
        return gig.isEncore ? isEncoreUnlocked(in: venue) : true
    }

    func venue(containing songId: String) -> CareerVenue? {
        Self.venues.first { v in v.songs.contains(where: { $0.songId == songId }) }
    }

    /// Returns the next unlocked gig in Career Mode after `songId` (either in the same venue or the next venue).
    func nextCareerSongId(after songId: String) -> String? {
        guard let venue = venue(containing: songId),
              let idx = venue.songs.firstIndex(where: { $0.songId == songId }) else {
            return nil
        }
        // Check remaining gigs in the same venue
        for nextIdx in (idx + 1)..<venue.songs.count {
            let candidate = venue.songs[nextIdx]
            if isGigUnlocked(candidate, in: venue) {
                return candidate.songId
            }
        }
        // Otherwise check first unlocked gig of next venue
        if let nextVenue = Self.venues.first(where: { $0.tierNumber == venue.tierNumber + 1 }),
           isVenueUnlocked(nextVenue),
           let first = nextVenue.songs.first {
            return first.songId
        }
        return nil
    }

    /// Records a completed Career Mode gig and returns newly unlocked milestones for the Results screen.
    @discardableResult
    func recordCompletion(songId: String, stars: Int, score: Int, accuracy: Double) -> CareerCompletionOutcome? {
        guard let venue = venue(containing: songId) else { return nil }

        let wasCleared = isCleared(songId: songId)
        let wasEncoreUnlocked = isEncoreUnlocked(in: venue)
        let nextVenue = Self.venues.first(where: { $0.tierNumber == venue.tierNumber + 1 })
        let wasNextVenueUnlocked = nextVenue.map { isVenueUnlocked($0) } ?? false
        let fansBefore = totalFans

        let clampedStars = max(1, min(5, stars))
        let gigCleared = clampedStars >= 3 || accuracy >= 60.0

        var existing = progress.records[songId] ?? CareerSongRecord(
            bestStars: 0,
            bestScore: 0,
            bestAccuracy: 0,
            cleared: false
        )
        existing.bestStars = max(existing.bestStars, clampedStars)
        existing.bestScore = max(existing.bestScore, score)
        existing.bestAccuracy = max(existing.bestAccuracy, accuracy)
        if gigCleared { existing.cleared = true }
        progress.records[songId] = existing
        save()

        let nowEncoreUnlocked = isEncoreUnlocked(in: venue)
        let nowNextVenueUnlocked = nextVenue.map { isVenueUnlocked($0) } ?? false
        let fansGained = max(0, totalFans - fansBefore)

        return CareerCompletionOutcome(
            venueId: venue.id,
            venueName: venue.name,
            gigCleared: gigCleared,
            newlyCleared: gigCleared && !wasCleared,
            encoreUnlocked: !wasEncoreUnlocked && nowEncoreUnlocked,
            nextVenueUnlockedName: (!wasNextVenueUnlocked && nowNextVenueUnlocked) ? nextVenue?.name : nil,
            starsEarned: clampedStars,
            fansGained: fansGained
        )
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(encoded, forKey: activeStorageKey)
        }
    }
}
