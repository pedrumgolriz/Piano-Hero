import Foundation

/// One built-in keyboard tone: category, name, and the keyboard's own bank MSB / LSB + program.
struct PianoTone: Identifiable, Hashable, Codable, Sendable {
    let category: String
    let name: String
    let bankMSB: UInt8
    let bankLSB: UInt8
    let program: UInt8

    /// Stable address key ("msb:lsb:program"), used for persistence and matching.
    var addressKey: String { "\(bankMSB):\(bankLSB):\(program)" }
    var id: String { addressKey }

    /// Display name with non-breaking spaces normalized.
    var displayName: String {
        name.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

/// Tone tables for The ONE keyboards, loaded from the bundled `tones.json`
/// (from vhorvath2010/open-one-piano, MIT License).
enum PianoToneCatalog {
    /// Tone list codes, in the order offered to the user.
    static let tables: [String] = ["TOC", "TOK", "TON", "TOP", "TOP3", "TOPP"]
    static let defaultTable = "TOC"

    static func tableDescription(_ table: String) -> String {
        switch table {
        case "TOC": return "The ONE Piano COLOR"
        case "TOK": return "TOK tone list"
        case "TON": return "TON tone list"
        case "TOP": return "TOP tone list"
        case "TOP3": return "TOP3 tone list"
        case "TOPP": return "TOPP tone list"
        default: return table
        }
    }

    private static let loaded: [String: [PianoTone]] = load()

    private static func load() -> [String: [PianoTone]] {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "tones", withExtension: "json"),
            Bundle.main.url(forResource: "tones", withExtension: "json", subdirectory: "Resources")
        ]
        for case let url? in candidates {
            guard let data = try? Data(contentsOf: url),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [String: [[Any]]] else { continue }
            var out: [String: [PianoTone]] = [:]
            for (table, rows) in raw {
                out[table] = rows.compactMap { row in
                    guard row.count >= 5,
                          let category = row[0] as? String,
                          let name = row[1] as? String,
                          let msb = row[2] as? Int,
                          let lsb = row[3] as? Int,
                          let prog = row[4] as? Int else { return nil }
                    return PianoTone(
                        category: category,
                        name: name,
                        bankMSB: UInt8(clamping: msb),
                        bankLSB: UInt8(clamping: lsb),
                        program: UInt8(clamping: prog)
                    )
                }
            }
            if !out.isEmpty { return out }
        }
        // Fallback if the resource is missing: the power-on grand piano.
        return [defaultTable: [PianoTone(category: "Piano", name: "Acoustic Grand Piano", bankMSB: 16, bankLSB: 0, program: 0)]]
    }

    static func tones(for table: String) -> [PianoTone] {
        loaded[table] ?? loaded[defaultTable] ?? []
    }

    static func categories(for table: String) -> [String] {
        var seen: [String] = []
        for t in tones(for: table) where !seen.contains(t.category) { seen.append(t.category) }
        return seen
    }

    static func tone(msb: UInt8, lsb: UInt8, program: UInt8, in table: String) -> PianoTone? {
        tones(for: table).first { $0.bankMSB == msb && $0.bankLSB == lsb && $0.program == program }
    }

    /// Looks up a tone by (normalized) name in a table.
    static func tone(named name: String, in table: String = defaultTable) -> PianoTone? {
        let target = normalize(name)
        return tones(for: table).first { normalize($0.displayName) == target }
    }

    static func normalize(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .lowercased()
    }

    static var acousticGrand: PianoTone {
        tone(named: "Acoustic Grand Piano") ?? tones(for: defaultTable).first
            ?? PianoTone(category: "Piano", name: "Acoustic Grand Piano", bankMSB: 16, bankLSB: 0, program: 0)
    }

    /// Best guess at which tone list a keyboard uses, from the tone it's currently playing.
    /// Keeps `current` when it fits, so a GM tone shared by several lists doesn't flip it.
    static func detectTable(current: String, msb: UInt8, lsb: UInt8, program: UInt8) -> String? {
        if tone(msb: msb, lsb: lsb, program: program, in: current) != nil { return nil }
        return tables.first { tone(msb: msb, lsb: lsb, program: program, in: $0) != nil }
    }
}

// MARK: - Automatic per-song sound matching

enum PianoSongToneMatcher {
    private struct Rule {
        let keywords: [String]
        let tone: String
    }

    /// Ordered: first rule whose keyword appears in "id title composer genre" wins.
    /// Every tone name here is a real entry in the TOC (The ONE Piano COLOR) table.
    private static let rules: [Rule] = [
        // Ragtime
        Rule(keywords: ["joplin", "entertainer", "maple leaf", "cakewalk", "ragtime"], tone: "Honky-Tonk Piano"),
        // Organ showpieces
        Rule(keywords: ["toccata and fugue", "toccata-fugue", "organ"], tone: "Church Organ"),
        // Baroque strings / harpsichord
        Rule(keywords: ["air on the g string"], tone: "Strings Ensemble"),
        Rule(keywords: ["vivaldi", "four seasons"], tone: "Strings Ensemble"),
        Rule(keywords: ["bach", "pachelbel", "handel", "scarlatti", "canon in d", "harpsichord"], tone: "Harpsichord"),
        // Traditional / lullaby
        Rule(keywords: ["twinkle"], tone: "Music Box"),
        // Bright classical showpieces
        Rule(keywords: ["alla turca", "bumblebee", "la campanella"], tone: "Bright Piano"),
        // Warm / lyrical classical
        Rule(keywords: ["nocturne", "clair de lune", "gymnop", "gnossienne", "träumerei", "traumerei", "arabesque", "moonlight", "liebestraum"], tone: "Grand Piano / W"),
        // Orchestral overtures & waltzes
        Rule(keywords: ["1812", "william tell", "blue danube", "waltz of the flowers", "sugar plum", "eine kleine"], tone: "Strings Ensemble")
    ]

    /// Recommended TOC tone name for a song.
    static func recommendedToneName(for song: Song) -> String {
        let hay = "\(song.id) \(song.title) \(song.artist) \(song.genre)"
            .folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
        let hayRaw = "\(song.id) \(song.title) \(song.artist) \(song.genre)".lowercased()
        for rule in rules {
            for k in rule.keywords {
                let kk = k.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US")).lowercased()
                if hay.contains(kk) || hayRaw.contains(k.lowercased()) { return rule.tone }
            }
        }
        switch song.genre {
        case "Ragtime & Jazz": return "Honky-Tonk Piano"
        default: return "Acoustic Grand Piano"
        }
    }

    /// Recommended tone resolved inside the given table (falls back to the same GM program, then grand piano).
    static func recommendedTone(for song: Song, table: String) -> PianoTone {
        let name = recommendedToneName(for: song)
        if let t = PianoToneCatalog.tone(named: name, in: table) { return t }
        if let toc = PianoToneCatalog.tone(named: name, in: PianoToneCatalog.defaultTable),
           let sameProgram = PianoToneCatalog.tones(for: table).first(where: { $0.program == toc.program && $0.bankMSB == 0 && $0.bankLSB == 0 }) {
            return sameProgram
        }
        return PianoToneCatalog.tone(named: "Acoustic Grand Piano", in: table)
            ?? PianoToneCatalog.tones(for: table).first
            ?? PianoToneCatalog.acousticGrand
    }
}
