import Foundation

struct CatalogSongEntry: Codable {
    let id: String
    let filename: String
    let title: String
    let composer: String
    let genre: String
    let difficulty: String
    let bpm: Double
    let durationSeconds: Double
    let noteCount: Int
    let supportsAMajorToggle: Bool
    let featured: Bool
    let accentHex: String
}

/// Instant-loading 120-song built-in library backed by bundled full-length MIDI files in Resources/Songs.
/// Metadata loads in <2ms from catalog.json; individual MIDI files are parsed lazily on demand and cached.
enum BuiltInSongs {
    static let furEliseId = "builtin-fur-elise"
    static let waltzCSharpId = "builtin-chopin-waltz-csharp"
    static let hungarianRhapsodyId = "builtin-hungarian-rhapsody-2"

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var parsedNotesCache: [String: (notes: [PianoNote], bpm: Double)] = [:]

    /// All bundled songs (metadata ready immediately, notes lazy-loaded on play/practice)
    static let all: [Song] = loadCatalog()

    private static func loadCatalog() -> [Song] {
        guard let url = catalogURL(),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([CatalogSongEntry].self, from: data),
              !entries.isEmpty else {
            return fallbackSongs()
        }

        return entries.map { e in
            let diff = SongDifficulty(rawValue: e.difficulty.uppercased()) ?? .medium
            return Song(
                id: e.id,
                title: e.title,
                artist: e.composer,
                difficulty: diff,
                bpm: e.bpm,
                notes: [],
                isImported: false,
                accentHex: e.accentHex,
                genre: e.genre,
                featured: e.featured,
                supportsAMajorToggle: e.supportsAMajorToggle,
                bundleFilename: e.filename,
                metadataDuration: e.durationSeconds,
                metadataNoteCount: e.noteCount
            )
        }
    }

    private static func catalogURL() -> URL? {
        if let u = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "Songs") {
            return u
        }
        return Bundle.main.url(forResource: "catalog", withExtension: "json")
    }

    private static func midiURL(for filename: String) -> URL? {
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        if let u = Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Songs") {
            return u
        }
        return Bundle.main.url(forResource: base, withExtension: ext)
    }

    /// Resolves full playable notes for any song (lazy-parsing & caching bundled MIDI files on demand).
    static func resolveSong(_ song: Song, furEliseInAMajor: Bool = false) -> Song {
        if song.id == furEliseId {
            return furElise(inAMajor: furEliseInAMajor)
        }
        guard song.notes.isEmpty, let filename = song.bundleFilename else {
            return song
        }
        if let loaded = loadMIDINotes(id: song.id, filename: filename, fallbackTitle: song.title) {
            return Song(
                id: song.id,
                title: song.title,
                artist: song.artist,
                difficulty: song.difficulty,
                bpm: loaded.bpm > 0 ? loaded.bpm : song.bpm,
                notes: loaded.notes,
                isImported: song.isImported,
                accentHex: song.accentHex,
                genre: song.genre,
                featured: song.featured,
                supportsAMajorToggle: song.supportsAMajorToggle,
                bundleFilename: song.bundleFilename,
                metadataDuration: song.metadataDuration,
                metadataNoteCount: loaded.notes.count
            )
        }
        return song
    }

    private static func loadMIDINotes(id: String, filename: String, fallbackTitle: String) -> (notes: [PianoNote], bpm: Double)? {
        cacheLock.lock()
        if let cached = parsedNotesCache[id] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        guard let url = midiURL(for: filename),
              let data = try? Data(contentsOf: url),
              let parsed = try? SheetMusicParser.parseMIDI(data: data, fallbackTitle: fallbackTitle),
              !parsed.notes.isEmpty else {
            return nil
        }

        let result = (notes: FingeringAssigner.assign(to: parsed.notes), bpm: parsed.bpm)
        cacheLock.lock()
        parsedNotesCache[id] = result
        cacheLock.unlock()
        return result
    }

    /// Returns full-length Für Elise in either original A Minor or bright A Major!
    static func furElise(inAMajor: Bool) -> Song {
        let baseMeta = all.first(where: { $0.id == furEliseId }) ?? fallbackFurElise()
        let base: Song
        if let filename = baseMeta.bundleFilename,
           let loaded = loadMIDINotes(id: furEliseId, filename: filename, fallbackTitle: "Für Elise") {
            base = Song(
                id: furEliseId,
                title: "Für Elise",
                artist: baseMeta.artist,
                difficulty: baseMeta.difficulty,
                bpm: loaded.bpm > 0 ? loaded.bpm : baseMeta.bpm,
                notes: loaded.notes,
                isImported: false,
                accentHex: baseMeta.accentHex,
                genre: baseMeta.genre,
                featured: true,
                supportsAMajorToggle: true,
                bundleFilename: filename,
                metadataDuration: baseMeta.metadataDuration,
                metadataNoteCount: loaded.notes.count
            )
        } else {
            base = fallbackFurElise()
        }
        guard inAMajor else { return base }
        return convertFurEliseToAMajor(base)
    }

    /// Metadata-only display helper for SongLibraryView cards (avoids parsing MIDI while scrolling)
    static func furEliseDisplayCard(inAMajor: Bool, base: Song) -> Song {
        guard inAMajor else { return base }
        return Song(
            id: base.id,
            title: "Für Elise (A Major)",
            artist: base.artist,
            difficulty: base.difficulty,
            bpm: base.bpm,
            notes: base.notes,
            isImported: false,
            accentHex: "FFD54F",
            genre: base.genre,
            featured: base.featured,
            supportsAMajorToggle: true,
            bundleFilename: base.bundleFilename,
            metadataDuration: base.metadataDuration,
            metadataNoteCount: base.metadataNoteCount
        )
    }

    /// Converts Für Elise from A Minor (natural/harmonic) into bright, musical A Major:
    /// C -> C#, F -> F#, G -> G# (keeping chromatic neighbor D#->E intact for the iconic motif!)
    static func convertFurEliseToAMajor(_ song: Song) -> Song {
        let converted = song.notes.map { note -> PianoNote in
            let pc = ((note.midiNote % 12) + 12) % 12
            let shifted: Int
            switch pc {
            case 0: shifted = note.midiNote + 1   // C -> C#
            case 5: shifted = note.midiNote + 1   // F -> F#
            case 7: shifted = note.midiNote + 1   // G -> G#
            default: shifted = note.midiNote
            }
            return PianoNote(
                midiNote: shifted,
                startTime: note.startTime,
                duration: note.duration,
                velocity: note.velocity,
                hand: note.hand,
                finger: note.finger
            )
        }
        return Song(
            id: song.id,
            title: "Für Elise (A Major)",
            artist: song.artist,
            difficulty: song.difficulty,
            bpm: song.bpm,
            notes: converted,
            isImported: false,
            accentHex: "FFD54F",
            genre: song.genre,
            featured: song.featured,
            supportsAMajorToggle: true,
            bundleFilename: song.bundleFilename,
            metadataDuration: song.metadataDuration,
            metadataNoteCount: converted.count
        )
    }

    static func waltzInCSharpMinor() -> Song {
        if let s = all.first(where: { $0.id == waltzCSharpId }) {
            return resolveSong(s)
        }
        return furElise(inAMajor: false)
    }

    static func hungarianRhapsodyNo2() -> Song {
        if let s = all.first(where: { $0.id == hungarianRhapsodyId }) {
            return resolveSong(s)
        }
        return furElise(inAMajor: false)
    }

    private static func fallbackFurElise() -> Song {
        let notes: [PianoNote] = [
            PianoNote(midiNote: 76, startTime: 1.6, duration: 0.25, hand: .right),
            PianoNote(midiNote: 75, startTime: 1.85, duration: 0.25, hand: .right),
            PianoNote(midiNote: 76, startTime: 2.1, duration: 0.25, hand: .right),
            PianoNote(midiNote: 75, startTime: 2.35, duration: 0.25, hand: .right),
            PianoNote(midiNote: 76, startTime: 2.6, duration: 0.25, hand: .right),
            PianoNote(midiNote: 71, startTime: 2.85, duration: 0.25, hand: .right),
            PianoNote(midiNote: 74, startTime: 3.1, duration: 0.25, hand: .right),
            PianoNote(midiNote: 72, startTime: 3.35, duration: 0.25, hand: .right),
            PianoNote(midiNote: 69, startTime: 3.6, duration: 0.6, hand: .right),
        ]
        return Song(
            id: furEliseId,
            title: "Für Elise",
            artist: "Ludwig van Beethoven",
            difficulty: .medium,
            bpm: 120,
            notes: notes,
            isImported: false,
            accentHex: "FF2E88",
            genre: "Classical",
            featured: true,
            supportsAMajorToggle: true
        )
    }

    private static func fallbackSongs() -> [Song] {
        [fallbackFurElise()]
    }
}
