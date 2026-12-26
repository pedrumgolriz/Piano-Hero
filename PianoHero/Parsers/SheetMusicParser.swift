import Foundation
import Compression

enum SheetMusicError: LocalizedError {
    case unsupportedFormat(String)
    case unreadableFile
    case invalidMIDI(String)
    case invalidMusicXML(String)
    case invalidMXL(String)
    case emptySong

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext): return "Unsupported file format: .\(ext). Drop a .mid, .midi, .musicxml, .xml, or .mxl file."
        case .unreadableFile: return "Could not read the selected file."
        case .invalidMIDI(let msg): return "Invalid MIDI file: \(msg)"
        case .invalidMusicXML(let msg): return "Invalid MusicXML file: \(msg)"
        case .invalidMXL(let msg): return "Invalid MXL archive: \(msg)"
        case .emptySong: return "No playable notes were found in this sheet music file."
        }
    }
}

enum SheetMusicParser {
    static func parse(url: URL) throws -> Song {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            throw SheetMusicError.unreadableFile
        }
        let ext = url.pathExtension.lowercased()
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")

        switch ext {
        case "mid", "midi":
            return try parseMIDI(data: data, fallbackTitle: fallbackTitle)
        case "musicxml", "xml":
            return try parseMusicXML(data: data, fallbackTitle: fallbackTitle)
        case "mxl":
            let xmlData = try extractMusicXMLFromMXL(data: data)
            return try parseMusicXML(data: xmlData, fallbackTitle: fallbackTitle)
        default:
            throw SheetMusicError.unsupportedFormat(ext)
        }
    }

    // MARK: - Standard MIDI File (SMF Type 0 & Type 1) Parser

    static func parseMIDI(data: Data, fallbackTitle: String) throws -> Song {
        let bytes = [UInt8](data)
        var pos = 0

        func readUInt16() throws -> UInt16 {
            guard pos + 2 <= bytes.count else { throw SheetMusicError.invalidMIDI("Unexpected EOF") }
            let val = (UInt16(bytes[pos]) << 8) | UInt16(bytes[pos + 1])
            pos += 2
            return val
        }

        func readUInt32() throws -> UInt32 {
            guard pos + 4 <= bytes.count else { throw SheetMusicError.invalidMIDI("Unexpected EOF") }
            let val = (UInt32(bytes[pos]) << 24)
                | (UInt32(bytes[pos + 1]) << 16)
                | (UInt32(bytes[pos + 2]) << 8)
                | UInt32(bytes[pos + 3])
            pos += 4
            return val
        }

        func readVLQ(limit: Int) throws -> Int {
            var value = 0
            for _ in 0..<4 {
                guard pos < limit else { throw SheetMusicError.invalidMIDI("VLQ out of bounds") }
                let b = bytes[pos]
                pos += 1
                value = (value << 7) | Int(b & 0x7F)
                if (b & 0x80) == 0 { return value }
            }
            return value
        }

        guard bytes.count >= 14,
              bytes[0] == 0x4D, bytes[1] == 0x54, bytes[2] == 0x68, bytes[3] == 0x64 else {
            throw SheetMusicError.invalidMIDI("Missing MThd header")
        }
        pos = 4
        let headerLen = Int(try readUInt32())
        guard headerLen >= 6 else { throw SheetMusicError.invalidMIDI("Invalid header length") }
        _ = try readUInt16() // format 0 or 1
        let trackCount = Int(try readUInt16())
        let division = Int(try readUInt16())
        pos = 8 + headerLen

        let ticksPerQuarter = Double(division & 0x7FFF)
        guard ticksPerQuarter > 0 else { throw SheetMusicError.invalidMIDI("Zero ticks per quarter") }

        struct TempoChange {
            let tick: Int
            let microsecondsPerQuarter: Double
        }
        struct RawNote {
            let track: Int
            let channel: Int
            let pitch: Int
            let startTick: Int
            let endTick: Int
            let velocity: Int
        }

        var tempoChanges: [TempoChange] = [TempoChange(tick: 0, microsecondsPerQuarter: 500_000.0)]
        var rawNotes: [RawNote] = []
        var trackTitle: String? = nil

        for trackIdx in 0..<trackCount {
            guard pos + 8 <= bytes.count else { break }
            guard bytes[pos] == 0x4D, bytes[pos + 1] == 0x54, bytes[pos + 2] == 0x72, bytes[pos + 3] == 0x6B else {
                break
            }
            pos += 4
            let trackLen = Int(try readUInt32())
            let trackEnd = min(bytes.count, pos + trackLen)

            var currentTick = 0
            var runningStatus: UInt8 = 0
            // key: (channel << 8) | pitch -> (startTick, velocity)
            var openNotes: [Int: [(startTick: Int, velocity: Int)]] = [:]

            while pos < trackEnd {
                let delta = try readVLQ(limit: trackEnd)
                currentTick += delta
                guard pos < trackEnd else { break }

                var status = bytes[pos]
                if (status & 0x80) != 0 {
                    pos += 1
                    if status < 0xF0 {
                        runningStatus = status
                    }
                } else {
                    status = runningStatus
                }

                if status == 0xFF {
                    // Meta event
                    guard pos < trackEnd else { break }
                    let metaType = bytes[pos]
                    pos += 1
                    let len = try readVLQ(limit: trackEnd)
                    let dataEnd = min(trackEnd, pos + len)
                    if metaType == 0x51 && len == 3 && pos + 3 <= trackEnd {
                        let uspq = Double((Int(bytes[pos]) << 16) | (Int(bytes[pos + 1]) << 8) | Int(bytes[pos + 2]))
                        if uspq > 0 {
                            tempoChanges.append(TempoChange(tick: currentTick, microsecondsPerQuarter: uspq))
                        }
                    } else if metaType == 0x03 && trackTitle == nil && len > 0 {
                        let nameData = Data(bytes[pos..<dataEnd])
                        if let name = String(data: nameData, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !name.isEmpty {
                            trackTitle = name
                        }
                    }
                    pos = dataEnd
                } else if status == 0xF0 || status == 0xF7 {
                    let len = try readVLQ(limit: trackEnd)
                    pos = min(trackEnd, pos + len)
                } else {
                    let cmd = status & 0xF0
                    let ch = Int(status & 0x0F)
                    switch cmd {
                    case 0x90:
                        guard pos + 2 <= trackEnd else { pos = trackEnd; break }
                        let pitch = Int(bytes[pos])
                        let vel = Int(bytes[pos + 1])
                        pos += 2
                        if ch == 9 { break } // Skip percussion channel
                        let key = (ch << 8) | pitch
                        if vel > 0 {
                            openNotes[key, default: []].append((currentTick, vel))
                        } else if var stack = openNotes[key], !stack.isEmpty {
                            let started = stack.removeFirst()
                            openNotes[key] = stack
                            rawNotes.append(RawNote(
                                track: trackIdx, channel: ch, pitch: pitch,
                                startTick: started.startTick,
                                endTick: max(started.startTick + 1, currentTick),
                                velocity: started.velocity
                            ))
                        }
                    case 0x80:
                        guard pos + 2 <= trackEnd else { pos = trackEnd; break }
                        let pitch = Int(bytes[pos])
                        pos += 2
                        if ch == 9 { break }
                        let key = (ch << 8) | pitch
                        if var stack = openNotes[key], !stack.isEmpty {
                            let started = stack.removeFirst()
                            openNotes[key] = stack
                            rawNotes.append(RawNote(
                                track: trackIdx, channel: ch, pitch: pitch,
                                startTick: started.startTick,
                                endTick: max(started.startTick + 1, currentTick),
                                velocity: started.velocity
                            ))
                        }
                    case 0xA0, 0xB0, 0xE0:
                        pos = min(trackEnd, pos + 2)
                    case 0xC0, 0xD0:
                        pos = min(trackEnd, pos + 1)
                    default:
                        pos = trackEnd
                    }
                }
            }
            pos = trackEnd
        }

        guard !rawNotes.isEmpty else { throw SheetMusicError.emptySong }

        // Sort by tick preserving event order, and collapse same-tick events keeping the LAST one
        // so any real tick-0 tempo meta-event (0xFF 0x51) replaces the default 120 BPM fallback.
        let indexedTempos = tempoChanges.enumerated().sorted {
            $0.element.tick == $1.element.tick ? $0.offset < $1.offset : $0.element.tick < $1.element.tick
        }
        var dedupedTempos: [TempoChange] = []
        for item in indexedTempos {
            if let last = dedupedTempos.last, last.tick == item.element.tick {
                dedupedTempos[dedupedTempos.count - 1] = item.element
            } else {
                dedupedTempos.append(item.element)
            }
        }
        let primaryUspq = dedupedTempos.first?.microsecondsPerQuarter ?? 500_000.0
        var segments: [(tick: Int, time: Double, uspq: Double)] = []
        var accTime = 0.0
        var prevTick = 0
        var prevUspq = primaryUspq
        segments.append((0, 0.0, prevUspq))
        for tc in dedupedTempos where tc.tick > prevTick {
            accTime += Double(tc.tick - prevTick) * (prevUspq / 1_000_000.0) / ticksPerQuarter
            segments.append((tc.tick, accTime, tc.microsecondsPerQuarter))
            prevTick = tc.tick
            prevUspq = tc.microsecondsPerQuarter
        }

        func tickToSeconds(_ tick: Int) -> Double {
            var seg = segments[0]
            for s in segments {
                if s.tick <= tick { seg = s } else { break }
            }
            return seg.time + Double(tick - seg.tick) * (seg.uspq / 1_000_000.0) / ticksPerQuarter
        }

        // Determine smart hand assignment (if 2 melodic tracks exist, higher avg pitch = Right Hand)
        let tracksWithNotes = Set(rawNotes.map(\.track))
        var trackHandMap: [Int: PianoHand] = [:]
        if tracksWithNotes.count == 2 {
            let sortedTracks = tracksWithNotes.sorted { a, b in
                let avgA = rawNotes.filter { $0.track == a }.map { Double($0.pitch) }.reduce(0, +)
                    / Double(max(1, rawNotes.filter { $0.track == a }.count))
                let avgB = rawNotes.filter { $0.track == b }.map { Double($0.pitch) }.reduce(0, +)
                    / Double(max(1, rawNotes.filter { $0.track == b }.count))
                return avgA < avgB
            }
            trackHandMap[sortedTracks[0]] = .left
            trackHandMap[sortedTracks[1]] = .right
        }

        let earliestTime = rawNotes.map { tickToSeconds($0.startTick) }.min() ?? 0.0
        let leadIn = 1.6

        let notes: [PianoNote] = rawNotes.map { rn in
            let start = tickToSeconds(rn.startTick) - earliestTime + leadIn
            let end = tickToSeconds(rn.endTick) - earliestTime + leadIn
            let hand = trackHandMap[rn.track] ?? (rn.pitch >= 60 ? .right : .left)
            return PianoNote(
                midiNote: rn.pitch,
                startTime: start,
                duration: max(0.10, end - start),
                velocity: rn.velocity,
                hand: hand
            )
        }.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }

        let primaryBpm = round(60_000_000.0 / primaryUspq)
        let difficulty: SongDifficulty = notes.count > 450 ? .expert : (notes.count > 220 ? .hard : (notes.count > 90 ? .medium : .easy))

        return Song(
            id: "imported-\(UUID().uuidString)",
            title: fallbackTitle.isEmpty ? (trackTitle ?? "Imported MIDI") : fallbackTitle,
            artist: "Imported MIDI",
            difficulty: difficulty,
            bpm: primaryBpm,
            notes: FingeringAssigner.assign(to: notes),
            isImported: true,
            accentHex: "00E5FF"
        )
    }

    // MARK: - MusicXML (.musicxml / .xml) Parser

    static func parseMusicXML(data: Data, fallbackTitle: String) throws -> Song {
        let delegate = MusicXMLParserDelegate()
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = delegate
        guard xmlParser.parse() else {
            throw SheetMusicError.invalidMusicXML(xmlParser.parserError?.localizedDescription ?? "Malformed XML")
        }
        guard !delegate.notes.isEmpty else {
            throw SheetMusicError.emptySong
        }

        let earliest = delegate.notes.map(\.startTime).min() ?? 0
        let leadIn = 1.6
        let mapped: [PianoNote] = delegate.notes.map { (n: PianoNote) -> PianoNote in
            PianoNote(
                midiNote: n.midiNote,
                startTime: n.startTime - earliest + leadIn,
                duration: n.duration,
                velocity: n.velocity,
                hand: n.hand
            )
        }
        let normalized = mapped.sorted { a, b in
            a.startTime == b.startTime ? a.midiNote < b.midiNote : a.startTime < b.startTime
        }

        let title = (delegate.title?.isEmpty == false ? delegate.title! : fallbackTitle)
        let difficulty: SongDifficulty = normalized.count > 450 ? .expert : (normalized.count > 220 ? .hard : (normalized.count > 90 ? .medium : .easy))

        return Song(
            id: "imported-\(UUID().uuidString)",
            title: title.isEmpty ? "Imported Sheet Music" : title,
            artist: delegate.composer ?? "Imported MusicXML",
            difficulty: difficulty,
            bpm: delegate.bpm,
            notes: FingeringAssigner.assign(to: normalized),
            isImported: true,
            accentHex: "FF3D9A"
        )
    }

    // MARK: - Pure-Swift .mxl (ZIP) Extractor using Apple Compression Framework

    static func extractMusicXMLFromMXL(data: Data) throws -> Data {
        let entries = try unzipEntries(data: data)
        guard !entries.isEmpty else {
            throw SheetMusicError.invalidMXL("Archive contains no files")
        }

        // 1. Check META-INF/container.xml for rootfile full-path
        if let containerData = entries["META-INF/container.xml"],
           let containerStr = String(data: containerData, encoding: .utf8) {
            if let range = containerStr.range(of: "full-path=\"", options: .caseInsensitive) {
                let rest = containerStr[range.upperBound...]
                if let endQuote = rest.firstIndex(of: "\"") {
                    let rootPath = String(rest[..<endQuote])
                    if let xmlData = entries[rootPath] {
                        return xmlData
                    }
                }
            }
        }

        // 2. Fallback: first .musicxml or .xml file outside META-INF
        for (name, fileData) in entries {
            let lower = name.lowercased()
            if !lower.hasPrefix("meta-inf/") && (lower.hasSuffix(".musicxml") || lower.hasSuffix(".xml")) {
                return fileData
            }
        }
        throw SheetMusicError.invalidMXL("No MusicXML file found inside .mxl archive")
    }

    private static func unzipEntries(data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        var result: [String: Data] = [:]
        var pos = 0

        func u16(_ offset: Int) -> Int {
            Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
        }
        func u32(_ offset: Int) -> Int {
            let b0 = Int(bytes[offset])
            let b1 = Int(bytes[offset + 1]) << 8
            let b2 = Int(bytes[offset + 2]) << 16
            let b3 = Int(bytes[offset + 3]) << 24
            return b0 | b1 | b2 | b3
        }

        // Walk local file headers (PK\x03\x04)
        while pos + 30 <= bytes.count {
            guard bytes[pos] == 0x50, bytes[pos + 1] == 0x4B else { break }
            if bytes[pos + 2] == 0x03 && bytes[pos + 3] == 0x04 {
                let method = u16(pos + 8)
                let compressedSize = u32(pos + 18)
                let uncompressedSize = u32(pos + 22)
                let nameLen = u16(pos + 26)
                let extraLen = u16(pos + 28)
                let nameStart = pos + 30
                let dataStart = nameStart + nameLen + extraLen
                guard dataStart <= bytes.count else { break }
                let name = String(bytes: bytes[nameStart..<(nameStart + nameLen)], encoding: .utf8) ?? ""
                let dataEnd = min(bytes.count, dataStart + compressedSize)

                if compressedSize > 0 && !name.hasSuffix("/") {
                    let slice = Data(bytes[dataStart..<dataEnd])
                    if method == 0 {
                        result[name] = slice
                    } else if method == 8 {
                        // Raw DEFLATE via Apple's Compression framework
                        let dstCap = max(uncompressedSize + 1024, compressedSize * 8, 65536)
                        var dst = [UInt8](repeating: 0, count: dstCap)
                        let decodedLen = slice.withUnsafeBytes { srcPtr -> Int in
                            guard let base = srcPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                            return compression_decode_buffer(&dst, dstCap, base, slice.count, nil, COMPRESSION_ZLIB)
                        }
                        if decodedLen > 0 {
                            result[name] = Data(dst[0..<decodedLen])
                        }
                    }
                }
                pos = dataEnd
            } else {
                break
            }
        }
        return result
    }
}

// MARK: - MusicXML XMLParser Delegate

private final class MusicXMLParserDelegate: NSObject, XMLParserDelegate {
    var title: String?
    var composer: String?
    var bpm: Double = 112.0
    var notes: [PianoNote] = []

    private var currentElement = ""
    private var currentText = ""
    private var divisions: Double = 1.0
    private var cursorSeconds: Double = 0.0
    private var lastNoteStartSeconds: Double = 0.0

    // Note parsing state
    private var inNote = false
    private var inBackup = false
    private var inForward = false
    private var isRest = false
    private var isChord = false
    private var step: String?
    private var alter: Int = 0
    private var octave: Int = 4
    private var durationDivs: Double = 0
    private var staff: Int = 1
    private var tieStart = false
    private var tieStop = false
    private var creatorType: String?

    // Tied notes map: (staff, midi) -> index in notes[]
    private var activeTies: [Int: Int] = [:]

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        currentText = ""

        switch elementName {
        case "part":
            cursorSeconds = 0.0
            lastNoteStartSeconds = 0.0
            activeTies.removeAll()
        case "note":
            inNote = true
            isRest = false
            isChord = false
            step = nil
            alter = 0
            octave = 4
            durationDivs = 0
            staff = 1
            tieStart = false
            tieStop = false
        case "rest":
            isRest = true
        case "chord":
            isChord = true
        case "backup":
            inBackup = true
            durationDivs = 0
        case "forward":
            inForward = true
            durationDivs = 0
        case "sound":
            if let tempoStr = attributeDict["tempo"], let val = Double(tempoStr), val > 20 && val < 320 {
                bpm = val
            }
        case "tie":
            if attributeDict["type"] == "start" { tieStart = true }
            if attributeDict["type"] == "stop" { tieStop = true }
        case "creator":
            creatorType = attributeDict["type"]
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        switch elementName {
        case "work-title", "movement-title":
            if title == nil && !trimmed.isEmpty { title = trimmed }
        case "creator":
            if creatorType == "composer" && !trimmed.isEmpty { composer = trimmed }
            creatorType = nil
        case "divisions":
            if let d = Double(trimmed), d > 0 { divisions = d }
        case "per-minute":
            if let val = Double(trimmed), val > 20 && val < 320 { bpm = val }
        case "step":
            step = trimmed.uppercased()
        case "alter":
            alter = Int(Double(trimmed) ?? 0)
        case "octave":
            octave = Int(trimmed) ?? 4
        case "duration":
            durationDivs = Double(trimmed) ?? 0
        case "staff":
            staff = Int(trimmed) ?? 1
        case "backup":
            let secs = (durationDivs / max(1.0, divisions)) * (60.0 / bpm)
            cursorSeconds = max(0, cursorSeconds - secs)
            inBackup = false
        case "forward":
            let secs = (durationDivs / max(1.0, divisions)) * (60.0 / bpm)
            cursorSeconds += secs
            inForward = false
        case "note":
            let durSec = (durationDivs / max(1.0, divisions)) * (60.0 / bpm)
            let noteStart = isChord ? lastNoteStartSeconds : cursorSeconds

            if !isRest, let s = step, let midi = pitchToMidi(step: s, alter: alter, octave: octave) {
                let hand: PianoHand = (staff >= 2) ? .left : (midi >= 60 ? .right : .left)
                let tieKey = (staff << 8) | midi

                if tieStop, let existingIdx = activeTies[tieKey] {
                    let prev = notes[existingIdx]
                    notes[existingIdx] = PianoNote(
                        id: prev.id,
                        midiNote: prev.midiNote,
                        startTime: prev.startTime,
                        duration: prev.duration + durSec,
                        velocity: prev.velocity,
                        hand: prev.hand
                    )
                    if !tieStart { activeTies.removeValue(forKey: tieKey) }
                } else {
                    let newNote = PianoNote(
                        midiNote: midi,
                        startTime: noteStart,
                        duration: max(0.10, durSec),
                        velocity: 92,
                        hand: hand
                    )
                    notes.append(newNote)
                    if tieStart {
                        activeTies[tieKey] = notes.count - 1
                    }
                }
            }

            if !isChord {
                lastNoteStartSeconds = cursorSeconds
                cursorSeconds += durSec
            }
            inNote = false
        default:
            break
        }
    }

    private func pitchToMidi(step: String, alter: Int, octave: Int) -> Int? {
        let base: Int
        switch step {
        case "C": base = 0
        case "D": base = 2
        case "E": base = 4
        case "F": base = 5
        case "G": base = 7
        case "A": base = 9
        case "B": base = 11
        default: return nil
        }
        return (octave + 1) * 12 + base + alter
    }
}
