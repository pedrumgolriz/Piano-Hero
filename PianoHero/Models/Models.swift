import Foundation
import SwiftUI

// MARK: - Core Musical Types

enum PianoHand: String, Codable, CaseIterable, Identifiable {
    case right = "Right"
    case left = "Left"
    var id: String { rawValue }

    /// Consistent hand-guide badge color: Electric Cyan for Right Hand, Warm Amber for Left Hand
    var guideColor: Color {
        switch self {
        case .right: return Color(red: 0.16, green: 0.88, blue: 1.00)
        case .left:  return Color(red: 1.00, green: 0.60, blue: 0.12)
        }
    }

    var shortTag: String {
        self == .right ? "R" : "L"
    }
}

enum DisplayStyle: String, Codable, CaseIterable, Identifiable {
    case hero = "Highway"
    case sheet = "Sheet"
    var id: String { rawValue }
}

enum HandFilter: String, Codable, CaseIterable, Identifiable {
    case both = "Both"
    case right = "RH"
    case left = "LH"
    var id: String { rawValue }
}

enum GameMode: String, Codable, CaseIterable, Identifiable {
    case listen = "Listen"
    case practice = "Practice"
    case play = "Play"
    var id: String { rawValue }
}

enum SongDifficulty: String, Codable, CaseIterable {
    case easy = "EASY"
    case medium = "MEDIUM"
    case hard = "HARD"
    case expert = "EXPERT"

    var color: Color {
        switch self {
        case .easy: return Color(red: 0.16, green: 0.90, blue: 0.45)
        case .medium: return Color(red: 1.00, green: 0.78, blue: 0.16)
        case .hard: return Color(red: 1.00, green: 0.36, blue: 0.22)
        case .expert: return Color(red: 0.96, green: 0.20, blue: 0.72)
        }
    }
}

struct PianoNote: Identifiable, Hashable, Codable {
    let id: UUID
    let midiNote: Int          // 36 (C2) ... 96 (C7) on 61-key keyboard
    let startTime: Double      // seconds
    let duration: Double       // seconds
    let velocity: Int          // 1...127
    let hand: PianoHand
    let finger: Int?

    init(
        id: UUID = UUID(),
        midiNote: Int,
        startTime: Double,
        duration: Double,
        velocity: Int = 96,
        hand: PianoHand? = nil,
        finger: Int? = nil
    ) {
        self.id = id
        self.midiNote = midiNote
        self.startTime = startTime
        self.duration = max(0.08, duration)
        self.velocity = max(1, min(127, velocity))
        self.hand = hand ?? (midiNote >= 60 ? .right : .left)
        self.finger = finger
    }

    var endTime: Double { startTime + duration }

    /// Clamped to the 61-key C2–C7 range by octave-folding if needed
    var playableMidiNote: Int {
        var n = midiNote
        while n < PianoGeometry.minMidi { n += 12 }
        while n > PianoGeometry.maxMidi { n -= 12 }
        return n
    }

    var noteName: String {
        PianoGeometry.noteName(for: playableMidiNote)
    }
}

struct Song: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let artist: String
    let difficulty: SongDifficulty
    let bpm: Double
    let notes: [PianoNote]
    let isImported: Bool
    let accentHex: String
    let genre: String
    let featured: Bool
    let supportsAMajorToggle: Bool
    let bundleFilename: String?
    let metadataDuration: Double?
    let metadataNoteCount: Int?

    init(
        id: String,
        title: String,
        artist: String,
        difficulty: SongDifficulty,
        bpm: Double,
        notes: [PianoNote],
        isImported: Bool,
        accentHex: String,
        genre: String? = nil,
        featured: Bool = false,
        supportsAMajorToggle: Bool = false,
        bundleFilename: String? = nil,
        metadataDuration: Double? = nil,
        metadataNoteCount: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.difficulty = difficulty
        self.bpm = bpm
        self.notes = notes
        self.isImported = isImported
        self.accentHex = accentHex
        self.genre = genre ?? (isImported ? "Imported" : "Classical")
        self.featured = featured
        self.supportsAMajorToggle = supportsAMajorToggle
        self.bundleFilename = bundleFilename
        self.metadataDuration = metadataDuration
        self.metadataNoteCount = metadataNoteCount
    }

    var duration: Double {
        if let maxEnd = notes.map(\.endTime).max(), maxEnd > 0 {
            return maxEnd + 1.8
        }
        return (metadataDuration ?? 0) + 1.8
    }

    var displayNoteCount: Int {
        notes.isEmpty ? (metadataNoteCount ?? 0) : notes.count
    }

    var formattedDuration: String {
        let secs = max(1, Int((metadataDuration ?? max(0, duration - 1.8)).rounded()))
        let m = secs / 60
        let s = secs % 60
        return String(format: "%d:%02d", m, s)
    }

    var accentColor: Color {
        Color(hex: accentHex)
    }
}

// MARK: - Scoring & Judgement

enum HitJudgement: String, Codable {
    case perfect = "PERFECT!"
    case great = "GREAT!"
    case good = "GOOD"
    case miss = "MISS"

    var basePoints: Int {
        switch self {
        case .perfect: return 100
        case .great: return 75
        case .good: return 50
        case .miss: return 0
        }
    }

    var color: Color {
        switch self {
        case .perfect: return Color(red: 0.15, green: 0.96, blue: 1.00)
        case .great: return Color(red: 0.25, green: 0.95, blue: 0.45)
        case .good: return Color(red: 1.00, green: 0.80, blue: 0.15)
        case .miss: return Color(red: 1.00, green: 0.22, blue: 0.30)
        }
    }
}

enum NotePlayState: Equatable {
    case upcoming
    case waiting
    case hit(HitJudgement)
    case missed
}

struct FloatingJudgement: Identifiable {
    let id = UUID()
    let judgement: HitJudgement
    let timingHint: String?   // "EARLY", "LATE", nil
    let createdAt: Double
    let points: Int
}

struct HitParticle: Identifiable {
    let id = UUID()
    var x: Double          // normalized 0...1 along strike line
    var y: Double          // normalized offset above strike line
    var vx: Double
    var vy: Double
    var size: Double
    var color: Color
    var bornAt: Double
    var lifetime: Double
}

struct ShockwaveRing: Identifiable {
    let id = UUID()
    let x: Double          // normalized 0...1
    let color: Color
    let bornAt: Double
    let duration: Double
}

struct SongHighScore: Codable, Equatable {
    var bestScore: Int
    var bestAccuracy: Double
    var bestStars: Int
    var bestGrade: String
    var maxStreak: Int
}

enum HighScoreStore {
    private static let key = "PianoHero.HighScores.v1"

    static func loadAll() -> [String: SongHighScore] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: SongHighScore].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func save(songId: String, score: SongHighScore) {
        var all = loadAll()
        if let existing = all[songId] {
            let merged = SongHighScore(
                bestScore: max(existing.bestScore, score.bestScore),
                bestAccuracy: max(existing.bestAccuracy, score.bestAccuracy),
                bestStars: max(existing.bestStars, score.bestStars),
                bestGrade: score.bestScore >= existing.bestScore ? score.bestGrade : existing.bestGrade,
                maxStreak: max(existing.maxStreak, score.maxStreak)
            )
            all[songId] = merged
        } else {
            all[songId] = score
        }
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Last Played Persistence

/// Remembers when each song was last started (Play, Practice, or Listen), persisted in UserDefaults.
enum LastPlayedStore {
    static let key = "PianoHero.LastPlayedDates"

    static func loadAll() -> [String: Date] {
        guard let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] else { return [:] }
        return raw.mapValues { Date(timeIntervalSince1970: $0) }
    }

    static func record(songId: String, at date: Date = Date()) {
        var raw = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        raw[songId] = date.timeIntervalSince1970
        UserDefaults.standard.set(raw, forKey: key)
    }

    /// Human-friendly "last played" label, e.g. "Just now", "5m ago", "Today", "Never played".
    static func label(for date: Date?, now: Date = Date()) -> String {
        guard let date else { return "Never played" }
        let secs = max(0, now.timeIntervalSince(date))
        if secs < 60 { return "Just now" }
        if secs < 3600 { return "\(Int(secs / 60))m ago" }
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        if secs < 7 * 86400 { return "\(Int(secs / 86400))d ago" }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }
}

/// Sort options for the Arcade-style Select Song setlist.
enum LibrarySort: String, CaseIterable, Identifiable, Codable {
    case lastPlayed = "last-played"
    case featured = "featured"
    case title = "title"
    case artist = "artist"
    case difficulty = "difficulty"
    case duration = "duration"
    case highScore = "high-score"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastPlayed: return "LAST PLAYED"
        case .featured: return "FEATURED"
        case .title: return "TITLE (A–Z)"
        case .artist: return "ARTIST / COMPOSER"
        case .difficulty: return "DIFFICULTY"
        case .duration: return "DURATION"
        case .highScore: return "HIGH SCORE"
        }
    }

    var next: LibrarySort {
        let all = LibrarySort.allCases
        let i = all.firstIndex(of: self) ?? 0
        return all[(i + 1) % all.count]
    }
}

extension SongDifficulty {
    /// Easy = 0 ... Expert = 3
    var rank: Int {
        switch self {
        case .easy: return 0
        case .medium: return 1
        case .hard: return 2
        case .expert: return 3
        }
    }

    /// Arcade-style 5-segment difficulty meter fill.
    var meterSegments: Int {
        switch self {
        case .easy: return 2
        case .medium: return 3
        case .hard: return 4
        case .expert: return 5
        }
    }
}

// MARK: - Key Lights Protocol (The ONE + Standard MIDI LEDs)

enum KeyLightProtocol: String, CaseIterable, Identifiable, Codable {
    case theOne = "the-one"
    case noteOnCh1 = "note-ch1"
    case noteOnCh16 = "note-ch16"
    case velocity1Guide = "vel1-guide"
    case splitHandsCh12 = "split-ch1-2"
    case channel4 = "note-ch4"
    case off = "off"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .theOne: return "The ONE (Poly Aftertouch Ch 3)"
        case .noteOnCh1: return "BLE MIDI Note On (Ch 1)"
        case .noteOnCh16: return "Note On (Ch 16)"
        case .velocity1Guide: return "Velocity 1 Guide (Ch 1)"
        case .splitHandsCh12: return "Split Hands (Ch 1 RH / Ch 2 LH)"
        case .channel4: return "Channel 4 (LH Ch 3 / RH Ch 4)"
        case .off: return "Off"
        }
    }

    var shortDescription: String {
        switch self {
        case .theOne: return "Default The ONE Piano COLOR keylight protocol (0xA2, exact MIDI pitch + offset, vel)."
        case .noteOnCh1: return "Standard MIDI Note On / Off on Channel 1 (0x90 / 0x80)."
        case .noteOnCh16: return "MIDI Note On / Off on Channel 16 (0x9F / 0x8F)."
        case .velocity1Guide: return "Silent guide-light Note On with velocity 1 on Channel 1."
        case .splitHandsCh12: return "Right hand on Channel 1, Left hand on Channel 2."
        case .channel4: return "Left hand on Channel 3, Right hand on Channel 4."
        case .off: return "Do not send key-light LED messages."
        }
    }
}

// MARK: - 61-Key Piano Geometry (C2 = 36 ... C7 = 96)

enum PianoGeometry {
    static let minMidi = 36  // C2
    static let maxMidi = 96  // C7
    static let totalWhiteKeys = 36

    private static let blackPitchClasses: Set<Int> = [1, 3, 6, 8, 10]
    private static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    static func isBlackKey(_ midi: Int) -> Bool {
        blackPitchClasses.contains(((midi % 12) + 12) % 12)
    }

    static func noteName(for midi: Int) -> String {
        let pc = ((midi % 12) + 12) % 12
        let octave = (midi / 12) - 1
        return "\(noteNames[pc])\(octave)"
    }

    /// Precomputed normalized [0...1] horizontal layout for every key from C2 (36) to C7 (96)
    struct KeyLayout {
        let midi: Int
        let isBlack: Bool
        let minX: Double
        let width: Double
        var centerX: Double { minX + width * 0.5 }
    }

    static let layouts: [Int: KeyLayout] = {
        var map: [Int: KeyLayout] = [:]
        let whiteW = 1.0 / Double(totalWhiteKeys)
        let blackW = whiteW * 0.62
        var whiteIndex = 0
        for midi in minMidi...maxMidi {
            if !isBlackKey(midi) {
                let x = Double(whiteIndex) * whiteW
                map[midi] = KeyLayout(midi: midi, isBlack: false, minX: x, width: whiteW)
                whiteIndex += 1
            } else {
                // Place black key straddling the boundary between previous white key and next white key
                let boundaryX = Double(whiteIndex) * whiteW
                let pc = midi % 12
                // Authentic subtle piano offset for black keys
                let offset: Double
                switch pc {
                case 1, 6: offset = -blackW * 0.56
                case 3, 10: offset = -blackW * 0.44
                default: offset = -blackW * 0.50
                }
                map[midi] = KeyLayout(midi: midi, isBlack: true, minX: boundaryX + offset, width: blackW)
            }
        }
        return map
    }()

    static let orderedWhiteKeys: [KeyLayout] = (minMidi...maxMidi)
        .compactMap { layouts[$0] }
        .filter { !$0.isBlack }

    static let orderedBlackKeys: [KeyLayout] = (minMidi...maxMidi)
        .compactMap { layouts[$0] }
        .filter { $0.isBlack }

    static func layout(for midi: Int) -> KeyLayout {
        let clamped = max(minMidi, min(maxMidi, midi))
        return layouts[clamped] ?? KeyLayout(midi: 60, isBlack: false, minX: 0.5, width: 1.0 / 36.0)
    }

    /// Vibrant Arcade 5-color palette mapped by octave / hand zone so notes pop unmistakably
    static func noteColor(for midi: Int, hand: PianoHand, stageBoost: Bool = false) -> Color {
        if stageBoost {
            return Color(red: 0.18, green: 0.94, blue: 1.00)
        }
        // Classic Arcade neon energy palette:
        // Octave 2 (C2-B2): Hot Violet / Purple
        // Octave 3 (C3-B3): Electric Blue / Cyan
        // Octave 4 (C4-B4): Emerald Green / Gold
        // Octave 5 (C5-B5): Fiery Orange / Amber
        // Octave 6+ (C6-C7): Hot Magenta / Crimson
        if hand == .left {
            switch midi {
            case ..<48: return Color(red: 0.68, green: 0.30, blue: 1.00) // Neon Violet
            case 48..<60: return Color(red: 0.12, green: 0.72, blue: 1.00) // Electric Sky Blue
            default: return Color(red: 0.24, green: 0.88, blue: 0.95) // Bright Cyan
            }
        } else {
            switch midi {
            case ..<60: return Color(red: 0.18, green: 0.92, blue: 0.48) // Arcade Green
            case 60..<67: return Color(red: 0.20, green: 0.95, blue: 0.42) // Neon Emerald
            case 67..<74: return Color(red: 1.00, green: 0.82, blue: 0.12) // Arcade Gold
            case 74..<81: return Color(red: 1.00, green: 0.42, blue: 0.12) // Arcade Orange
            default: return Color(red: 1.00, green: 0.18, blue: 0.56) // Hot Magenta
            }
        }
    }
}

// MARK: - Color Hex Helper

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
