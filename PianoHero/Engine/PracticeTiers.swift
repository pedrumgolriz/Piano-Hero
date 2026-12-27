import Foundation
import SwiftUI

// MARK: - Practice Mode Difficulty Tiers

/// Practice Mode tiers. Play Mode always uses the full song with every note.
enum PracticeDifficulty: String, CaseIterable, Identifiable, Codable {
    case easy = "Easy"
    case medium = "Medium"
    case hard = "Hard"

    var id: String { rawValue }

    var shortLabel: String { rawValue.uppercased() }

    var handsLabel: String {
        switch self {
        case .easy: return "Right Hand"
        case .medium: return "2 Hands"
        case .hard: return "Full Both Hands"
        }
    }

    /// Emerald / Gold / Hot Orange, Arcade difficulty colors.
    var color: Color {
        switch self {
        case .easy: return Color(red: 0.16, green: 0.90, blue: 0.45)
        case .medium: return Color(red: 1.00, green: 0.78, blue: 0.16)
        case .hard: return Color(red: 1.00, green: 0.40, blue: 0.16)
        }
    }

    /// Excerpt window (seconds): Easy 30–60s (target 45), Medium/Hard 60–90s (target 75).
    var window: (min: Double, target: Double, max: Double) {
        switch self {
        case .easy: return (30, 45, 60)
        case .medium, .hard: return (60, 75, 90)
        }
    }
}

/// The notes + timing of the passage currently being practiced.
struct PracticePassage {
    var notes: [PianoNote]
    /// Excerpt bounds in the ORIGINAL song timeline (seconds).
    var sourceStart: Double
    var sourceEnd: Double
    /// True when the excerpt starts at the very beginning of the song.
    var startsAtSongBeginning: Bool
    /// True when the whole song is used (Full toggle, or the song is short).
    var isWholeSong: Bool
    /// Playback time at which the passage ends.
    var playbackEnd: Double
    /// Playback time to restart from when looping.
    var playbackStart: Double

    var length: Double { max(0, sourceEnd - sourceStart) }
}

enum PracticeTierBuilder {
    static let chordWindow = 0.040
    static let leadIn = 1.6

    // MARK: Public entry point

    static func passage(for song: Song, tier: PracticeDifficulty, fullSong: Bool, handFilter: HandFilter) -> PracticePassage {
        let all = song.notes.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
        guard let songFirst = all.first?.startTime, let songLast = all.map(\.endTime).max() else {
            return PracticePassage(notes: [], sourceStart: 0, sourceEnd: 0, startsAtSongBeginning: true, isWholeSong: true, playbackEnd: 0, playbackStart: 0)
        }

        var tierNotes = simplify(all, tier: tier, handFilter: handFilter)
        if tierNotes.isEmpty { tierNotes = simplify(all, tier: tier, handFilter: .both) }

        let span = songLast - songFirst
        let w = tier.window
        let wholeSong = fullSong || span <= w.max

        var srcStart = songFirst
        var srcEnd = songLast
        var startsAtBeginning = true

        if !wholeSong {
            let win = findRecognizableWindow(allNotes: all, tierNotes: tierNotes, songFirst: songFirst, songLast: songLast, tier: tier)
            srcStart = win.start
            srcEnd = win.end
            startsAtBeginning = win.start <= songFirst + 0.05
        }

        var selected = tierNotes.filter { $0.startTime >= srcStart - 0.02 && $0.startTime < srcEnd - 0.001 }
        if selected.isEmpty {
            selected = tierNotes
            srcStart = songFirst
            srcEnd = songLast
            startsAtBeginning = true
        }

        // Trim leading dead air inside the passage (e.g. a bass-only intro when practicing the right-hand melody).
        let firstSel = selected.map(\.startTime).min() ?? srcStart
        var shift = 0.0
        if !startsAtBeginning {
            shift = firstSel - leadIn
        } else if firstSel - srcStart > 1.5 || (fullSong && firstSel > leadIn + 1.5) {
            shift = firstSel - leadIn
        }

        let rebased: [PianoNote] = shift == 0 ? selected : selected.map { n in
            PianoNote(id: n.id, midiNote: n.midiNote, startTime: max(0, n.startTime - shift), duration: n.duration, velocity: n.velocity, hand: n.hand, finger: n.finger)
        }
        let lastEnd = rebased.map(\.endTime).max() ?? 0
        let passageEndPlayback = max(0, srcEnd - shift)
        let playbackEnd = max(lastEnd, passageEndPlayback) + 1.2
        let firstPlayback = rebased.map(\.startTime).min() ?? leadIn

        return PracticePassage(
            notes: FingeringAssigner.assign(to: rebased.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }),
            sourceStart: max(0, (startsAtBeginning ? songFirst : firstSel) - leadIn),
            sourceEnd: max(0, srcEnd - leadIn),
            startsAtSongBeginning: startsAtBeginning,
            isWholeSong: wholeSong,
            playbackEnd: playbackEnd,
            playbackStart: max(0, firstPlayback - 1.35)
        )
    }

    // MARK: Tier simplification

    /// Groups notes of one hand whose onsets fall within 40ms of the group's first onset.
    static func onsetClusters(_ notes: [PianoNote]) -> [[PianoNote]] {
        let sorted = notes.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
        var groups: [[PianoNote]] = []
        for n in sorted {
            if let g = groups.last, let f = g.first, n.startTime - f.startTime <= chordWindow {
                groups[groups.count - 1].append(n)
            } else {
                groups.append([n])
            }
        }
        return groups
    }

    /// Like onsetClusters, but also joins rolled/strummed chords: a note within 40ms of the
    /// previous note joins the group, as long as the whole group spans <= 80ms.
    static func chordClusters(_ notes: [PianoNote]) -> [[PianoNote]] {
        let sorted = notes.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
        var groups: [[PianoNote]] = []
        for n in sorted {
            if let g = groups.last, let f = g.first, let l = g.last,
               n.startTime - l.startTime <= chordWindow, n.startTime - f.startTime <= chordWindow * 2 {
                groups[groups.count - 1].append(n)
            } else {
                groups.append([n])
            }
        }
        return groups
    }

    static func simplify(_ notes: [PianoNote], tier: PracticeDifficulty, handFilter: HandFilter = .both) -> [PianoNote] {
        switch tier {
        case .hard:
            return applyHandFilter(notes, tier: .hard, handFilter: handFilter)
        case .easy:
            let rh = notes.filter { $0.hand == .right }
            let lh = notes.filter { $0.hand == .left }
            let rLine = collapseEasy(chordClusters(rh).compactMap { g in g.max { $0.midiNote < $1.midiNote } })
            let lLine = collapseEasy(chordClusters(lh).compactMap { g in g.min { $0.midiNote < $1.midiNote } })
            switch handFilter {
            case .right:
                return rLine.isEmpty ? collapseEasy(chordClusters(notes).compactMap { g in g.max { $0.midiNote < $1.midiNote } }) : rLine
            case .left:
                return lLine.isEmpty ? collapseEasy(chordClusters(notes).compactMap { g in g.min { $0.midiNote < $1.midiNote } }) : lLine
            case .both:
                let merged = (rLine + lLine).sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
                return merged.isEmpty ? rLine : merged
            }
        case .medium:
            // Two hands, approachable: RH keeps up to 2 notes (top melody + one interval), LH keeps the lowest (root/bass) note.
            let rh = notes.filter { $0.hand == .right }
            let lh = notes.filter { $0.hand == .left }
            var rhOut: [PianoNote] = []
            for g in chordClusters(rh) {
                rhOut.append(contentsOf: g.sorted { $0.midiNote > $1.midiNote }.prefix(2))
            }
            var lhOut: [PianoNote] = []
            for g in chordClusters(lh) {
                if let low = g.min(by: { $0.midiNote < $1.midiNote }) { lhOut.append(low) }
            }
            let out = (collapseMedium(rhOut, keep: 2, preferHigh: true) + collapseMedium(lhOut, keep: 1, preferHigh: false))
                .sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
            return applyHandFilter(out, tier: .medium, handFilter: handFilter)
        }
    }

    /// Final sweep: any two kept Easy melody notes within 40ms collapse to the higher (melody) note.
    static func collapseEasy(_ notes: [PianoNote]) -> [PianoNote] {
        let sorted = notes.sorted { $0.startTime < $1.startTime }
        var out: [PianoNote] = []
        for n in sorted {
            if let last = out.last, n.startTime - last.startTime <= chordWindow {
                if n.midiNote > last.midiNote { out[out.count - 1] = n }
            } else {
                out.append(n)
            }
        }
        return out
    }

    /// Final sweep for Medium: notes of one hand within 40ms of the group's first kept note are limited
    /// to `keep` notes (highest for RH, lowest for LH).
    static func collapseMedium(_ notes: [PianoNote], keep: Int, preferHigh: Bool) -> [PianoNote] {
        let sorted = notes.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
        var groups: [[PianoNote]] = []
        for n in sorted {
            if let g = groups.last, let f = g.first, n.startTime - f.startTime <= chordWindow {
                groups[groups.count - 1].append(n)
            } else {
                groups.append([n])
            }
        }
        var out: [PianoNote] = []
        for g in groups {
            let ordered = preferHigh ? g.sorted { $0.midiNote > $1.midiNote } : g.sorted { $0.midiNote < $1.midiNote }
            var picked: [PianoNote] = []
            for n in ordered where !picked.contains(where: { $0.midiNote == n.midiNote }) {
                picked.append(n)
                if picked.count == keep { break }
            }
            out.append(contentsOf: picked)
        }
        return out
    }

    static func applyHandFilter(_ notes: [PianoNote], tier: PracticeDifficulty, handFilter: HandFilter) -> [PianoNote] {
        // Easy is naturally the right-hand melody.
        if tier == .easy { return notes }
        switch handFilter {
        case .both: return notes
        case .right:
            let f = notes.filter { $0.hand == .right }
            return f.isEmpty ? notes : f
        case .left:
            let f = notes.filter { $0.hand == .left }
            return f.isEmpty ? notes : f
        }
    }

    // MARK: Recognizable window

    struct Window { var start: Double; var end: Double; var score: Double }

    /// Melody line used for analysis: top RH note per onset (falls back to top note overall).
    static func melodyLine(_ all: [PianoNote]) -> [PianoNote] {
        var rh = all.filter { $0.hand == .right }
        if rh.count < all.count / 8 { rh = all }
        return onsetClusters(rh).compactMap { g in g.max { $0.midiNote < $1.midiNote } }
    }

    /// Onset times (clustered within 40ms) across all notes.
    static func onsetTimes(_ all: [PianoNote]) -> [Double] {
        onsetClusters(all).compactMap { $0.first?.startTime }
    }

    /// Phrase starts: the first onset, plus any onset preceded by a rest/gap of >= 0.45s.
    static func phraseStarts(_ all: [PianoNote]) -> [Double] {
        let clusters = onsetClusters(all)
        var starts: [Double] = []
        var prevEnd = -100.0
        var prevOnset = -100.0
        for c in clusters {
            guard let t = c.first?.startTime else { continue }
            let gapFromOnset = t - prevOnset
            let gapFromRelease = t - prevEnd
            if starts.isEmpty || gapFromOnset >= 0.45 || gapFromRelease >= 0.30 {
                starts.append(t)
            }
            prevOnset = t
            prevEnd = max(prevEnd, c.map(\.endTime).max() ?? t)
        }
        return starts
    }

    static func findRecognizableWindow(allNotes: [PianoNote], tierNotes: [PianoNote], songFirst: Double, songLast: Double, tier: PracticeDifficulty) -> (start: Double, end: Double) {
        findRecognizableWindow(allNotes: allNotes, songFirst: songFirst, songLast: songLast, window: tier.window)
    }

    /// Career Mode gig window: ~60 seconds of the song's most recognizable part (never more than 60s).
    static let careerGigWindow: (min: Double, target: Double, max: Double) = (45, 60, 60)
    static let careerGigMaxLength: Double = 60

    static func findRecognizableWindow(allNotes: [PianoNote], songFirst: Double, songLast: Double, window w: (min: Double, target: Double, max: Double)) -> (start: Double, end: Double) {
        let melody = melodyLine(allNotes)
        let onsets = onsetTimes(allNotes)
        var starts = phraseStarts(allNotes)
        if starts.first.map({ $0 > songFirst + 0.01 }) ?? true { starts.insert(songFirst, at: 0) }

        // 1. Where does the passage start?
        //    Default: the opening. Only skip ahead when the opening is a sparse / accompaniment-only
        //    intro, i.e. the main melody is essentially absent for the first ~16 seconds while the
        //    song's typical melody activity is clearly higher (e.g. A Whole New World, Livin' on a
        //    Prayer, In the Hall of the Mountain King). Slow but iconic openings (Hungarian
        //    Rhapsody, Pathétique, Canon in D, William Tell) keep their opening.
        var start = songFirst
        let earlyMelody = melody.filter { $0.startTime >= songFirst - 0.01 && $0.startTime < songFirst + 16 }.count
        if earlyMelody <= 3, melody.count > 8 {
            // Typical melody activity: median melody-note count per 4s bucket (non-empty buckets).
            var buckets: [Int] = []
            var t = songFirst
            while t < songLast {
                buckets.append(melody.filter { $0.startTime >= t && $0.startTime < t + 4 }.count)
                t += 4
            }
            let active = buckets.filter { $0 > 0 }.sorted()
            let median = active.isEmpty ? 0.0 : Double(active[active.count / 2])
            // Melody entrance: first melody note from which the next 12s carry real melodic activity.
            var entrance: Double? = nil
            for m in melody where m.startTime > songFirst + 8 {
                let ahead = melody.filter { $0.startTime >= m.startTime - 0.01 && $0.startTime < m.startTime + 8 }.count
                if ahead >= 4 && Double(ahead) / 2.0 >= 0.2 * median {
                    entrance = m.startTime
                    break
                }
            }
            if let entrance, entrance - songFirst >= 8 {
                // Snap back to the phrase start at/just before the melody entrance (within 3s), else use the entrance.
                let snapped = starts.filter { $0 <= entrance + 0.05 && $0 >= entrance - 3.0 }.last
                start = snapped ?? entrance
                // Don't start a window that can't fit the minimum length.
                if songLast - start < w.min { start = max(songFirst, songLast - w.min) }
                if start - songFirst < 6 { start = songFirst }
            }
        }

        // 2. Where does it end? Snap to a phrase boundary (or onset) inside the tier's window.
        if songLast - start <= w.max {
            return (start, songLast)
        }
        let lo = start + w.min
        let hi = start + w.max
        let target = start + w.target
        let phraseEnds = starts.filter { $0 >= lo && $0 <= hi }
        if let best = phraseEnds.min(by: { abs($0 - target) < abs($1 - target) }) {
            return (start, best)
        }
        if let near = onsets.filter({ $0 >= lo && $0 <= hi }).min(by: { abs($0 - target) < abs($1 - target) }) {
            return (start, near)
        }
        return (start, min(songLast, target))
    }

    static func formatTime(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}

/// Career Mode gig excerpt: ~60 seconds of the song's most recognizable part, played in Play Mode
/// with every note (no tier simplification). Notes keep their ORIGINAL song timeline.
struct CareerGigExcerpt {
    var notes: [PianoNote]
    /// Excerpt bounds in the original song timeline (seconds).
    var sourceStart: Double
    var sourceEnd: Double
    /// Playback time at which the gig ends (after the last excerpt note rings out).
    var playbackEnd: Double
    /// Playback time the gig starts from.
    var playbackStart: Double
    /// True when the whole song is used (song is already <= 60s, or the window covers it all).
    var isWholeSong: Bool

    var length: Double { max(0, sourceEnd - sourceStart) }
}

extension PracticeTierBuilder {
    /// Lead-in (seconds) before the first excerpt note when the gig starts mid-song.
    static let careerGigLeadIn = 2.0

    static func careerGigExcerpt(for song: Song) -> CareerGigExcerpt {
        let all = song.notes.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime }
        guard let songFirst = all.first?.startTime, let songLast = all.map(\.endTime).max() else {
            return CareerGigExcerpt(notes: song.notes, sourceStart: 0, sourceEnd: song.duration, playbackEnd: song.duration, playbackStart: 0, isWholeSong: true)
        }
        let span = songLast - songFirst
        if span <= careerGigMaxLength {
            return CareerGigExcerpt(notes: all, sourceStart: songFirst, sourceEnd: songLast, playbackEnd: song.duration, playbackStart: 0, isWholeSong: true)
        }

        let win = findRecognizableWindow(allNotes: all, songFirst: songFirst, songLast: songLast, window: careerGigWindow)
        var srcStart = win.start
        var srcEnd = min(win.end, win.start + careerGigMaxLength)
        // Keep chords intact: include chord-mates (within 40ms) of the boundary notes on either side.
        let startTol = 0.02 + PracticeTierBuilder.chordWindow
        let endTol = 0.001 + PracticeTierBuilder.chordWindow
        var selected = all.filter { n in
            let inCore = n.startTime >= srcStart - 0.02 && n.startTime < srcEnd - 0.001
            let startMate = n.startTime >= srcStart - startTol && n.startTime < srcStart - 0.02
                && all.contains { $0.startTime >= srcStart - 0.02 && $0.startTime < srcEnd - 0.001 && abs($0.startTime - n.startTime) <= PracticeTierBuilder.chordWindow }
            let endMate = n.startTime >= srcEnd - 0.001 && n.startTime < srcEnd + endTol
                && all.contains { $0.startTime >= srcStart - 0.02 && $0.startTime < srcEnd - 0.001 && abs($0.startTime - n.startTime) <= PracticeTierBuilder.chordWindow }
            return inCore || startMate || endMate
        }
        if selected.isEmpty {
            selected = all
            srcStart = songFirst
            srcEnd = songLast
        }
        let startsAtBeginning = srcStart <= songFirst + 0.05
        let reachesEnd = srcEnd >= songLast - 0.05
        if startsAtBeginning && reachesEnd {
            return CareerGigExcerpt(notes: all, sourceStart: songFirst, sourceEnd: songLast, playbackEnd: song.duration, playbackStart: 0, isWholeSong: true)
        }

        let playbackStart = startsAtBeginning ? 0 : max(0, srcStart - careerGigLeadIn)
        let lastEnd = selected.map(\.endTime).max() ?? srcEnd
        var playbackEnd = max(lastEnd, srcEnd) + 1.2
        if reachesEnd { playbackEnd = max(playbackEnd, song.duration) }

        return CareerGigExcerpt(
            notes: selected,
            sourceStart: srcStart,
            sourceEnd: srcEnd,
            playbackEnd: playbackEnd,
            playbackStart: playbackStart,
            isWholeSong: false
        )
    }
}
