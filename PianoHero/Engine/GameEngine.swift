import Foundation
import SwiftUI
import Combine

/// Real-time 60–120fps Arcade game engine supporting Practice Mode (waits for exact chord/key)
/// and Play Mode (continuous Arcade timing windows, streak multiplier, Stage Boost 8x, Stage Meter).
@MainActor
final class GameEngine: ObservableObject {
    // Timing windows (seconds)
    static let perfectWindow = 0.045
    static let greatWindow   = 0.090
    static let goodWindow    = 0.145
    static let highwayLookahead = 2.25   // seconds visible on the 3D highway

    @Published var song: Song?
    @Published var mode: GameMode = .play
    @Published var handFilter: HandFilter = .both
    @Published var speedMultiplier: Double = 1.0
    @Published var playBackingNotes: Bool = true
    @Published var furEliseInAMajor: Bool = false

    // Practice Mode tiers (Easy / Medium / Hard) + optional Full Song + looping
    @Published var practiceDifficulty: PracticeDifficulty = .easy
    /// When false (default) Practice plays the recognizable 30–60s (Easy) or 60–90s (Medium/Hard) excerpt.
    /// When true, Practice plays the whole song, still simplified per the selected tier.
    @Published var practiceFullSong: Bool = false
    @Published var loopPracticeSection: Bool = false

    // Play Mode difficulty (Easy / Medium / Hard). Applies to regular Play, Career gigs and Versus turns.
    // Easy = full song, right-hand melody only. Medium = full song, simplified two hands. Hard = full arrangement.
    static let playDifficultyKey = "PianoHero.PlayDifficulty"
    @Published var playDifficulty: PracticeDifficulty = PracticeDifficulty(rawValue: UserDefaults.standard.string(forKey: GameEngine.playDifficultyKey) ?? "") ?? .hard {
        didSet { UserDefaults.standard.set(playDifficulty.rawValue, forKey: GameEngine.playDifficultyKey) }
    }
    /// Cached Play Mode tier arrangement (Easy / Medium simplification of the full song or 60s excerpt).
    private var cachedPlayTierNotes: [PianoNote]? = nil
    private var cachedPlayTierKey: String = ""

    /// True when Play Mode is using a simplified Easy / Medium arrangement.
    var isPlayTierSimplified: Bool { mode == .play && playDifficulty != .hard }

    /// The tier shown for the current session (Practice tier in Practice, Play tier otherwise).
    var sessionDifficulty: PracticeDifficulty { mode == .practice ? practiceDifficulty : playDifficulty }
    /// Cached passage for the current song / tier / full-song / hand-filter combination.
    private var cachedPassage: PracticePassage? = nil
    private var cachedPassageKey: String = ""
    /// Cached Career Mode gig excerpt (~60s of the song's most recognizable part).
    private var cachedCareerGig: CareerGigExcerpt? = nil
    private var cachedCareerGigKey: String = ""

    // Playback state
    /// Per-frame playback clock. Deliberately NOT @Published: the 60–120fps highway Canvas reads it
    /// directly inside TimelineView(.animation); publishing it would re-render the HUD + 61-key
    /// keyboard on every frame. HUD progress uses the throttled `hudProgressFraction` instead.
    var currentTime: Double = 0 {
        didSet { publishProgressIfNeeded() }
    }
    /// Throttled (~10 Hz or >= 0.5% change) song progress for the HUD progress bar.
    @Published private(set) var hudProgressFraction: Double = 0
    private var lastProgressPublishWallTime: Double = 0
    @Published var isPlaying: Bool = false
    @Published var isPaused: Bool = false
    @Published var isWaitingForInput: Bool = false
    @Published var waitingNotes: Set<Int> = []
    @Published var isFinished: Bool = false

    // Arcade Scoring & HUD
    @Published var score: Int = 0
    @Published var streak: Int = 0
    @Published var maxStreak: Int = 0
    /// Stage Boost meter. Not @Published directly: it drains every frame while active, so it only
    /// notifies SwiftUI when the displayed value moves by >= 1% (or hits 0 / 1).
    var stageBoost: Double = 0.0 {                // 0.0 ... 1.0
        didSet {
            if stageBoost != oldValue && (abs(stageBoost - lastPublishedStageBoost) >= 0.01 || stageBoost <= 0 || stageBoost >= 1) {
                lastPublishedStageBoost = stageBoost
                objectWillChange.send()
            }
        }
    }
    private var lastPublishedStageBoost: Double = 0.0
    @Published var isStageBoostActive: Bool = false
    @Published var stageMeter: Double = 0.58       // 0.0 ... 1.0
    @Published var perfectCount: Int = 0
    @Published var greatCount: Int = 0
    @Published var goodCount: Int = 0
    @Published var missCount: Int = 0
    /// Play Mode: extra keys pressed that matched no note inside the hit window (accuracy penalty).
    @Published var wrongNotes: Int = 0
    @Published var timingOffsetsMs: [Double] = []

    // Wrong-note feedback (red flash on the strike line) — per-frame state, not @Published.
    var wrongNoteFlashAt: Double = -100
    private var lastHitWallTimeByMidi: [Int: Double] = [:]
    private var transientBannerClearAt: Double? = nil
    private var transientBannerText: String? = nil

    // Sustain holds ("wiggles"): hit notes with a meaningful duration, tracked until their endTime.
    private struct SustainHold {
        let midi: Int
        let endTime: Double
    }
    private var sustainHolds: [UUID: SustainHold] = [:]
    private var sustainBonusCarry: Double = 0
    /// Whole sustain bonus points awarded this run (Play Mode).
    private(set) var sustainBonusPoints: Int = 0
    static let sustainMinDuration = 0.35

    // Visual effects (per-frame state read directly by the highway Canvas — not @Published)
    var noteStates: [UUID: NotePlayState] = [:]
    @Published var activePressedKeys: Set<Int> = []
    @Published var floatingJudgement: FloatingJudgement? = nil
    @Published var streakBannerText: String? = nil
    var particles: [HitParticle] = []
    var shockwaves: [ShockwaveRing] = []
    var keyFlareIntensity: [Int: Double] = [:]
    static let maxParticles = 80
    static let maxShockwaves = 10
    /// Listen (demo player) mode: keys currently being "played" by the auto-player (sustaining).
    @Published var demoSustainingKeys: Set<Int> = []
    @Published var highScores: [String: SongHighScore] = HighScoreStore.loadAll()
    /// song.id -> when it was last started (Play / Practice / Listen), persisted in UserDefaults.
    @Published var lastPlayedDates: [String: Date] = LastPlayedStore.loadAll()
    /// Practice Strict Mode (default ON): a chord only counts once EVERY key of the chord is held down together.
    /// OFF = forgiving note-by-note check-off (previous behavior). Persisted in UserDefaults.
    static let practiceStrictChordsKey = "PianoHero.PracticeStrictChords"
    @Published var practiceStrictChords: Bool = (UserDefaults.standard.object(forKey: GameEngine.practiceStrictChordsKey) as? Bool) ?? true {
        didSet { UserDefaults.standard.set(practiceStrictChords, forKey: GameEngine.practiceStrictChordsKey) }
    }

    static let showFingerGuidesKey = "PianoHero.ShowFingerGuides"
    @Published var showFingerGuides: Bool = (UserDefaults.standard.object(forKey: GameEngine.showFingerGuidesKey) as? Bool) ?? true {
        didSet { UserDefaults.standard.set(showFingerGuides, forKey: GameEngine.showFingerGuidesKey) }
    }

    static let displayStyleKey = "PianoHero.DisplayStyle"
    @Published var displayStyle: DisplayStyle = DisplayStyle(rawValue: UserDefaults.standard.string(forKey: GameEngine.displayStyleKey) ?? "") ?? .hero {
        didSet { UserDefaults.standard.set(displayStyle.rawValue, forKey: GameEngine.displayStyleKey) }
    }

    // Career Mode integration
    weak var careerManager: CareerManager?
    @Published var activeCareerVenue: CareerVenue? = nil
    @Published var lastCareerOutcome: CareerCompletionOutcome? = nil

    // Any-Song Transpose (-6 ... +6 semitones)
    @Published var transposeSemitones: Int = 0

    // Practice A-B Loop Markers
    @Published var loopPointA: Double? = nil
    @Published var loopPointB: Double? = nil

    // Practice Auto-Ramp Speed Trainer (+5% per clean loop pass up to 100%)
    @Published var autoRampEnabled: Bool = false

    // 1-Bar Count-In (Play Mode, ON by default) & Optional Metronome Click (OFF by default)
    private static let countInEnabledKey = "PianoHero.CountInEnabled"
    private static let metronomeEnabledKey = "PianoHero.MetronomeEnabled"

    @Published var countInEnabled: Bool = (UserDefaults.standard.object(forKey: GameEngine.countInEnabledKey) as? Bool) ?? true {
        didSet { UserDefaults.standard.set(countInEnabled, forKey: Self.countInEnabledKey) }
    }
    @Published var metronomeEnabled: Bool = (UserDefaults.standard.object(forKey: GameEngine.metronomeEnabledKey) as? Bool) ?? false {
        didSet { UserDefaults.standard.set(metronomeEnabled, forKey: Self.metronomeEnabledKey) }
    }
    @Published var countInDisplayText: String? = nil
    @Published var countInBeatNumber: Int = 0

    private var isCountingIn: Bool = false
    private var countInElapsed: Double = 0
    private var countInLastBeat: Int = 0
    private var countInGoClearTime: Double? = nil
    private var lastMetronomeBeatIndex: Int = -1
    private var activePlayTimeBuffer: Double = 0

    var bleManager: BLEMIDIManager?
    weak var bandProfile: BandProfileManager?
    weak var profileStore: PlayerProfileStore?

    // Multi-Profile & Versus Mode state
    @Published var activeVersusPlayer: PlayerProfile? = nil
    @Published var isVersusShortExcerpt: Bool = false
    @Published var lastRecordOutcome: SongRecordOutcome? = nil

    func reloadForActiveProfile() {
        highScores = profileStore?.activeHighScores ?? HighScoreStore.loadAll()
    }
    private var lastFrameTimestamp: Double?
    private var playedGuideNoteIds: Set<UUID> = []
    var waitingGroupIds: Set<UUID> = []
    var isDemoHeld: Bool { demoHeld }
    private var demoHeld: Bool = false
    /// Listen mode: demo notes currently sounding, mapped to their playable MIDI pitch.
    private var listenSoundingNotes: [UUID: Int] = [:]
    /// Listen mode: how many sounding demo notes hold each MIDI pitch (overlapping same-pitch notes).
    private var listenPitchHoldCount: [Int: Int] = [:]

    // MARK: Cached active-note index (rebuilt only when song / mode / filters change)
    private var cachedActiveNotes: [PianoNote] = []
    private var cachedActiveNotesKey: String = ""
    private var cachedActiveNotesValid = false
    /// Latest endTime among cached active notes.
    private(set) var cachedActiveEndTime: Double = 0
    /// Longest note duration among cached active notes (lookback for sliding windows).
    private var cachedMaxNoteDuration: Double = 0
    private var cachedSongDuration: Double = 0
    private var cachedSongNotesSorted: [PianoNote] = []
    private var cachedSongMaxDuration: Double = 0
    // Sliding-window cursors (indices into cachedActiveNotes / cachedSongNotesSorted)
    private var listenStartCursor = 0
    private var listenSoundingIndices: [Int] = []
    private var missCheckCursor = 0
    private var practiceCursor = 0
    private var backingCursor = 0
    private var cursorClock: Double = -Double.infinity
    /// Set when cursors were reset while playback may be mid-song; cursors are then re-seeked to currentTime.
    private var cursorsNeedSeek = true
    /// Practice: chord currently waiting at the strike line (avoids scanning all notes for LEDs).
    private var waitingGroupNotes: [PianoNote] = []
    private var practiceAnyHit = false

    var baseMultiplier: Int {
        switch streak {
        case 0..<10: return 1
        case 10..<20: return 2
        case 20..<30: return 3
        default: return 4
        }
    }

    var effectiveMultiplier: Int {
        isStageBoostActive ? baseMultiplier * 2 : baseMultiplier
    }

    /// The Practice Mode passage (tier-simplified notes, excerpt or full song).
    var practicePassage: PracticePassage? {
        guard let song else { return nil }
        let key = "\(song.id)|\(song.notes.count)|\(practiceDifficulty.rawValue)|\(practiceFullSong)|\(handFilter.rawValue)|\(furEliseInAMajor)"
        if let cached = cachedPassage, key == cachedPassageKey { return cached }
        let p = PracticeTierBuilder.passage(for: song, tier: practiceDifficulty, fullSong: practiceFullSong, handFilter: handFilter)
        cachedPassage = p
        cachedPassageKey = key
        return p
    }

    /// True while a Career Mode gig is being played in Play Mode (the gig is a ~60s excerpt).
    var isCareerGig: Bool { activeCareerVenue != nil && mode == .play }

    /// True when Play Mode uses a ~60s main-section excerpt (Career Gig or Versus 60s Showdown).
    var isShortExcerptMode: Bool { mode == .play && (activeCareerVenue != nil || isVersusShortExcerpt) }

    /// The ~60s main-section excerpt for Career Mode gigs or Versus 60s Showdown.
    var careerGigExcerpt: CareerGigExcerpt? {
        guard isShortExcerptMode, let song else { return nil }
        let key = "\(song.id)|\(song.notes.count)|\(furEliseInAMajor)"
        if let cached = cachedCareerGig, key == cachedCareerGigKey { return cached }
        let g = PracticeTierBuilder.careerGigExcerpt(for: song)
        cachedCareerGig = g
        cachedCareerGigKey = key
        return g
    }

    /// True when the current Career gig is a trimmed excerpt (song longer than ~60s).
    var isCareerGigExcerpt: Bool {
        guard let g = careerGigExcerpt else { return false }
        return !g.isWholeSong
    }

    /// e.g. "EASY • Right Hand • 0:45" or "MEDIUM • 2 Hands • 1:15 • 0:15–1:30" or "HARD • Full Both Hands • 4:12 • Full Song"
    var practiceTierSummary: String {
        guard let p = practicePassage else { return practiceDifficulty.shortLabel }
        let hands: String
        switch handFilter {
        case .right: hands = "Right Hand"
        case .left:  hands = "Left Hand"
        case .both:  hands = "Both Hands"
        }
        var parts = [practiceDifficulty.shortLabel, hands, PracticeTierBuilder.formatTime(p.length)]
        if p.isWholeSong {
            if practiceFullSong { parts.append("Full Song") }
        } else if !p.startsAtSongBeginning {
            parts.append("\(PracticeTierBuilder.formatTime(p.sourceStart))–\(PracticeTierBuilder.formatTime(p.sourceEnd))")
        }
        return parts.joined(separator: " • ")
    }

    /// Throttled progress used by the HUD (updates ~10×/sec instead of every frame).
    var playbackProgressFraction: Double { hudProgressFraction }

    /// Current playback time bounds (practice excerpt bounds or full song).
    var playbackTimeBounds: (start: Double, end: Double) {
        if mode == .practice, let p = practicePassage {
            return (p.playbackStart, max(p.playbackStart + 0.5, p.playbackEnd))
        }
        if isCareerGigExcerpt, let g = careerGigExcerpt {
            return (g.playbackStart, max(g.playbackStart + 0.5, g.playbackEnd))
        }
        refreshActiveNotesCacheIfNeeded()
        return (0.0, max(1.0, song == nil ? 1.0 : cachedSongDuration))
    }

    var hasValidABLoop: Bool {
        if let a = loopPointA, let b = loopPointB {
            return b - a >= 0.5
        }
        return false
    }

    var loopPointAFraction: Double? {
        guard let a = loopPointA else { return nil }
        let b = playbackTimeBounds
        return max(0, min(1, (a - b.start) / max(0.5, b.end - b.start)))
    }

    var loopPointBFraction: Double? {
        guard let endPt = loopPointB else { return nil }
        let b = playbackTimeBounds
        return max(0, min(1, (endPt - b.start) / max(0.5, b.end - b.start)))
    }

    /// Exact progress (computed on demand; not used per frame by the HUD).
    var exactPlaybackProgressFraction: Double {
        let bounds = playbackTimeBounds
        let span = max(0.5, bounds.end - bounds.start)
        return max(0, min(1, (currentTime - bounds.start) / span))
    }

    /// Active notes for the current mode / hand filter, sorted by startTime. Cached: rebuilt only
    /// when the song, mode, hand filter, practice tier, full-song toggle, transpose or Für Elise key changes.
    var activeNotes: [PianoNote] {
        refreshActiveNotesCacheIfNeeded()
        return cachedActiveNotes
    }

    private func activeNotesKey() -> String {
        guard let song else { return "nil" }
        return "\(song.id)|\(song.notes.count)|\(mode)|\(handFilter.rawValue)|\(practiceDifficulty.rawValue)|\(practiceFullSong)|\(furEliseInAMajor)|\(transposeSemitones)|career:\(isCareerGigExcerpt)|play:\(playDifficulty.rawValue)"
    }

    private func applyTranspose(to notes: [PianoNote]) -> [PianoNote] {
        guard transposeSemitones != 0 else { return notes }
        let shift = transposeSemitones
        let shifted = notes.map { n in
            PianoNote(
                id: n.id,
                midiNote: clampTo61(n.midiNote + shift),
                startTime: n.startTime,
                duration: n.duration,
                velocity: n.velocity,
                hand: n.hand,
                finger: nil
            )
        }
        return FingeringAssigner.assign(to: shifted)
    }

    private static func sortedByStart(_ notes: [PianoNote]) -> [PianoNote] {
        var sorted = true
        if notes.count > 1 {
            for i in 1..<notes.count where notes[i].startTime < notes[i - 1].startTime { sorted = false; break }
        }
        return sorted ? notes : notes.sorted { $0.startTime < $1.startTime }
    }

    private func refreshActiveNotesCacheIfNeeded() {
        let key = activeNotesKey()
        if cachedActiveNotesValid && key == cachedActiveNotesKey { return }
        cachedActiveNotesKey = key
        cachedActiveNotesValid = true
        guard let song else {
            cachedActiveNotes = []
            cachedActiveEndTime = 0
            cachedMaxNoteDuration = 0
            cachedSongDuration = 0
            cachedSongNotesSorted = []
            resetCursors()
            return
        }
        let notes: [PianoNote]
        if mode == .practice, let p = practicePassage {
            notes = p.notes
        } else {
            // Play / Listen Mode: full song (hand filter still available).
            // Career Mode gigs: ~60s excerpt of the most recognizable part (all notes inside it).
            var source: [PianoNote]
            if isCareerGigExcerpt, let g = careerGigExcerpt {
                source = g.notes
            } else {
                source = song.notes
            }
            // Play Mode Easy / Medium: simplify the full song (or the 60s Career / Versus excerpt).
            // Hard keeps the original arrangement untouched.
            if isPlayTierSimplified {
                source = playTierNotes(from: source, song: song)
            }
            switch handFilter {
            case .both: notes = source
            case .right:
                let f = source.filter { $0.hand == .right }
                notes = f.isEmpty ? source : f
            case .left:
                let f = source.filter { $0.hand == .left }
                notes = f.isEmpty ? source : f
            }
        }
        cachedActiveNotes = Self.sortedByStart(applyTranspose(to: notes))
        cachedActiveEndTime = cachedActiveNotes.reduce(0) { max($0, $1.endTime) }
        cachedMaxNoteDuration = cachedActiveNotes.reduce(0) { max($0, $1.duration) }
        cachedSongNotesSorted = Self.sortedByStart(applyTranspose(to: song.notes))
        cachedSongMaxDuration = cachedSongNotesSorted.reduce(0) { max($0, $1.duration) }
        cachedSongDuration = song.duration
        resetCursors()
    }

    /// Simplifies Play Mode notes for the selected Easy / Medium tier (timing is never shifted).
    private func playTierNotes(from source: [PianoNote], song: Song) -> [PianoNote] {
        let key = "\(song.id)|\(source.count)|\(source.first?.startTime ?? 0)|\(playDifficulty.rawValue)|\(handFilter.rawValue)|career:\(isCareerGigExcerpt)"
        if let cached = cachedPlayTierNotes, key == cachedPlayTierKey { return cached }
        // Easy is one hand: the right-hand melody unless the player explicitly picked Left Hand.
        let filter: HandFilter = (playDifficulty == .easy) ? (handFilter == .left ? .left : .right) : handFilter
        var simplified = PracticeTierBuilder.simplify(source, tier: playDifficulty, handFilter: filter)
        if simplified.isEmpty { simplified = source }
        let out = FingeringAssigner.assign(to: simplified.sorted { $0.startTime == $1.startTime ? $0.midiNote < $1.midiNote : $0.startTime < $1.startTime })
        cachedPlayTierNotes = out
        cachedPlayTierKey = key
        return out
    }

    /// Switches the Play Mode difficulty (Easy / Medium / Hard). Mid-session it restarts the run
    /// from the count-in / beginning with the new arrangement and clears the piano LEDs.
    func selectPlayDifficulty(_ tier: PracticeDifficulty) {
        guard playDifficulty != tier else { return }
        playDifficulty = tier
        cachedPlayTierNotes = nil
        cachedPlayTierKey = ""
        cachedActiveNotesValid = false
        guard mode == .play, song != nil, isPlaying || isFinished else { return }
        handFilter = (tier == .easy) ? .right : .both
        loopPointA = nil
        loopPointB = nil
        bleManager?.resetAllKeyLights()
        restart()
    }

    private func resetCursors() {
        listenStartCursor = 0
        listenSoundingIndices.removeAll(keepingCapacity: true)
        missCheckCursor = 0
        practiceCursor = 0
        backingCursor = 0
        cursorsNeedSeek = true
    }

    /// Keeps sliding-window cursors consistent: if time jumped backwards (loop / restart) cursors restart
    /// from scratch; if cursors were reset mid-song (e.g. hand-filter change) they are re-seeked to currentTime.
    private func syncCursorsToClock() {
        if currentTime < cursorClock - 1e-9 {
            resetCursors()
            cursorsNeedSeek = false
            listenSoundingNotes.removeAll()
            listenPitchHoldCount.removeAll()
        }
        if cursorsNeedSeek {
            cursorsNeedSeek = false
            seekCursors(to: currentTime)
        }
        cursorClock = currentTime
    }

    /// Positions cursors for playback at time `t` without replaying earlier notes.
    private func seekCursors(to t: Double) {
        let notes = cachedActiveNotes
        // Notes starting strictly before t are treated as already started.
        let started = lowerBound(notes, t)
        listenStartCursor = started
        practiceCursor = 0
        missCheckCursor = 0
        backingCursor = 0
        listenSoundingIndices.removeAll(keepingCapacity: true)
        // Rebuild the sustaining set from earlier notes whose sustain still overlaps t.
        var i = lowerBound(notes, t - cachedMaxNoteDuration - 0.001)
        while i < started {
            if notes[i].startTime <= t && t < notes[i].endTime {
                listenSoundingIndices.append(i)
            }
            i += 1
        }
    }

    /// First index in `notes` (sorted by startTime) whose startTime >= `time`.
    private func lowerBound(_ notes: [PianoNote], _ time: Double) -> Int {
        var lo = 0
        var hi = notes.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if notes[mid].startTime < time { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    /// Index range of notes that could overlap [from, to]: startTime in [from - maxDuration, to].
    private func windowRange(_ notes: [PianoNote], from: Double, to: Double, maxDuration: Double) -> Range<Int> {
        let lo = lowerBound(notes, from - maxDuration - 0.001)
        var hi = lowerBound(notes, to)
        // include notes starting exactly at `to`
        while hi < notes.count && notes[hi].startTime <= to { hi += 1 }
        return lo..<max(lo, hi)
    }

    /// Notes visible on the highway right now, far-to-near (descending startTime) — O(visible).
    func highwayVisibleNotes() -> [PianoNote] {
        let notes = activeNotes
        guard !notes.isEmpty else { return [] }
        let lookahead = Self.highwayLookahead
        let t = currentTime
        let range = windowRange(notes, from: t - 0.06 * lookahead, to: t + lookahead, maxDuration: cachedMaxNoteDuration)
        var visible: [PianoNote] = []
        visible.reserveCapacity(range.count)
        for i in range {
            let note = notes[i]
            let startProg = 1.0 - (note.startTime - t) / lookahead
            let endProg = 1.0 - (note.endTime - t) / lookahead
            if startProg > 0.0 && endProg < 1.06 {
                visible.append(note)
            }
        }
        visible.reverse()
        return visible
    }

    /// Fast O(log N + visible) window of notes for the scrolling Grand Staff Sheet Music Player.
    func sheetVisibleNotes(behind: Double = 2.0, ahead: Double = 6.5) -> [PianoNote] {
        let notes = activeNotes
        guard !notes.isEmpty else { return [] }
        let t = currentTime
        let range = windowRange(notes, from: t - behind, to: t + ahead, maxDuration: cachedMaxNoteDuration)
        var visible: [PianoNote] = []
        visible.reserveCapacity(range.count)
        for i in range {
            let note = notes[i]
            if note.endTime >= t - behind && note.startTime <= t + ahead {
                visible.append(note)
            }
        }
        return visible
    }

    /// Detailed waiting notes (with hand & finger 1...5) for Practice Mode HUD banner & keyboard badges.
    var waitingNoteDetails: [PianoNote] {
        guard !waitingGroupIds.isEmpty else { return [] }
        return activeNotes
            .filter { waitingGroupIds.contains($0.id) }
            .sorted { a, b in
                if a.hand != b.hand { return a.hand == .left }
                return a.playableMidiNote < b.playableMidiNote
            }
    }

    /// Map of playable MIDI note -> (hand, finger) for target/active keys on the 61-key keyboard.
    var keyboardFingerGuides: [Int: (hand: PianoHand, finger: Int)] {
        guard showFingerGuides else { return [:] }
        var map: [Int: (hand: PianoHand, finger: Int)] = [:]
        if !waitingGroupIds.isEmpty {
            for n in activeNotes where waitingGroupIds.contains(n.id) {
                if let f = n.finger {
                    map[n.playableMidiNote] = (n.hand, f)
                }
            }
            return map
        }
        // In Listen or Play mode, show finger guides on notes currently sounding or arriving within 0.35s
        let t = currentTime
        let range = windowRange(activeNotes, from: t - 0.12, to: t + 0.35, maxDuration: cachedMaxNoteDuration)
        for i in range {
            let n = activeNotes[i]
            if n.endTime >= t - 0.05 && n.startTime <= t + 0.35, let f = n.finger {
                let key = n.playableMidiNote
                if map[key] == nil {
                    map[key] = (n.hand, f)
                }
            }
        }
        return map
    }

    /// Targets for the Two Small Hands guide: the Practice chord waiting at the strike line,
    /// or (Listen / Play) the notes sounding now or arriving within 0.35s.
    var handGuideTargets: [HandGuideCue] {
        var cues: [HandGuideCue] = []
        var seen = Set<String>()
        func add(_ n: PianoNote) {
            guard let f = n.finger else { return }
            let cue = HandGuideCue(hand: n.hand, finger: max(1, min(5, f)), midiNote: n.playableMidiNote)
            let key = "\(cue.hand.rawValue)-\(cue.finger)"
            if seen.insert(key).inserted { cues.append(cue) }
        }
        if !waitingGroupIds.isEmpty {
            for n in activeNotes where waitingGroupIds.contains(n.id) { add(n) }
            return cues
        }
        if mode == .practice { return cues }
        let t = currentTime
        let range = windowRange(activeNotes, from: t - 0.12, to: t + 0.35, maxDuration: cachedMaxNoteDuration)
        for i in range {
            let n = activeNotes[i]
            if n.endTime >= t - 0.05 && n.startTime <= t + 0.35 { add(n) }
        }
        return cues
    }

    private func publishProgressIfNeeded(force: Bool = false) {
        let f = exactPlaybackProgressFraction
        let now = Date().timeIntervalSinceReferenceDate
        if force || abs(f - hudProgressFraction) >= 0.005 || (f != hudProgressFraction && now - lastProgressPublishWallTime >= 0.1) || (f == 0 && hudProgressFraction != 0) {
            lastProgressPublishWallTime = now
            if hudProgressFraction != f { hudProgressFraction = f }
        }
    }

    var totalJudgedNotes: Int {
        perfectCount + greatCount + goodCount + missCount
    }

    var accuracy: Double {
        // Wrong (extra) keys count against accuracy, so mashing lowers the score quality.
        let denominator = totalJudgedNotes + wrongNotes
        guard denominator > 0 else { return 100.0 }
        let weighted = Double(perfectCount) + Double(greatCount) * 0.8 + Double(goodCount) * 0.5
        return (weighted / Double(denominator)) * 100.0
    }

    /// True while a hit long note is still being held down and its written duration hasn't ended.
    func isSustainHeld(_ note: PianoNote) -> Bool {
        guard mode != .listen, let hold = sustainHolds[note.id] else { return false }
        guard currentTime < hold.endTime - 0.01 else { return false }
        return activePressedKeys.contains(hold.midi)
    }

    /// True when a hit long note was released before its written duration ended.
    func isSustainDropped(_ note: PianoNote) -> Bool {
        guard mode != .listen, let hold = sustainHolds[note.id] else { return false }
        guard currentTime < hold.endTime - 0.01 else { return false }
        return !activePressedKeys.contains(hold.midi)
    }

    var averageTimingOffsetMs: Double {
        guard !timingOffsetsMs.isEmpty else { return 0 }
        let sum = timingOffsetsMs.reduce(0, +)
        return sum / Double(timingOffsetsMs.count)
    }

    var starRating: Int {
        let acc = accuracy
        if acc >= 96 { return 5 }
        if acc >= 88 { return 4 }
        if acc >= 75 { return 3 }
        if acc >= 60 { return 2 }
        return 1
    }

    var grade: String {
        let acc = accuracy
        if acc >= 96 { return "S" }
        if acc >= 88 { return "A" }
        if acc >= 76 { return "B" }
        if acc >= 62 { return "C" }
        return "D"
    }

    // MARK: - Song Lifecycle

    func startSong(_ selectedSong: Song, mode: GameMode, careerVenue: CareerVenue? = nil, versusPlayer: PlayerProfile? = nil, useShortExcerpt: Bool = false) {
        demoHeld = false
        activeCareerVenue = careerVenue
        activeVersusPlayer = versusPlayer
        isVersusShortExcerpt = (versusPlayer != nil && useShortExcerpt)
        lastCareerOutcome = nil
        lastRecordOutcome = nil
        recordLastPlayed(selectedSong.id)
        let baseResolved = BuiltInSongs.resolveSong(selectedSong, furEliseInAMajor: furEliseInAMajor)
        let resolvedSong: Song
        if !baseResolved.notes.isEmpty && baseResolved.notes.first?.finger == nil {
            resolvedSong = Song(
                id: baseResolved.id,
                title: baseResolved.title,
                artist: baseResolved.artist,
                difficulty: baseResolved.difficulty,
                bpm: baseResolved.bpm,
                notes: FingeringAssigner.assign(to: baseResolved.notes),
                isImported: baseResolved.isImported,
                accentHex: baseResolved.accentHex,
                genre: baseResolved.genre,
                featured: baseResolved.featured,
                supportsAMajorToggle: baseResolved.supportsAMajorToggle,
                bundleFilename: baseResolved.bundleFilename,
                metadataDuration: baseResolved.metadataDuration,
                metadataNoteCount: baseResolved.metadataNoteCount
            )
        } else {
            resolvedSong = baseResolved
        }

        let isNewSong = (self.song?.id != resolvedSong.id)
        if isNewSong {
            transposeSemitones = 0
            loopPointA = nil
            loopPointB = nil
        }
        self.song = resolvedSong
        PianoToneManager.shared.songDidStart(resolvedSong)
        self.mode = mode
        cachedPassage = nil
        resetRunState()
        if mode == .practice, let p = practicePassage {
            self.currentTime = p.playbackStart
        } else if isCareerGigExcerpt, let g = careerGigExcerpt {
            self.currentTime = g.playbackStart
        }
        isPlaying = true
        isPaused = false
        isFinished = false
        PianoAudioEngine.shared.startIfNeeded()
        if mode == .practice {
            lightFirstPracticeTargets()
        } else if mode == .play && countInEnabled && !demoHeld {
            beginPlayCountIn()
        }
    }

    private func recordLastPlayed(_ songId: String) {
        let now = Date()
        LastPlayedStore.record(songId: songId, at: now)
        lastPlayedDates[songId] = now
    }

    /// Switches the Practice Mode tier (Easy / Medium / Hard) and restarts the practice passage.
    func selectPracticeDifficulty(_ tier: PracticeDifficulty) {
        guard practiceDifficulty != tier else { return }
        practiceDifficulty = tier
        handFilter = (tier == .easy) ? .right : .both
        loopPointA = nil
        loopPointB = nil
        restartPracticePassage()
    }

    /// Toggles Practice Mode between the recognizable excerpt (default) and the Full Song.
    func togglePracticeFullSong() {
        practiceFullSong.toggle()
        loopPointA = nil
        loopPointB = nil
        restartPracticePassage()
    }

    /// Shifts every note's pitch by semitones (-6 ... +6), re-assigning fingerings and piano LEDs immediately.
    func setTranspose(_ semitones: Int) {
        let clamped = max(-6, min(6, semitones))
        guard clamped != transposeSemitones else { return }
        transposeSemitones = clamped
        if mode == .listen { silenceListenPlayback() }
        PianoAudioEngine.shared.stopAll()
        cachedActiveNotesValid = false
        waitingNotes.removeAll()
        waitingGroupIds.removeAll()
        waitingGroupNotes.removeAll()
        isWaitingForInput = false
        bleManager?.resetAllKeyLights()
        refreshActiveNotesCacheIfNeeded()
        positionCursorsForTime(currentTime)
        if mode == .practice && isPlaying {
            lightPracticeTargets(from: currentTime)
        } else {
            syncPianoLEDs(notes: cachedActiveNotes)
        }
        streakBannerText = clamped == 0 ? "ORIGINAL KEY" : "KEY \(clamped > 0 ? "+\(clamped)" : "\(clamped)") ST"
    }

    /// Interactively scrubs playback to any normalized fraction (0...1) within the current song or practice excerpt.
    func scrub(toFraction fraction: Double) {
        guard song != nil else { return }
        let clamped = max(0.0, min(1.0, fraction))
        let bounds = playbackTimeBounds
        let targetTime = bounds.start + (bounds.end - bounds.start) * clamped
        cancelCountIn()
        if mode == .listen { silenceListenPlayback() }
        PianoAudioEngine.shared.stopAll()
        bleManager?.resetAllKeyLights()
        isWaitingForInput = false
        waitingNotes.removeAll()
        waitingGroupIds.removeAll()
        waitingGroupNotes.removeAll()
        playedGuideNoteIds.removeAll()
        noteStates.removeAll()
        sustainHolds.removeAll()
        practiceAnyHit = false
        currentTime = targetTime
        refreshActiveNotesCacheIfNeeded()
        positionCursorsForTime(targetTime)
        let bpm = max(40.0, min(240.0, song?.bpm ?? 120.0))
        lastMetronomeBeatIndex = Int(floor(targetTime / (60.0 / bpm)))
        publishProgressIfNeeded(force: true)
        if mode == .practice {
            lightPracticeTargets(from: targetTime)
        } else {
            syncPianoLEDs(notes: cachedActiveNotes)
        }
    }

    private func positionCursorsForTime(_ t: Double) {
        let notes = cachedActiveNotes
        let started = lowerBound(notes, t)
        listenStartCursor = started
        practiceCursor = lowerBound(notes, t - 0.01)
        missCheckCursor = started
        backingCursor = lowerBound(cachedSongNotesSorted, t)
        listenSoundingIndices.removeAll(keepingCapacity: true)
        var i = lowerBound(notes, t - cachedMaxNoteDuration - 0.001)
        while i < started {
            if notes[i].startTime <= t && t < notes[i].endTime {
                listenSoundingIndices.append(i)
            }
            i += 1
        }
        cursorsNeedSeek = false
    }

    /// Lights the first upcoming practice chord at or after time `t`.
    func lightPracticeTargets(from t: Double) {
        guard mode == .practice, let bleManager else { return }
        let notes = activeNotes
        let idx = lowerBound(notes, t - 0.01)
        guard idx < notes.count else {
            bleManager.resetAllKeyLights()
            return
        }
        let first = notes[idx]
        let chord = notes[idx...].prefix(while: { abs($0.startTime - first.startTime) <= 0.04 })
        bleManager.updateKeyLights(notes: chord.map { (pitch: $0.playableMidiNote, hand: $0.hand) })
    }

    // MARK: - A-B Loop & Auto-Ramp Speed Trainer

    func setLoopPointA() {
        guard mode == .practice else { return }
        loopPointA = currentTime
        if let b = loopPointB, b <= currentTime + 0.5 {
            loopPointB = nil
        }
        streakBannerText = "LOOP A SET"
    }

    func setLoopPointB() {
        guard mode == .practice else { return }
        let bounds = playbackTimeBounds
        if loopPointA == nil {
            loopPointA = bounds.start
        }
        let a = loopPointA ?? bounds.start
        if currentTime >= a + 0.5 {
            loopPointB = min(bounds.end, currentTime)
        } else {
            loopPointB = min(bounds.end, a + 2.0)
        }
        loopPracticeSection = true
        streakBannerText = "A–B LOOP ACTIVE"
    }

    func clearABLoop() {
        loopPointA = nil
        loopPointB = nil
        if streakBannerText == "LOOP A SET" || streakBannerText == "A–B LOOP ACTIVE" {
            streakBannerText = nil
        }
    }

    func toggleAutoRamp() {
        autoRampEnabled.toggle()
        if autoRampEnabled {
            loopPracticeSection = true
            if speedMultiplier >= 0.99 {
                speedMultiplier = 0.60
                streakBannerText = "AUTO-RAMP: 60% → 100%"
            } else {
                streakBannerText = "AUTO-RAMP ON (\(Int(round(speedMultiplier * 100)))%)"
            }
        } else if streakBannerText?.hasPrefix("AUTO-RAMP") == true || streakBannerText?.hasPrefix("SPEED UP!") == true {
            streakBannerText = nil
        }
    }

    private func beginPlayCountIn() {
        isCountingIn = true
        countInElapsed = 0
        countInLastBeat = 1
        countInGoClearTime = nil
        countInBeatNumber = 1
        countInDisplayText = "1"
        PianoAudioEngine.shared.playMetronomeClick(accent: true)
    }

    private func cancelCountIn() {
        isCountingIn = false
        countInElapsed = 0
        countInLastBeat = 0
        countInGoClearTime = nil
        countInDisplayText = nil
        countInBeatNumber = 0
    }

    private func flushActivePlayTime() {
        guard activePlayTimeBuffer >= 0.5 else { return }
        let chunk = activePlayTimeBuffer
        activePlayTimeBuffer = 0
        bandProfile?.recordActivePlayTime(seconds: chunk)
    }

    func setHandFilter(_ filter: HandFilter) {
        guard handFilter != filter else { return }
        handFilter = filter
        if mode == .listen { silenceListenPlayback() }
        cachedActiveNotesValid = false
        resetCursors()
        cachedPassage = nil
        cachedPassageKey = ""
        waitingNotes.removeAll()
        waitingGroupIds.removeAll()
        isWaitingForInput = false
        bleManager?.resetAllKeyLights()
        if mode == .practice, isPlaying {
            if let next = activeNotes.first(where: { noteStates[$0.id] == nil && $0.startTime >= currentTime - 0.15 }) {
                let group = activeNotes.filter { noteStates[$0.id] == nil && abs($0.startTime - next.startTime) <= 0.06 }
                let targets = Set(group.map(\.playableMidiNote))
                if currentTime >= next.startTime - 0.05 {
                    waitingGroupIds = Set(group.map(\.id))
                    waitingNotes = targets
                    isWaitingForInput = true
                }
                bleManager?.updateKeyLights(notes: group.map { (pitch: $0.playableMidiNote, hand: $0.hand) })
            }
        }
    }

    private func restartPracticePassage() {
        guard let currentSong = song else { return }
        bleManager?.resetAllKeyLights()
        PianoAudioEngine.shared.stopAll()
        startSong(currentSong, mode: .practice, careerVenue: activeCareerVenue)
        lightFirstPracticeTargets()
    }

    /// Lights the first upcoming practice chord so the player sees where to start.
    func lightFirstPracticeTargets() {
        guard mode == .practice, let bleManager else { return }
        let notes = activeNotes
        guard let first = notes.first else { return }
        let chord = notes.filter { abs($0.startTime - first.startTime) <= 0.04 }
        bleManager.updateKeyLights(notes: chord.map { (pitch: $0.playableMidiNote, hand: $0.hand) })
    }

    func toggleFurEliseKey() {
        furEliseInAMajor.toggle()
        if let current = song, current.id == BuiltInSongs.furEliseId {
            let wasPlaying = isPlaying
            let currentMode = mode
            let updated = BuiltInSongs.furElise(inAMajor: furEliseInAMajor)
            self.song = updated
            if wasPlaying {
                startSong(updated, mode: currentMode, careerVenue: activeCareerVenue)
            }
        }
    }

    func resetRunState() {
        currentTime = 0
        lastFrameTimestamp = nil
        isWaitingForInput = false
        waitingNotes.removeAll()
        waitingGroupIds.removeAll()
        playedGuideNoteIds.removeAll()
        noteStates.removeAll()
        score = 0
        streak = 0
        maxStreak = 0
        stageBoost = 0
        isStageBoostActive = false
        stageMeter = 0.58
        perfectCount = 0
        greatCount = 0
        goodCount = 0
        missCount = 0
        wrongNotes = 0
        lastHitWallTimeByMidi.removeAll()
        wrongNoteFlashAt = -100
        transientBannerClearAt = nil
        transientBannerText = nil
        sustainHolds.removeAll()
        sustainBonusCarry = 0
        sustainBonusPoints = 0
        timingOffsetsMs.removeAll()
        floatingJudgement = nil
        streakBannerText = nil
        particles.removeAll()
        shockwaves.removeAll()
        keyFlareIntensity.removeAll()
        clearListenTracking()
        resetCursors()
        waitingGroupNotes.removeAll()
        practiceAnyHit = false
        cachedActiveNotesValid = false
        cancelCountIn()
        lastMetronomeBeatIndex = -1
        publishProgressIfNeeded(force: true)
        bleManager?.resetAllKeyLights()
        PianoAudioEngine.shared.stopAll()
    }

    func restart() {
        guard let song else { return }
        CrowdAudioEngine.shared.stop()
        // Keep the Career or Versus context so replaying stays in the same mode & length.
        startSong(song, mode: mode, careerVenue: activeCareerVenue, versusPlayer: activeVersusPlayer, useShortExcerpt: isVersusShortExcerpt)
        if mode == .practice { lightFirstPracticeTargets() }
    }

    func togglePause() {
        guard isPlaying && !isFinished else { return }
        isPaused.toggle()
        lastFrameTimestamp = nil
        if isPaused {
            flushActivePlayTime()
            if mode == .listen {
                silenceListenPlayback()
                bleManager?.resetAllKeyLights()
            }
            PianoAudioEngine.shared.stopAll()
        }
    }

    func stopToLibrary() {
        CrowdAudioEngine.shared.stop()
        PianoToneManager.shared.songDidEnd()
        flushActivePlayTime()
        cancelCountIn()
        isPlaying = false
        isPaused = false
        isFinished = false
        demoHeld = false
        activeVersusPlayer = nil
        isVersusShortExcerpt = false
        lastRecordOutcome = nil
        silenceListenPlayback()
        bleManager?.resetAllKeyLights()
        PianoAudioEngine.shared.stopAll()
    }

    /// Switches the current song into another mode (used by the Listen HUD's "Practice This" / "Play This").
    func switchMode(_ newMode: GameMode) {
        guard let song else { return }
        CrowdAudioEngine.shared.stop()
        silenceListenPlayback()
        startSong(song, mode: newMode, careerVenue: activeCareerVenue)
    }

    /// Boost now fires automatically the moment the meter reaches full charge (see chargeBoost).
    /// Kept for the Spacebar shortcut: harmless no-op unless the meter is already full.
    func activateStageBoost() {
        guard !isStageBoostActive && stageBoost >= 0.999 else { return }
        isStageBoostActive = true
        showTransientBanner("STAGE BOOST ACTIVE! 2X MULTIPLIER!", duration: 2.0)
    }

    private func chargeBoost(_ amount: Double) {
        guard !isStageBoostActive else { return }
        stageBoost = min(1.0, stageBoost + amount)
        if stageBoost >= 0.999 {
            stageBoost = 1.0
            isStageBoostActive = true
            showTransientBanner("STAGE BOOST ACTIVE! 2X MULTIPLIER!", duration: 2.0)
        }
    }

    private func showTransientBanner(_ text: String, duration: Double) {
        streakBannerText = text
        transientBannerText = text
        transientBannerClearAt = Date().timeIntervalSinceReferenceDate + duration
    }

    // MARK: - Frame Update (driven by TimelineView(.animation))

    func tick(now: Double) {
        if demoHeld { return }
        guard isPlaying, !isPaused, !isFinished, song != nil else {
            lastFrameTimestamp = now
            return
        }

        let dt: Double
        if let prev = lastFrameTimestamp {
            dt = min(0.05, max(0, now - prev))
        } else {
            dt = 0
        }
        lastFrameTimestamp = now

        // Update particles & flares
        updateVisualEffects(now: now, dt: dt)

        // Clear transient "GO!" banner after count-in finishes
        if let clearAt = countInGoClearTime, now >= clearAt {
            countInGoClearTime = nil
            countInDisplayText = nil
        }

        // Play Mode 1-bar count-in (1 -> 2 -> 3 -> 4 -> GO!)
        if isCountingIn {
            let rawBpm = max(40.0, min(220.0, (song?.bpm ?? 120.0) * speedMultiplier))
            let beatDuration = max(0.28, min(0.85, 60.0 / rawBpm))
            countInElapsed += dt
            let beat = Int(floor(countInElapsed / beatDuration)) + 1
            if beat != countInLastBeat {
                countInLastBeat = beat
                if beat <= 4 {
                    countInBeatNumber = beat
                    countInDisplayText = "\(beat)"
                    PianoAudioEngine.shared.playMetronomeClick(accent: false)
                } else {
                    isCountingIn = false
                    countInBeatNumber = 5
                    countInDisplayText = "GO!"
                    countInGoClearTime = now + 0.55
                    PianoAudioEngine.shared.playMetronomeClick(accent: true)
                    lastMetronomeBeatIndex = 0
                }
            }
            return
        }

        // Accumulate active play/practice time for Daily Streak & Band Profile (not paused, not Listen)
        if mode != .listen && dt > 0 {
            activePlayTimeBuffer += dt
            if activePlayTimeBuffer >= 5.0 {
                flushActivePlayTime()
            }
        }

        // Optional Metronome Click synced to song BPM x speedMultiplier
        if metronomeEnabled && mode != .listen && !isWaitingForInput {
            let bpm = max(40.0, min(240.0, song?.bpm ?? 120.0))
            let beatSec = 60.0 / bpm
            if currentTime >= 0 {
                let beatIdx = Int(floor(currentTime / beatSec))
                if beatIdx > lastMetronomeBeatIndex {
                    lastMetronomeBeatIndex = beatIdx
                    PianoAudioEngine.shared.playMetronomeClick(accent: (beatIdx % 4) == 0)
                }
            }
        }

        if let clearAt = transientBannerClearAt, now >= clearAt {
            transientBannerClearAt = nil
            if streakBannerText == transientBannerText { streakBannerText = nil }
            transientBannerText = nil
        }

        // Sustain holds: award bonus while held, drop finished holds.
        updateSustainHolds(dt: dt)

        // Update Stage Boost drain
        if isStageBoostActive {
            stageBoost = max(0, stageBoost - dt * 0.11)
            if stageBoost <= 0.001 {
                isStageBoostActive = false
            }
        }

        refreshActiveNotesCacheIfNeeded()
        let filteredNotes = cachedActiveNotes
        let songDuration = cachedSongDuration
        syncCursorsToClock()

        if mode == .practice {
            tickPracticeMode(dt: dt, now: now, notes: filteredNotes, songDuration: songDuration)
        } else if mode == .listen {
            tickListenMode(dt: dt, now: now, notes: filteredNotes, songDuration: songDuration)
        } else {
            tickPlayMode(dt: dt, now: now, notes: filteredNotes, songDuration: songDuration)
        }
        syncCursorsToClock()

        // Sync LEDs on The ONE Piano COLOR
        syncPianoLEDs(notes: filteredNotes)
        publishProgressIfNeeded()
    }

    private func tickPracticeMode(dt: Double, now: Double, notes: [PianoNote], songDuration: Double) {
        if isWaitingForInput {
            // Stay paused right at the strike line until user presses all waiting keys!
            return
        }

        let nextTime = currentTime + dt * speedMultiplier

        // Find earliest unhit note that crosses the strike line (cursor skips already-played prefix: O(1) amortized)
        while practiceCursor < notes.count {
            let st = noteStates[notes[practiceCursor].id]
            if st == nil || st == .upcoming { break }
            practiceCursor += 1
        }
        if practiceCursor < notes.count {
            let nextUnhit = notes[practiceCursor]
            if nextTime >= nextUnhit.startTime {
                // Clamp right on the strike line and collect the whole chord (within 40ms)
                currentTime = nextUnhit.startTime
                var chord: [PianoNote] = []
                var j = practiceCursor
                while j < notes.count && notes[j].startTime - nextUnhit.startTime <= 0.04 + 1e-9 {
                    let st = noteStates[notes[j].id]
                    if (st == nil || st == .upcoming) && abs(notes[j].startTime - nextUnhit.startTime) <= 0.04 {
                        chord.append(notes[j])
                    }
                    j += 1
                }
                waitingGroupIds = Set(chord.map(\.id))
                waitingGroupNotes = chord
                waitingNotes = Set(chord.map(\.playableMidiNote))
                for n in chord {
                    noteStates[n.id] = .waiting
                }
                isWaitingForInput = true
                return
            }
        }

        currentTime = nextTime
        let passage = practicePassage
        let effectiveStart = hasValidABLoop ? (loopPointA ?? 0) : (passage?.playbackStart ?? 0)
        let effectiveEnd = hasValidABLoop ? (loopPointB ?? songDuration) : (passage?.playbackEnd ?? songDuration)
        if currentTime >= effectiveEnd {
            if loopPracticeSection || hasValidABLoop {
                // Smoothly loop back to A (or start of practice passage)!
                isWaitingForInput = false
                waitingNotes.removeAll()
                waitingGroupIds.removeAll()
                playedGuideNoteIds.removeAll()
                noteStates.removeAll()
                practiceAnyHit = false
                waitingGroupNotes.removeAll()
                bleManager?.resetAllKeyLights()
                currentTime = effectiveStart
                positionCursorsForTime(effectiveStart)
                let bpm = max(40.0, min(240.0, song?.bpm ?? 120.0))
                lastMetronomeBeatIndex = Int(floor(effectiveStart / (60.0 / bpm)))

                if autoRampEnabled {
                    if speedMultiplier < 0.999 {
                        let nextStep = min(1.0, (round(speedMultiplier * 20.0) + 1.0) / 20.0)
                        speedMultiplier = nextStep
                        if nextStep >= 0.999 {
                            speedMultiplier = 1.0
                            streakBannerText = "100% MASTERED!"
                        } else {
                            streakBannerText = "SPEED UP! \(Int(round(nextStep * 100)))%"
                        }
                    } else {
                        streakBannerText = "100% MASTERED!"
                    }
                } else {
                    streakBannerText = hasValidABLoop ? "LOOPING A–B" : "LOOPING \(practiceDifficulty.shortLabel)"
                }
                lightPracticeTargets(from: effectiveStart)
            } else {
                finishSong()
            }
        }
    }

    private func tickPlayMode(dt: Double, now: Double, notes: [PianoNote], songDuration: Double) {
        currentTime += dt * speedMultiplier

        // Optional soft backing/guide playback for unfiltered hand or missed notes
        if playBackingNotes && handFilter != .both {
            // Cursor over the full song's notes: each backing note is visited once (O(1) amortized).
            let all = cachedSongNotesSorted
            while backingCursor < all.count && all[backingCursor].startTime <= currentTime {
                let note = all[backingCursor]
                backingCursor += 1
                let isBackingHand = (handFilter == .right && note.hand == .left) || (handFilter == .left && note.hand == .right)
                if isBackingHand && !playedGuideNoteIds.contains(note.id) {
                    playedGuideNoteIds.insert(note.id)
                    PianoAudioEngine.shared.noteOn(midi: note.playableMidiNote, velocity: note.velocity, isGuide: true)
                }
            }
        }

        // Check for missed notes past the Good window (cursor: O(1) amortized per frame)
        while missCheckCursor < notes.count && currentTime - notes[missCheckCursor].startTime > Self.goodWindow {
            let note = notes[missCheckCursor]
            missCheckCursor += 1
            let state = noteStates[note.id] ?? .upcoming
            if state == .upcoming {
                noteStates[note.id] = .missed
                registerMiss(now: now)
            }
        }

        let endTime = (isCareerGigExcerpt ? careerGigExcerpt?.playbackEnd : nil) ?? songDuration
        if currentTime >= endTime {
            finishSong()
        }
    }

    // MARK: - Listen Mode (auto-player / demo playback)

    /// Smoothly plays the song back: sounds each note as it crosses the strike line, releases it at its
    /// endTime, marks it as a perfect hit (glow + sparks + depressed on-screen key), and never judges misses.
    private func tickListenMode(dt: Double, now: Double, notes: [PianoNote], songDuration: Double) {
        currentTime += dt * speedMultiplier

        // Cursor: start each note exactly once as it crosses the strike line (O(new notes) per frame).
        while listenStartCursor < notes.count && notes[listenStartCursor].startTime <= currentTime {
            let note = notes[listenStartCursor]
            listenStartCursor += 1
            let state = noteStates[note.id] ?? .upcoming
            if state == .upcoming {
                noteStates[note.id] = .hit(.perfect)
                spawnListenHitEffects(midi: note.playableMidiNote, hand: note.hand, now: now)
            }
            if currentTime < note.endTime {
                listenSoundingIndices.append(listenStartCursor - 1)
            }
        }
        // Drop demo notes whose sustain has ended (only the handful currently sounding).
        if !listenSoundingIndices.isEmpty {
            listenSoundingIndices.removeAll { currentTime >= notes[$0].endTime }
        }
        let desired = listenSoundingIndices.map { notes[$0] }
        reconcileListenAudio(desired: desired)

        let lastEnd = notes.isEmpty ? songDuration : cachedActiveEndTime
        if currentTime >= max(songDuration, lastEnd + 0.4) {
            silenceListenPlayback()
            finishSong()
        }
    }

    /// Starts newly struck demo notes and releases demo notes whose sustain has ended.
    /// When the Bluetooth piano is connected, sends MIDI Note On/Off directly to the piano's speakers
    /// instead of playing through the Mac/iOS screen speakers (falls back to device audio when disconnected).
    private func reconcileListenAudio(desired: [PianoNote]) {
        let desiredIds = Set(desired.map(\.id))
        let routeToPiano = (bleManager?.isConnected == true)
        var midiBatch: [[UInt8]] = []

        // Release notes that finished sustaining (before starting new ones so a repeated pitch re-attacks cleanly).
        let finished = listenSoundingNotes.filter { !desiredIds.contains($0.key) }
        for (id, midi) in finished {
            listenSoundingNotes.removeValue(forKey: id)
            let remaining = (listenPitchHoldCount[midi] ?? 1) - 1
            if remaining <= 0 {
                listenPitchHoldCount.removeValue(forKey: midi)
                if routeToPiano {
                    midiBatch.append([0x80, UInt8(max(0, min(127, midi))), 0x00])
                } else {
                    PianoAudioEngine.shared.noteOff(midi: midi)
                }
            } else {
                listenPitchHoldCount[midi] = remaining
            }
        }

        // Strike notes that just crossed the strike line.
        for note in desired where listenSoundingNotes[note.id] == nil {
            let midi = note.playableMidiNote
            listenSoundingNotes[note.id] = midi
            listenPitchHoldCount[midi, default: 0] += 1
            if routeToPiano {
                let vel = UInt8(max(1, min(127, note.velocity)))
                midiBatch.append([0x90, UInt8(max(0, min(127, midi))), vel])
            } else {
                PianoAudioEngine.shared.noteOn(midi: midi, velocity: note.velocity, isGuide: false)
            }
        }

        if routeToPiano && !midiBatch.isEmpty {
            bleManager?.sendRawMIDI(messages: midiBatch)
        }

        let keys = Set(listenSoundingNotes.values)
        if demoSustainingKeys != keys { demoSustainingKeys = keys }
    }

    private func clearListenTracking() {
        listenSoundingNotes.removeAll()
        listenPitchHoldCount.removeAll()
        if !demoSustainingKeys.isEmpty { demoSustainingKeys.removeAll() }
    }

    /// Releases every demo note currently sounding (pause, restart, hand change, leaving the song, finish).
    func silenceListenPlayback() {
        let activePitches = Array(Set(listenSoundingNotes.values))
        for midi in activePitches {
            PianoAudioEngine.shared.noteOff(midi: midi)
        }
        if bleManager?.isConnected == true {
            bleManager?.sendPianoAllNotesOff(pitches: activePitches)
        }
        clearListenTracking()
    }

    private func spawnListenHitEffects(midi: Int, hand: PianoHand, now: Double) {
        let layout = PianoGeometry.layout(for: midi)
        let color = PianoGeometry.noteColor(for: midi, hand: hand)
        keyFlareIntensity[midi] = 0.8
        shockwaves.append(ShockwaveRing(x: layout.centerX, color: color, bornAt: now, duration: 0.34))
        trimShockwaves()
        // Listen mode auto-plays every note (dense songs strike dozens of notes per second):
        // spawn only a few sparks, and none once the particle budget is exhausted.
        guard particles.count < Self.maxParticles - 3 else { return }
        for _ in 0..<3 {
            let angle = Double.random(in: (-Double.pi * 0.9)...(-Double.pi * 0.1))
            let speed = Double.random(in: 0.08...0.24)
            particles.append(HitParticle(
                x: layout.centerX + Double.random(in: -0.006...0.006),
                y: 0,
                vx: cos(angle) * speed * 0.42,
                vy: sin(angle) * speed,
                size: Double.random(in: 2.0...4.5),
                color: Bool.random() ? color : .white,
                bornAt: now,
                lifetime: Double.random(in: 0.24...0.46)
            ))
        }
    }

    private func syncPianoLEDs(notes: [PianoNote]) {
        guard let bleManager else { return }
        if mode == .listen {
            // Light the keys the demo player is currently holding down.
            let sustaining = listenSoundingIndices.map { (pitch: notes[$0].playableMidiNote, hand: notes[$0].hand) }
            bleManager.updateKeyLights(notes: sustaining)
            return
        }
        if mode == .practice && isWaitingForInput {
            let items = waitingGroupNotes
                .filter { waitingGroupIds.contains($0.id) }
                .map { (pitch: $0.playableMidiNote, hand: $0.hand) }
            bleManager.updateKeyLights(notes: items)
            return
        }
        if mode == .practice {
            var c = practiceCursor
            while c < notes.count {
                let st = noteStates[notes[c].id]
                if st == nil || st == .upcoming { break }
                c += 1
            }
            if c < notes.count {
                let first = notes[c]
                if first.startTime - currentTime > 0.35 && !practiceAnyHit {
                    // Lead-in before the first practice note: keep the first target key(s) lit.
                    var chord: [(pitch: Int, hand: PianoHand)] = []
                    var j = c
                    while j < notes.count && notes[j].startTime - first.startTime <= 0.04 + 1e-9 {
                        let st = noteStates[notes[j].id] ?? .upcoming
                        if st == .upcoming && abs(notes[j].startTime - first.startTime) <= 0.04 {
                            chord.append((pitch: notes[j].playableMidiNote, hand: notes[j].hand))
                        }
                        j += 1
                    }
                    bleManager.updateKeyLights(notes: chord)
                    return
                }
            }
        }
        // Light keys entering the active strike window (0.35s ahead until slightly after start).
        // Sliding window around currentTime: O(visible) instead of scanning the whole song.
        var upcoming: [(pitch: Int, hand: PianoHand)] = []
        let range = windowRange(notes, from: currentTime - 0.08, to: currentTime + 0.35, maxDuration: 0)
        for i in range {
            let n = notes[i]
            let dt = n.startTime - currentTime
            let state = noteStates[n.id] ?? .upcoming
            if state == .upcoming && dt <= 0.35 && dt >= -0.08 {
                upcoming.append((pitch: n.playableMidiNote, hand: n.hand))
            }
        }
        bleManager.updateKeyLights(notes: upcoming)
    }

    // MARK: - User Note Input (from BLE Piano, CoreMIDI, Mac Keyboard, or On-Screen Piano)

    func handleUserNoteOn(midi: Int, velocity: Int = 100) {
        let now = Date().timeIntervalSinceReferenceDate
        let playable = clampTo61(midi)
        activePressedKeys.insert(playable)
        PianoAudioEngine.shared.noteOn(midi: playable, velocity: velocity, isGuide: false)

        guard isPlaying, !isPaused, !isFinished else { return }

        if mode == .listen {
            // Listen is a demo player: the user's own key presses sound, but nothing is judged.
            return
        }
        if mode == .practice {
            handlePracticeNoteOn(playableMidi: playable, now: now)
        } else {
            handlePlayNoteOn(playableMidi: playable, now: now)
        }
    }

    func handleUserNoteOff(midi: Int) {
        let playable = clampTo61(midi)
        activePressedKeys.remove(playable)
        // Don't cut off a demo note the auto-player is still holding on the same pitch.
        if mode == .listen && (listenPitchHoldCount[playable] ?? 0) > 0 { return }
        PianoAudioEngine.shared.noteOff(midi: playable)
    }

    private func handlePracticeNoteOn(playableMidi: Int, now: Double) {
        let notes = activeNotes

        // 1. If waiting on a chord, check if this key is one of the required waiting keys
        if isWaitingForInput {
            if practiceStrictChords {
                // Strict: nothing is checked off until every key of the chord is held down together.
                guard waitingNotes.contains(playableMidi) else { return }
                if waitingNotes.isSubset(of: activePressedKeys) {
                    completeStrictWaitingChord(now: now)
                }
                return
            }
            if let match = notes.first(where: { waitingGroupIds.contains($0.id) && $0.playableMidiNote == playableMidi }) {
                noteStates[match.id] = .hit(.perfect)
                waitingGroupIds.remove(match.id)
                waitingGroupNotes.removeAll { $0.id == match.id }
                waitingNotes.remove(playableMidi)
                registerHit(judgement: .perfect, offsetMs: 0, midi: playableMidi, hand: match.hand, now: now)
                beginSustainIfNeeded(match)

                if waitingGroupIds.isEmpty {
                    isWaitingForInput = false
                    waitingNotes.removeAll()
                }
            }
            return
        }

        // 2. Allow hitting slightly early before it pauses!
        if practiceStrictChords {
            handleStrictEarlyPracticeNote(playableMidi: playableMidi, notes: notes, now: now)
            return
        }
        let candidates = hitCandidates(in: notes, playableMidi: playableMidi)
        if let best = candidates.min(by: { abs($0.startTime - currentTime) < abs($1.startTime - currentTime) }) {
            let diff = currentTime - best.startTime
            let j = judgementFor(absDiff: abs(diff))
            noteStates[best.id] = .hit(j)
            registerHit(judgement: j, offsetMs: diff * 1000.0, midi: playableMidi, hand: best.hand, now: now)
            beginSustainIfNeeded(best)
        }
    }

    /// Strict Mode: marks the entire waiting chord as hit at once and advances.
    private func completeStrictWaitingChord(now: Double) {
        let group = waitingGroupNotes.filter { waitingGroupIds.contains($0.id) }
        for n in group {
            noteStates[n.id] = .hit(.perfect)
            registerHit(judgement: .perfect, offsetMs: 0, midi: n.playableMidiNote, hand: n.hand, now: now)
            beginSustainIfNeeded(n)
        }
        waitingGroupIds.removeAll()
        waitingGroupNotes.removeAll()
        waitingNotes.removeAll()
        isWaitingForInput = false
    }

    /// Strict Mode early presses (before the highway pauses on the next chord):
    /// a chord is only accepted early when every key of that chord is held down together.
    private func handleStrictEarlyPracticeNote(playableMidi: Int, notes: [PianoNote], now: Double) {
        var c = practiceCursor
        while c < notes.count {
            let st = noteStates[notes[c].id]
            if st == nil || st == .upcoming { break }
            c += 1
        }
        guard c < notes.count else { return }
        let first = notes[c]
        // Only chords arriving within the normal early-hit window can be played early.
        guard first.startTime - currentTime <= Self.goodWindow else { return }
        var chord: [PianoNote] = []
        var j = c
        while j < notes.count && notes[j].startTime - first.startTime <= 0.04 + 1e-9 {
            let st = noteStates[notes[j].id]
            if st == nil || st == .upcoming { chord.append(notes[j]) }
            j += 1
        }
        let pitches = Set(chord.map(\.playableMidiNote))
        guard pitches.contains(playableMidi), pitches.isSubset(of: activePressedKeys) else { return }
        for n in chord {
            let diff = currentTime - n.startTime
            let jd = judgementFor(absDiff: abs(diff))
            noteStates[n.id] = .hit(jd)
            registerHit(judgement: jd, offsetMs: diff * 1000.0, midi: n.playableMidiNote, hand: n.hand, now: now)
            beginSustainIfNeeded(n)
        }
    }

    private func handlePlayNoteOn(playableMidi: Int, now: Double) {
        let notes = activeNotes
        let candidates = hitCandidates(in: notes, playableMidi: playableMidi)

        if let best = candidates.min(by: { abs($0.startTime - currentTime) < abs($1.startTime - currentTime) }) {
            let diff = currentTime - best.startTime
            let j = judgementFor(absDiff: abs(diff))
            noteStates[best.id] = .hit(j)
            registerHit(judgement: j, offsetMs: diff * 1000.0, midi: playableMidi, hand: best.hand, now: now)
            beginSustainIfNeeded(best)
        } else {
            // Wrong key pressed in Play Mode.
            // Ignore presses during the count-in, and harmless bounces / retriggers of a key
            // that was just scored correctly (within ~60 ms).
            if isCountingIn { return }
            if let last = lastHitWallTimeByMidi[playableMidi], now - last < 0.060 { return }
            registerWrongNote(now: now)
        }
    }

    private func registerWrongNote(now: Double) {
        wrongNotes += 1
        streak = 0
        stageMeter = max(0.05, stageMeter - 0.035)
        wrongNoteFlashAt = now
        floatingJudgement = FloatingJudgement(judgement: .miss, timingHint: "WRONG NOTE", createdAt: now, points: 0)
    }

    // MARK: - Sustain Holds

    private func beginSustainIfNeeded(_ note: PianoNote) {
        guard note.duration >= Self.sustainMinDuration else { return }
        sustainHolds[note.id] = SustainHold(midi: note.playableMidiNote, endTime: note.endTime)
    }

    private func updateSustainHolds(dt: Double) {
        guard !sustainHolds.isEmpty else { return }
        var heldCount = 0
        var finished: [UUID] = []
        for (id, hold) in sustainHolds {
            if currentTime >= hold.endTime {
                finished.append(id)
            } else if activePressedKeys.contains(hold.midi) {
                heldCount += 1
            }
        }
        for id in finished { sustainHolds.removeValue(forKey: id) }
        // Play Mode: +25 pts/sec per actively held sustain, scaled by the current multiplier.
        guard mode == .play, heldCount > 0, dt > 0 else { return }
        sustainBonusCarry += 25.0 * Double(heldCount) * Double(effectiveMultiplier) * dt * speedMultiplier
        if sustainBonusCarry >= 1 {
            let whole = Int(sustainBonusCarry)
            sustainBonusCarry -= Double(whole)
            sustainBonusPoints += whole
            score += whole
        }
    }

    /// Unhit notes of `playableMidi` inside the Good timing window around currentTime (binary-searched window).
    private func hitCandidates(in notes: [PianoNote], playableMidi: Int) -> [PianoNote] {
        var out: [PianoNote] = []
        let range = windowRange(notes, from: currentTime - Self.goodWindow, to: currentTime + Self.goodWindow, maxDuration: 0)
        for i in range {
            let n = notes[i]
            let st = noteStates[n.id]
            if (st == nil || st == .upcoming)
                && n.playableMidiNote == playableMidi
                && abs(n.startTime - currentTime) <= Self.goodWindow {
                out.append(n)
            }
        }
        return out
    }

    private func judgementFor(absDiff: Double) -> HitJudgement {
        if absDiff <= Self.perfectWindow { return .perfect }
        if absDiff <= Self.greatWindow { return .great }
        return .good
    }

    private func registerHit(judgement: HitJudgement, offsetMs: Double, midi: Int, hand: PianoHand, now: Double) {
        practiceAnyHit = true
        lastHitWallTimeByMidi[midi] = now
        streak += 1
        maxStreak = max(maxStreak, streak)
        let pts = judgement.basePoints * effectiveMultiplier
        score += pts
        timingOffsetsMs.append(offsetMs)

        switch judgement {
        case .perfect:
            perfectCount += 1
            stageMeter = min(1.0, stageMeter + 0.035)
            chargeBoost(0.045)
        case .great:
            greatCount += 1
            stageMeter = min(1.0, stageMeter + 0.022)
            chargeBoost(0.028)
        case .good:
            goodCount += 1
            stageMeter = min(1.0, stageMeter + 0.010)
        case .miss:
            break
        }

        let hint: String?
        if abs(offsetMs) < 18 { hint = nil }
        else { hint = offsetMs < 0 ? "EARLY" : "LATE" }

        floatingJudgement = FloatingJudgement(judgement: judgement, timingHint: hint, createdAt: now, points: pts)

        if streak == 10 || streak == 20 || streak == 30 || streak == 50 || streak == 100 {
            streakBannerText = "\(streak) NOTE STREAK!"
        }

        spawnHitEffects(midi: midi, hand: hand, now: now)
    }

    private func registerMiss(now: Double) {
        missCount += 1
        streak = 0
        stageMeter = max(0.04, stageMeter - 0.065)
        floatingJudgement = FloatingJudgement(judgement: .miss, timingHint: nil, createdAt: now, points: 0)
    }

    private func spawnHitEffects(midi: Int, hand: PianoHand, now: Double) {
        let layout = PianoGeometry.layout(for: midi)
        let color = PianoGeometry.noteColor(for: midi, hand: hand, stageBoost: isStageBoostActive)
        keyFlareIntensity[midi] = 1.0
        shockwaves.append(ShockwaveRing(x: layout.centerX, color: color, bornAt: now, duration: 0.42))

        trimShockwaves()
        let budget = max(0, Self.maxParticles - particles.count)
        for _ in 0..<min(14, budget) {
            let angle = Double.random(in: (-Double.pi * 0.92)...(-Double.pi * 0.08))
            let speed = Double.random(in: 0.10...0.34)
            particles.append(HitParticle(
                x: layout.centerX + Double.random(in: -0.008...0.008),
                y: 0,
                vx: cos(angle) * speed * 0.42,
                vy: sin(angle) * speed,
                size: Double.random(in: 2.5...6.5),
                color: Bool.random() ? color : .white,
                bornAt: now,
                lifetime: Double.random(in: 0.28...0.58)
            ))
        }
    }

    private func trimShockwaves() {
        if shockwaves.count > Self.maxShockwaves {
            shockwaves.removeFirst(shockwaves.count - Self.maxShockwaves)
        }
    }

    private func updateVisualEffects(now: Double, dt: Double) {
        if particles.isEmpty && shockwaves.isEmpty && keyFlareIntensity.isEmpty { return }
        particles = particles.compactMap { p in
            let age = now - p.bornAt
            guard age < p.lifetime else { return nil }
            var copy = p
            copy.x += p.vx * dt
            copy.y += p.vy * dt
            copy.vy += 0.55 * dt // subtle gravity
            return copy
        }
        shockwaves.removeAll { now - $0.bornAt > $0.duration }
        if particles.count > Self.maxParticles {
            particles.removeFirst(particles.count - Self.maxParticles)
        }
        trimShockwaves()
        for (k, v) in keyFlareIntensity {
            let next = v - dt * 3.8
            if next <= 0.01 { keyFlareIntensity.removeValue(forKey: k) }
            else { keyFlareIntensity[k] = next }
        }
    }

    private func finishSong() {
        flushActivePlayTime()
        cancelCountIn()
        isPlaying = false
        isFinished = true
        silenceListenPlayback()
        bleManager?.resetAllKeyLights()
        PianoAudioEngine.shared.stopAll()
        // Listen mode is a demo — never record a score for it.
        if mode == .listen { return }
        if mode == .play {
            CrowdAudioEngine.shared.playReaction(stars: starRating)
        } else if mode == .practice {
            CrowdAudioEngine.shared.playPracticeChime()
        }
        if let song {
            bandProfile?.recordCompletedSession(
                songId: song.id,
                songTitle: song.title,
                mode: mode,
                accuracy: accuracy,
                score: score,
                notesHit: perfectCount + greatCount + goodCount,
                maxStreak: maxStreak,
                durationSeconds: currentTime
            )
            // Only Play Mode writes the song's high score / stars / best accuracy.
            // Practice Mode is encouraging feedback only and never touches Play Mode records.
            if mode == .play {
                let record = SongHighScore(
                    bestScore: score,
                    bestAccuracy: accuracy,
                    bestStars: starRating,
                    bestGrade: grade,
                    maxStreak: maxStreak
                )
                if let store = profileStore {
                    let targetProfileId = activeVersusPlayer?.id ?? store.activeProfileId
                    lastRecordOutcome = store.recordScore(profileId: targetProfileId, songId: song.id, score: record)
                    highScores = store.activeHighScores
                } else {
                    HighScoreStore.save(songId: song.id, score: record)
                    highScores = HighScoreStore.loadAll()
                }
            }
            // Career gig progress is earned in Play Mode only (Career Practice / Listen never clears a gig).
            if activeCareerVenue != nil && mode == .play {
                lastCareerOutcome = careerManager?.recordCompletion(
                    songId: song.id,
                    stars: starRating,
                    score: score,
                    accuracy: accuracy
                )
            }
        }
    }

    private func clampTo61(_ midi: Int) -> Int {
        var n = midi
        while n < PianoGeometry.minMidi { n += 12 }
        while n > PianoGeometry.maxMidi { n -= 12 }
        return n
    }

    // MARK: - Demo State Loader for Screenshot Verification

    func loadDemoState(screen: String) {
        let now = Date().timeIntervalSinceReferenceDate
        demoHeld = true
        let demoSong = BuiltInSongs.furElise(inAMajor: false)

        switch screen {
        case "play":
            song = demoSong
            mode = .play
            isPlaying = true
            isPaused = false
            isFinished = false
            currentTime = 5.65
            score = 18_450
            streak = 34
            maxStreak = 34
            stageBoost = 0.78
            isStageBoostActive = false
            stageMeter = 0.84
            perfectCount = 28
            greatCount = 5
            goodCount = 1
            missCount = 0
            timingOffsetsMs = [-8, 12, -5, 4, 15, -10]
            for n in demoSong.notes where n.startTime < currentTime - 0.05 {
                noteStates[n.id] = .hit(.perfect)
            }
            activePressedKeys = [69, 45, 52]
            floatingJudgement = FloatingJudgement(judgement: .perfect, timingHint: nil, createdAt: now - 0.05, points: 400)
            streakBannerText = "30 NOTE STREAK!"
            spawnHitEffects(midi: 69, hand: .right, now: now - 0.08)
            spawnHitEffects(midi: 45, hand: .left, now: now - 0.06)
            spawnHitEffects(midi: 52, hand: .left, now: now - 0.05)
            updateVisualEffects(now: now, dt: 0.06)

        case "practice", "sheet":
            let rawDemo = BuiltInSongs.waltzInCSharpMinor()
            song = Song(
                id: rawDemo.id,
                title: rawDemo.title,
                artist: rawDemo.artist,
                difficulty: rawDemo.difficulty,
                bpm: rawDemo.bpm,
                notes: FingeringAssigner.assign(to: rawDemo.notes),
                isImported: rawDemo.isImported,
                accentHex: rawDemo.accentHex,
                genre: rawDemo.genre,
                featured: rawDemo.featured,
                supportsAMajorToggle: rawDemo.supportsAMajorToggle,
                bundleFilename: rawDemo.bundleFilename,
                metadataDuration: rawDemo.metadataDuration,
                metadataNoteCount: rawDemo.metadataNoteCount
            )
            mode = .practice
            practiceDifficulty = .hard
            handFilter = .both
            showFingerGuides = true
            displayStyle = (screen == "sheet") ? .sheet : .hero
            isPlaying = true
            isPaused = false
            isFinished = false
            // Pause on a rich two-hand chord from activeNotes
            cachedActiveNotesValid = false
            cachedPassage = nil
            let demoActive = activeNotes
            if let target = demoActive.first(where: { $0.startTime > 3.0 }) {
                currentTime = target.startTime
                let chord = demoActive.filter { abs($0.startTime - target.startTime) <= 0.06 }
                waitingGroupIds = Set(chord.map(\.id))
                waitingNotes = Set(chord.map(\.playableMidiNote))
                for n in demoActive where n.startTime < currentTime - 0.06 {
                    noteStates[n.id] = .hit(.perfect)
                }
                for n in chord { noteStates[n.id] = .waiting }
                isWaitingForInput = true
            }
            score = 6_200
            streak = 18
            maxStreak = 18
            stageMeter = 0.72
            perfectCount = 18

        case "results":
            song = BuiltInSongs.hungarianRhapsodyNo2()
            mode = .play
            isPlaying = false
            isPaused = false
            isFinished = true
            score = 48_925
            streak = 62
            maxStreak = 62
            stageMeter = 0.94
            perfectCount = 96
            greatCount = 14
            goodCount = 4
            missCount = 2
            timingOffsetsMs = [-6, 9, -4, 11, -2, 7]

        default:
            demoHeld = false
        }
    }
}

