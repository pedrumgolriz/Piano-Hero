import Foundation
import SwiftUI

// MARK: - Learning Mode Curriculum (Units → Lessons → interactive Steps → Bridge Song)

/// One key to press in a lesson step, with the hand and finger (1 = Thumb ... 5 = Pinky) to use.
struct LessonTarget: Hashable {
    let midi: Int
    let hand: PianoHand
    let finger: Int

    init(_ midi: Int, _ hand: PianoHand, _ finger: Int) {
        self.midi = midi
        self.hand = hand
        self.finger = finger
    }

    var cue: HandGuideCue { HandGuideCue(hand: hand, finger: finger, midiNote: midi) }
    var noteName: String { PianoGeometry.noteName(for: midi) }
}

/// One interactive step: press the target key(s). Chords list several targets that must be held together.
struct LessonStep: Identifiable, Hashable {
    let id: Int
    let tip: String
    let targets: [LessonTarget]
    /// Optional phrase to play when the learner taps Demo (defaults to this step's targets).
    var demoPhrase: [[LessonTarget]] = []

    var isChord: Bool { targets.count > 1 }
}

struct LearningBridgeSong: Hashable {
    let songId: String
    let title: String
    let tier: PracticeDifficulty
    let detail: String
}

struct LearningLesson: Identifiable, Hashable {
    let id: String
    let number: Int
    let title: String
    let summary: String
    let icon: String
    let steps: [LessonStep]
    /// Show the live mini Grand Staff by default (Unit 5 reading lesson).
    var showsStaffByDefault: Bool = false
}

struct LearningUnit: Identifiable, Hashable {
    let id: String
    let number: Int
    let title: String
    let subtitle: String
    let accentHex: (Double, Double, Double)
    let lessons: [LearningLesson]
    let bridge: LearningBridgeSong

    var accent: Color { Color(red: accentHex.0, green: accentHex.1, blue: accentHex.2) }

    static func == (lhs: LearningUnit, rhs: LearningUnit) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum LearningCurriculum {
    // MIDI pitches used by the lessons
    // C3 = 48, D3 = 50, E3 = 52, F3 = 53, G3 = 55, A3 = 57, B3 = 59
    // C4 = 60, D4 = 62, E4 = 64, F4 = 65, G4 = 67, A4 = 69, B4 = 71, C5 = 72

    private static func rh(_ midi: Int, _ finger: Int) -> LessonTarget { LessonTarget(midi, .right, finger) }
    private static func lh(_ midi: Int, _ finger: Int) -> LessonTarget { LessonTarget(midi, .left, finger) }

    private static func steps(_ items: [(String, [LessonTarget])]) -> [LessonStep] {
        items.enumerated().map { LessonStep(id: $0.offset, tip: $0.element.0, targets: $0.element.1) }
    }

    static let units: [LearningUnit] = [
        unit1, unit2, unit3, unit4, unit5
    ]

    static var allLessons: [LearningLesson] { units.flatMap(\.lessons) }

    static func unit(containing lessonId: String) -> LearningUnit? {
        units.first { $0.lessons.contains { $0.id == lessonId } }
    }

    static func lesson(id: String) -> LearningLesson? {
        allLessons.first { $0.id == id }
    }

    static func nextLesson(after lessonId: String) -> LearningLesson? {
        let all = allLessons
        guard let idx = all.firstIndex(where: { $0.id == lessonId }), idx + 1 < all.count else { return nil }
        return all[idx + 1]
    }

    // MARK: Unit 1 — Piano Basics & Right Hand

    private static let unit1 = LearningUnit(
        id: "unit-1",
        number: 1,
        title: "Piano Basics & Right Hand",
        subtitle: "Find Middle C, meet your five fingers, play your first melody.",
        accentHex: (0.16, 0.88, 1.00),
        lessons: [
            LearningLesson(
                id: "lesson-1-middle-c",
                number: 1,
                title: "Meet Middle C & Your 5 Fingers",
                summary: "Middle C sits just left of the two black keys. Rest fingers 1–5 on C–D–E–F–G.",
                icon: "hand.point.up.left.fill",
                steps: steps([
                    ("Find Middle C (C4): it's the white key just to the LEFT of the two black keys in the middle. Press it with your Right Hand thumb (1).", [rh(60, 1)]),
                    ("Rest your index finger (2) on D4, the white key between the two black keys. Press it.", [rh(62, 2)]),
                    ("Middle finger (3) goes on E4, just right of the two black keys. Press it.", [rh(64, 3)]),
                    ("Ring finger (4) goes on F4, just left of the three black keys. Press it.", [rh(65, 4)]),
                    ("Pinky (5) goes on G4. Your Right Hand is now in C Position: 1–2–3–4–5 on C–D–E–F–G!", [rh(67, 5)]),
                    ("Now come back down: ring finger (4) on F4.", [rh(65, 4)]),
                    ("Middle finger (3) on E4.", [rh(64, 3)]),
                    ("Index finger (2) on D4.", [rh(62, 2)]),
                    ("And thumb (1) back home on Middle C.", [rh(60, 1)])
                ])
            ),
            LearningLesson(
                id: "lesson-2-rh-stepping",
                number: 2,
                title: "Right Hand Stepping (C–D–E–F–G)",
                summary: "Walk up and down, then skip C–E–G to build finger independence.",
                icon: "figure.walk",
                steps: steps([
                    ("Walk up: thumb (1) on C4.", [rh(60, 1)]),
                    ("Step up to D4 with finger 2.", [rh(62, 2)]),
                    ("Step up to E4 with finger 3.", [rh(64, 3)]),
                    ("Step up to F4 with finger 4.", [rh(65, 4)]),
                    ("Top of the climb: G4 with your pinky (5)!", [rh(67, 5)]),
                    ("Walk back down: F4, finger 4.", [rh(65, 4)]),
                    ("E4, finger 3.", [rh(64, 3)]),
                    ("D4, finger 2.", [rh(62, 2)]),
                    ("C4, thumb (1).", [rh(60, 1)]),
                    ("Now skip! Thumb (1) on C4.", [rh(60, 1)]),
                    ("Skip over D to E4 with finger 3.", [rh(64, 3)]),
                    ("Skip again to G4 with your pinky (5).", [rh(67, 5)]),
                    ("Skip back to E4, finger 3.", [rh(64, 3)]),
                    ("And home to C4, thumb (1). Great skipping!", [rh(60, 1)])
                ])
            ),
            LearningLesson(
                id: "lesson-3-ode-to-joy",
                number: 3,
                title: "First Melody: Ode to Joy",
                summary: "Play Beethoven's famous melody with only Right Hand fingers 1–5.",
                icon: "music.note",
                steps: steps([
                    ("Ode to Joy! Start with finger 3 on E4.", [rh(64, 3)]),
                    ("Again, finger 3 on E4.", [rh(64, 3)]),
                    ("Finger 4 on F4.", [rh(65, 4)]),
                    ("Pinky (5) on G4.", [rh(67, 5)]),
                    ("Pinky (5) on G4 again.", [rh(67, 5)]),
                    ("Finger 4 on F4.", [rh(65, 4)]),
                    ("Finger 3 on E4.", [rh(64, 3)]),
                    ("Finger 2 on D4.", [rh(62, 2)]),
                    ("Thumb (1) on C4.", [rh(60, 1)]),
                    ("Thumb (1) on C4 again.", [rh(60, 1)]),
                    ("Finger 2 on D4.", [rh(62, 2)]),
                    ("Finger 3 on E4.", [rh(64, 3)]),
                    ("Finger 3 on E4.", [rh(64, 3)]),
                    ("Finger 2 on D4.", [rh(62, 2)]),
                    ("Finger 2 on D4 — hold it a little longer. You played Ode to Joy!", [rh(62, 2)])
                ])
            )
        ],
        bridge: LearningBridgeSong(songId: "builtin-twinkle", title: "Twinkle Twinkle Little Star", tier: .easy, detail: "Practice Mode • Easy • Right Hand")
    )

    // MARK: Unit 2 — Left Hand & Bass Foundations

    private static let unit2 = LearningUnit(
        id: "unit-2",
        number: 2,
        title: "Left Hand & Bass Foundations",
        subtitle: "Left Hand C Position, steady bass lines, and passing between hands.",
        accentHex: (1.00, 0.60, 0.12),
        lessons: [
            LearningLesson(
                id: "lesson-4-lh-c-position",
                number: 4,
                title: "Left Hand C Position (C3–G3)",
                summary: "Pinky (5) on C3 up to Thumb (1) on G3 — the mirror of your Right Hand.",
                icon: "hand.raised.fill",
                steps: steps([
                    ("Left Hand time! Put your pinky (5) on C3, one octave below Middle C. Press it.", [lh(48, 5)]),
                    ("Ring finger (4) on D3.", [lh(50, 4)]),
                    ("Middle finger (3) on E3.", [lh(52, 3)]),
                    ("Index finger (2) on F3.", [lh(53, 2)]),
                    ("Thumb (1) on G3. That's Left Hand C Position: 5–4–3–2–1 on C–D–E–F–G.", [lh(55, 1)]),
                    ("Back down: index finger (2) on F3.", [lh(53, 2)]),
                    ("Middle finger (3) on E3.", [lh(52, 3)]),
                    ("Ring finger (4) on D3.", [lh(50, 4)]),
                    ("Pinky (5) back on C3.", [lh(48, 5)])
                ])
            ),
            LearningLesson(
                id: "lesson-5-steady-bass",
                number: 5,
                title: "Steady Bass Lines",
                summary: "The classic C–G–A–F–G–C bass pattern used in hundreds of songs.",
                icon: "waveform",
                steps: steps([
                    ("Start the bass pattern: pinky (5) on C3.", [lh(48, 5)]),
                    ("Thumb (1) jumps up to G3.", [lh(55, 1)]),
                    ("Reach one key higher: thumb (1) on A3.", [lh(57, 1)]),
                    ("Index finger (2) on F3.", [lh(53, 2)]),
                    ("Thumb (1) on G3.", [lh(55, 1)]),
                    ("Pinky (5) back home on C3. That's the pattern — play it again!", [lh(48, 5)]),
                    ("Pinky (5) on C3.", [lh(48, 5)]),
                    ("Thumb (1) on G3.", [lh(55, 1)]),
                    ("Thumb (1) on A3.", [lh(57, 1)]),
                    ("Index finger (2) on F3.", [lh(53, 2)]),
                    ("Thumb (1) on G3.", [lh(55, 1)]),
                    ("Pinky (5) on C3. Steady and strong!", [lh(48, 5)])
                ])
            ),
            LearningLesson(
                id: "lesson-6-hand-passing",
                number: 6,
                title: "Hand-to-Hand Passing",
                summary: "Alternate short Left Hand and Right Hand phrases smoothly.",
                icon: "arrow.left.arrow.right",
                steps: steps([
                    ("Left Hand starts: pinky (5) on C3.", [lh(48, 5)]),
                    ("Left Hand: middle finger (3) on E3.", [lh(52, 3)]),
                    ("Left Hand: thumb (1) on G3.", [lh(55, 1)]),
                    ("Pass to the Right Hand! Thumb (1) on Middle C (C4).", [rh(60, 1)]),
                    ("Right Hand: middle finger (3) on E4.", [rh(64, 3)]),
                    ("Right Hand: pinky (5) on G4.", [rh(67, 5)]),
                    ("Pass back to the Left Hand: thumb (1) on G3.", [lh(55, 1)]),
                    ("Left Hand: middle finger (3) on E3.", [lh(52, 3)]),
                    ("Left Hand: pinky (5) on C3.", [lh(48, 5)]),
                    ("Right Hand answers: pinky (5) on G4.", [rh(67, 5)]),
                    ("Right Hand: middle finger (3) on E4.", [rh(64, 3)]),
                    ("Right Hand: thumb (1) on C4. Smooth passing!", [rh(60, 1)])
                ])
            )
        ],
        bridge: LearningBridgeSong(songId: "pachelbel-canon-in-d", title: "Canon in D Major", tier: .easy, detail: "Practice Mode • Easy • Right Hand")
    )

    // MARK: Unit 3 — Playing Both Hands Together

    private static let unit3 = LearningUnit(
        id: "unit-3",
        number: 3,
        title: "Playing Both Hands Together",
        subtitle: "Mirror motion, then melody in the right hand with bass in the left.",
        accentHex: (0.62, 0.42, 1.00),
        lessons: [
            LearningLesson(
                id: "lesson-7-mirror-motion",
                number: 7,
                title: "Mirror Motion (Both Hands)",
                summary: "Play C–D–E–F–G with both hands at the same time, moving like a mirror.",
                icon: "hands.clap.fill",
                steps: steps([
                    ("Both thumbs together! Left thumb (1) on G3 and Right thumb (1) on C4.", [lh(55, 1), rh(60, 1)]),
                    ("Both index fingers (2): Left on F3, Right on D4.", [lh(53, 2), rh(62, 2)]),
                    ("Both middle fingers (3): Left on E3, Right on E4.", [lh(52, 3), rh(64, 3)]),
                    ("Both ring fingers (4): Left on D3, Right on F4.", [lh(50, 4), rh(65, 4)]),
                    ("Both pinkies (5): Left on C3, Right on G4.", [lh(48, 5), rh(67, 5)]),
                    ("Mirror back: ring fingers (4), Left D3 + Right F4.", [lh(50, 4), rh(65, 4)]),
                    ("Middle fingers (3), Left E3 + Right E4.", [lh(52, 3), rh(64, 3)]),
                    ("Index fingers (2), Left F3 + Right D4.", [lh(53, 2), rh(62, 2)]),
                    ("Thumbs (1), Left G3 + Right C4. Beautiful mirror motion!", [lh(55, 1), rh(60, 1)])
                ])
            ),
            LearningLesson(
                id: "lesson-8-melody-bass",
                number: 8,
                title: "Melody + Bass (Twinkle Phrase)",
                summary: "Right Hand plays Twinkle while the Left Hand adds steady bass notes.",
                icon: "music.note.list",
                steps: steps([
                    ("Start together: Left pinky (5) on C3 + Right thumb (1) on C4.", [lh(48, 5), rh(60, 1)]),
                    ("Right Hand alone: thumb (1) on C4 again.", [rh(60, 1)]),
                    ("Left thumb (1) on G3 + Right pinky (5) on G4.", [lh(55, 1), rh(67, 5)]),
                    ("Right Hand alone: pinky (5) on G4 again.", [rh(67, 5)]),
                    ("Left thumb (1) on A3 + Right pinky (5) on A4.", [lh(57, 1), rh(69, 5)]),
                    ("Right Hand alone: pinky (5) on A4 again.", [rh(69, 5)]),
                    ("Left thumb (1) on G3 + Right pinky (5) on G4. Hold it!", [lh(55, 1), rh(67, 5)]),
                    ("Left index (2) on F3 + Right ring finger (4) on F4.", [lh(53, 2), rh(65, 4)]),
                    ("Right Hand alone: ring finger (4) on F4.", [rh(65, 4)]),
                    ("Left middle (3) on E3 + Right middle finger (3) on E4.", [lh(52, 3), rh(64, 3)]),
                    ("Right Hand alone: middle finger (3) on E4.", [rh(64, 3)]),
                    ("Left ring (4) on D3 + Right index finger (2) on D4.", [lh(50, 4), rh(62, 2)]),
                    ("Right Hand alone: index finger (2) on D4.", [rh(62, 2)]),
                    ("Finish together: Left pinky (5) on C3 + Right thumb (1) on C4. Twinkle!", [lh(48, 5), rh(60, 1)])
                ])
            )
        ],
        bridge: LearningBridgeSong(songId: "builtin-twinkle", title: "Twinkle Twinkle Little Star", tier: .medium, detail: "Practice Mode • Medium • Both Hands")
    )

    // MARK: Unit 4 — Essential Chords

    private static let unit4 = LearningUnit(
        id: "unit-4",
        number: 4,
        title: "Essential Chords",
        subtitle: "C and G major chords, then the famous 4-chord pop progression.",
        accentHex: (0.22, 0.94, 0.60),
        lessons: [
            LearningLesson(
                id: "lesson-9-c-g-chords",
                number: 9,
                title: "C Major & G Major Chords",
                summary: "Press three keys together with fingers 1–3–5. All three must be held at once!",
                icon: "square.stack.3d.up.fill",
                steps: steps([
                    ("Build C Major one note at a time: thumb (1) on C4.", [rh(60, 1)]),
                    ("Middle finger (3) on E4.", [rh(64, 3)]),
                    ("Pinky (5) on G4.", [rh(67, 5)]),
                    ("Now press all three together: C4 + E4 + G4 with fingers 1, 3 and 5. Hold them all down!", [rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("C Major again — all three keys together.", [rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("G Major next. Thumb (1) on G3.", [rh(55, 1)]),
                    ("Middle finger (3) on B3.", [rh(59, 3)]),
                    ("Pinky (5) on D4.", [rh(62, 5)]),
                    ("Press G Major together: G3 + B3 + D4 with fingers 1, 3 and 5.", [rh(55, 1), rh(59, 3), rh(62, 5)]),
                    ("Back to C Major: C4 + E4 + G4 together.", [rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("And G Major once more: G3 + B3 + D4 together!", [rh(55, 1), rh(59, 3), rh(62, 5)])
                ])
            ),
            LearningLesson(
                id: "lesson-10-four-chord-pop",
                number: 10,
                title: "The 4-Chord Pop Progression (C – G – Am – F)",
                summary: "Play C, G, Am and F with the Right Hand, then add Left Hand bass roots.",
                icon: "guitars.fill",
                steps: steps([
                    ("C Major: C4 + E4 + G4 with Right Hand 1–3–5.", [rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("G Major: G3 + B3 + D4 with Right Hand 1–3–5.", [rh(55, 1), rh(59, 3), rh(62, 5)]),
                    ("A Minor: A3 + C4 + E4 with Right Hand 1–3–5.", [rh(57, 1), rh(60, 3), rh(64, 5)]),
                    ("F Major: F3 + A3 + C4 with Right Hand 1–3–5.", [rh(53, 1), rh(57, 3), rh(60, 5)]),
                    ("Once more around: C Major.", [rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("G Major.", [rh(55, 1), rh(59, 3), rh(62, 5)]),
                    ("A Minor.", [rh(57, 1), rh(60, 3), rh(64, 5)]),
                    ("F Major.", [rh(53, 1), rh(57, 3), rh(60, 5)]),
                    ("Now add the bass! Left pinky (5) on C3 + Right Hand C Major.", [lh(48, 5), rh(60, 1), rh(64, 3), rh(67, 5)]),
                    ("Left thumb (1) on G3 + Right Hand G Major.", [lh(55, 1), rh(59, 3), rh(62, 5)]),
                    ("Left thumb (1) on A3 + Right Hand A Minor (C4 + E4).", [lh(57, 1), rh(60, 3), rh(64, 5)]),
                    ("Left index (2) on F3 + Right Hand F Major (A3 + C4).", [lh(53, 2), rh(57, 3), rh(60, 5)]),
                    ("Finish on C: Left pinky (5) on C3 + Right Hand C Major. You're playing pop piano!", [lh(48, 5), rh(60, 1), rh(64, 3), rh(67, 5)])
                ])
            )
        ],
        bridge: LearningBridgeSong(songId: "beethoven-moonlight-1", title: "Moonlight Sonata (Mvt. 1)", tier: .easy, detail: "Practice Mode • Easy • Right Hand")
    )

    // MARK: Unit 5 — Moving Across the Keyboard & Reading Music

    private static let unit5 = LearningUnit(
        id: "unit-5",
        number: 5,
        title: "Moving Across the Keyboard & Reading Music",
        subtitle: "Thumb-under on the C Major scale, then read the Grand Staff.",
        accentHex: (1.00, 0.78, 0.16),
        lessons: [
            LearningLesson(
                id: "lesson-11-thumb-under",
                number: 11,
                title: "Thumb-Under Technique (C Major Scale)",
                summary: "Play 1–2–3, tuck your thumb under to F, then 2–3–4–5 up to C5.",
                icon: "arrow.turn.right.up",
                steps: steps([
                    ("C Major scale: thumb (1) on C4.", [rh(60, 1)]),
                    ("Index finger (2) on D4.", [rh(62, 2)]),
                    ("Middle finger (3) on E4.", [rh(64, 3)]),
                    ("Thumb-under! Tuck your thumb (1) smoothly under your middle finger to reach F4.", [rh(65, 1)]),
                    ("Index finger (2) on G4.", [rh(67, 2)]),
                    ("Middle finger (3) on A4.", [rh(69, 3)]),
                    ("Ring finger (4) on B4.", [rh(71, 4)]),
                    ("Pinky (5) on C5 — a full octave!", [rh(72, 5)]),
                    ("Coming down: ring finger (4) on B4.", [rh(71, 4)]),
                    ("Middle finger (3) on A4.", [rh(69, 3)]),
                    ("Index finger (2) on G4.", [rh(67, 2)]),
                    ("Thumb (1) on F4.", [rh(65, 1)]),
                    ("Cross over! Bring your middle finger (3) over your thumb onto E4.", [rh(64, 3)]),
                    ("Index finger (2) on D4.", [rh(62, 2)]),
                    ("Thumb (1) back home on C4. You can play beyond five keys now!", [rh(60, 1)])
                ])
            ),
            LearningLesson(
                id: "lesson-12-grand-staff",
                number: 12,
                title: "Reading the Grand Staff",
                summary: "Watch notes appear on the treble and bass staves and match them on the keys.",
                icon: "music.quarternote.3",
                steps: steps([
                    ("The top staff is the TREBLE clef — usually your Right Hand. This note sits on the first ledger line below it: Middle C. Thumb (1) on C4.", [rh(60, 1)]),
                    ("Treble: the note in the space just below the staff is D4. Index finger (2).", [rh(62, 2)]),
                    ("Treble: the note on the bottom line is E4. Middle finger (3).", [rh(64, 3)]),
                    ("Treble: the note in the first space is F4. Ring finger (4).", [rh(65, 4)]),
                    ("Treble: the note on the second line is G4. Pinky (5).", [rh(67, 5)]),
                    ("The bottom staff is the BASS clef — usually your Left Hand. This note sits in the second space from the bottom: C3. Left pinky (5).", [lh(48, 5)]),
                    ("Bass: the note on the middle line is D3. Left ring finger (4).", [lh(50, 4)]),
                    ("Bass: the note in the second space from the top is E3. Left middle finger (3).", [lh(52, 3)]),
                    ("Bass: the note on the second line from the top is F3. Left index finger (2).", [lh(53, 2)]),
                    ("Bass: the note in the top space is G3. Left thumb (1).", [lh(55, 1)]),
                    ("Both staves together: Middle C on the treble ledger line + C3 on the bass staff. Left pinky (5) + Right thumb (1)!", [lh(48, 5), rh(60, 1)]),
                    ("Read and play: Left thumb (1) on G3 + Right pinky (5) on G4.", [lh(55, 1), rh(67, 5)]),
                    ("Final chord: C Major in the Right Hand, C3 in the Left. Read it, then play it!", [lh(48, 5), rh(60, 1), rh(64, 3), rh(67, 5)])
                ]),
                showsStaffByDefault: true
            )
        ],
        bridge: LearningBridgeSong(songId: "builtin-fur-elise", title: "Für Elise", tier: .medium, detail: "Practice Mode • Medium • Both Hands")
    )
}

// MARK: - Persisted Lesson Progress

@MainActor
final class LearningProgressStore: ObservableObject {
    static let completedKey = "PianoHero.Learning.CompletedLessons"

    @Published private(set) var completedLessonIds: Set<String>
    private var profileId: UUID?

    private var activeStorageKey: String {
        profileId.map { PlayerProfileStore.learningStorageKey(for: $0) } ?? Self.completedKey
    }

    init(profileId: UUID? = nil) {
        self.profileId = profileId
        let key = profileId.map { PlayerProfileStore.learningStorageKey(for: $0) } ?? Self.completedKey
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        completedLessonIds = Set(saved)
    }

    func switchProfile(to id: UUID) {
        profileId = id
        let key = PlayerProfileStore.learningStorageKey(for: id)
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        completedLessonIds = Set(saved)
    }

    static func completedCount(for profileId: UUID) -> Int {
        let key = PlayerProfileStore.learningStorageKey(for: profileId)
        let saved = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        return LearningCurriculum.allLessons.filter { saved.contains($0.id) }.count
    }

    func isCompleted(_ lessonId: String) -> Bool {
        completedLessonIds.contains(lessonId)
    }

    func markCompleted(_ lessonId: String) {
        guard !completedLessonIds.contains(lessonId) else { return }
        completedLessonIds.insert(lessonId)
        UserDefaults.standard.set(Array(completedLessonIds).sorted(), forKey: activeStorageKey)
    }

    /// Lessons unlock in order: the first lesson is always open, each next one opens when the previous is completed.
    func isUnlocked(_ lesson: LearningLesson) -> Bool {
        let all = LearningCurriculum.allLessons
        guard let idx = all.firstIndex(where: { $0.id == lesson.id }) else { return false }
        if idx == 0 { return true }
        return completedLessonIds.contains(all[idx - 1].id) || completedLessonIds.contains(lesson.id)
    }

    func isUnitUnlocked(_ unit: LearningUnit) -> Bool {
        guard let first = unit.lessons.first else { return false }
        return isUnlocked(first)
    }

    var completedCount: Int {
        LearningCurriculum.allLessons.filter { completedLessonIds.contains($0.id) }.count
    }

    var totalCount: Int { LearningCurriculum.allLessons.count }

    /// First unlocked lesson that isn't completed yet (or the last lesson if everything is done).
    var nextLessonToPlay: LearningLesson? {
        let all = LearningCurriculum.allLessons
        return all.first { isUnlocked($0) && !completedLessonIds.contains($0.id) } ?? all.last
    }

    func resetProgress() {
        completedLessonIds.removeAll()
        UserDefaults.standard.removeObject(forKey: activeStorageKey)
    }
}
