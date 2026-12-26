import Foundation

// MARK: - Automatic Piano Fingering Engine (1 = Thumb ... 5 = Pinky)

enum FingeringAssigner {
    private static let chordWindow: Double = 0.040

    /// Returns a copy of `notes` with realistic, beginner-friendly piano fingerings (1...5)
    /// assigned independently for Right Hand and Left Hand. Fast O(N) pass.
    static func assign(to notes: [PianoNote]) -> [PianoNote] {
        guard !notes.isEmpty else { return notes }

        var assignedFingers = [Int?](repeating: nil, count: notes.count)

        let rightIndices = notes.indices.filter { notes[$0].hand == .right }
        let leftIndices = notes.indices.filter { notes[$0].hand == .left }

        assignHand(indices: rightIndices, notes: notes, isRightHand: true, output: &assignedFingers)
        assignHand(indices: leftIndices, notes: notes, isRightHand: false, output: &assignedFingers)

        return notes.indices.map { i in
            let n = notes[i]
            let f = assignedFingers[i] ?? n.finger ?? 1
            return PianoNote(
                id: n.id,
                midiNote: n.midiNote,
                startTime: n.startTime,
                duration: n.duration,
                velocity: n.velocity,
                hand: n.hand,
                finger: max(1, min(5, f))
            )
        }
    }

    // MARK: - Diatonic (White-Key) Step Mapping

    /// Maps a MIDI pitch to a continuous diatonic index (C0 = 0, D0 = 1, ..., C4 = 28, ...).
    /// Black keys share their lower neighbor's diatonic step so 5-finger spans feel natural.
    static func diatonicIndex(for midi: Int) -> Int {
        let octave = midi / 12
        let pc = ((midi % 12) + 12) % 12
        let step: Int
        switch pc {
        case 0, 1: step = 0 // C, C#
        case 2, 3: step = 1 // D, D#
        case 4:    step = 2 // E
        case 5, 6: step = 3 // F, F#
        case 7, 8: step = 4 // G, G#
        case 9, 10: step = 5 // A, A#
        default:   step = 6 // B
        }
        return octave * 7 + step
    }

    // MARK: - Per-Hand Assignment

    private static func assignHand(
        indices: [Int],
        notes: [PianoNote],
        isRightHand: Bool,
        output: inout [Int?]
    ) {
        guard !indices.isEmpty else { return }

        // Sort indices chronologically (then pitch ascending for simultaneous notes)
        let sorted = indices.sorted { a, b in
            let na = notes[a], nb = notes[b]
            if abs(na.startTime - nb.startTime) > 0.0001 {
                return na.startTime < nb.startTime
            }
            return na.playableMidiNote < nb.playableMidiNote
        }

        // Group simultaneous notes within chordWindow (40ms)
        var groups: [[Int]] = []
        var currentGroup: [Int] = [sorted[0]]
        var groupStart = notes[sorted[0]].startTime

        for idx in sorted.dropFirst() {
            let t = notes[idx].startTime
            if t - groupStart <= chordWindow {
                currentGroup.append(idx)
            } else {
                groups.append(currentGroup)
                currentGroup = [idx]
                groupStart = t
            }
        }
        groups.append(currentGroup)

        // Track virtual thumb anchor in diatonic steps:
        // RH: finger 1 sits at thumbDiatonic, finger 5 at thumbDiatonic + 4
        // LH: finger 1 sits at thumbDiatonic, finger 5 at thumbDiatonic - 4
        let firstMidi = notes[groups[0][0]].playableMidiNote
        let firstDiatonic = diatonicIndex(for: firstMidi)
        var thumbDiatonic = isRightHand ? firstDiatonic : firstDiatonic + 2
        var prevMidi: Int? = nil
        var prevFinger: Int? = nil
        var prevTime: Double = -10.0

        for group in groups {
            let time = notes[group[0]].startTime
            let gap = time - prevTime

            if group.count >= 2 {
                // Sort pitches ascending within the chord
                let ordered = group.sorted { notes[$0].playableMidiNote < notes[$1].playableMidiNote }
                let pitches = ordered.map { notes[$0].playableMidiNote }
                let fingers = chordFingers(pitches: pitches, isRightHand: isRightHand)

                for (i, noteIdx) in ordered.enumerated() {
                    output[noteIdx] = fingers[i]
                }

                // Update anchor from chord's thumb/pinky bounds
                if isRightHand {
                    thumbDiatonic = diatonicIndex(for: pitches.first!)
                    prevMidi = pitches.last!
                    prevFinger = fingers.last!
                } else {
                    thumbDiatonic = diatonicIndex(for: pitches.last!)
                    prevMidi = pitches.first!
                    prevFinger = fingers.first!
                }
                prevTime = time
            } else {
                let idx = group[0]
                let midi = notes[idx].playableMidiNote
                let d = diatonicIndex(for: midi)
                let finger: Int

                // Reset hand position comfortably after long phrase rests
                if gap > 2.2 {
                    thumbDiatonic = isRightHand ? max(0, d - 1) : d + 1
                    prevMidi = nil
                    prevFinger = nil
                }

                if let pm = prevMidi, let pf = prevFinger, pm == midi, gap < 1.5 {
                    // Repeated pitch uses same finger
                    finger = pf
                } else if isRightHand {
                    let step = d - thumbDiatonic
                    if step >= 0 && step <= 4 {
                        finger = step + 1
                    } else if step > 4 {
                        let semitoneJump = prevMidi.map { midi - $0 } ?? 99
                        if semitoneJump > 0 && semitoneJump <= 3 && (prevFinger ?? 0) >= 3 {
                            // Natural ascending scale thumb-under crossing (3->1 or 4->1)
                            finger = 1
                            thumbDiatonic = d
                        } else {
                            // Shift hand up so note lands on pinky (5) or ring (4)
                            thumbDiatonic = d - 4
                            finger = 5
                        }
                    } else {
                        // step < 0 (descending below thumb)
                        let semitoneDrop = prevMidi.map { $0 - midi } ?? 99
                        if semitoneDrop > 0 && semitoneDrop <= 3 && prevFinger == 1 {
                            // Natural descending finger-over crossing (1->3)
                            finger = 3
                            thumbDiatonic = d - 2
                        } else {
                            // Shift hand down so note lands on thumb (1)
                            thumbDiatonic = d
                            finger = 1
                        }
                    }
                } else {
                    // Left Hand mirror: thumb (1) is highest, pinky (5) is lowest
                    let step = thumbDiatonic - d
                    if step >= 0 && step <= 4 {
                        finger = step + 1
                    } else if step > 4 {
                        // Descending below LH pinky
                        let semitoneDrop = prevMidi.map { $0 - midi } ?? 99
                        if semitoneDrop > 0 && semitoneDrop <= 3 && (prevFinger ?? 0) >= 3 {
                            // LH descending thumb-under (3->1 or 4->1)
                            finger = 1
                            thumbDiatonic = d
                        } else {
                            thumbDiatonic = d + 4
                            finger = 5
                        }
                    } else {
                        // Ascending above LH thumb
                        let semitoneJump = prevMidi.map { midi - $0 } ?? 99
                        if semitoneJump > 0 && semitoneJump <= 3 && prevFinger == 1 {
                            // LH ascending finger-over (1->3)
                            finger = 3
                            thumbDiatonic = d + 2
                        } else {
                            thumbDiatonic = d
                            finger = 1
                        }
                    }
                }

                let clamped = max(1, min(5, finger))
                output[idx] = clamped
                prevMidi = midi
                prevFinger = clamped
                prevTime = time
            }
        }
    }

    /// Assigns comfortable fingers for a sorted ascending chord in one hand.
    private static func chordFingers(pitches: [Int], isRightHand: Bool) -> [Int] {
        let count = pitches.count
        guard count > 0 else { return [] }
        if count == 1 { return [isRightHand ? 1 : 5] }

        let low = pitches.first!
        let high = pitches.last!
        let span = max(1, high - low)

        if count == 2 {
            let pair: (Int, Int)
            switch span {
            case ...2:  pair = (1, 2)
            case 3...4: pair = (1, 3)
            case 5...6: pair = (1, 4)
            default:    pair = (1, 5)
            }
            return isRightHand ? [pair.0, pair.1] : [pair.1, pair.0]
        }

        if count == 3 {
            let midRatio = Double(pitches[1] - low) / Double(span)
            let midFinger: Int
            if isRightHand {
                midFinger = midRatio < 0.36 ? 2 : (midRatio > 0.64 ? 4 : 3)
                return [1, midFinger, 5]
            } else {
                midFinger = midRatio < 0.36 ? 4 : (midRatio > 0.64 ? 2 : 3)
                return [5, midFinger, 1]
            }
        }

        if count == 4 {
            let r1 = Double(pitches[1] - low) / Double(span)
            let r2 = Double(pitches[2] - low) / Double(span)
            if isRightHand {
                let f2 = r1 < 0.42 ? 2 : 3
                let f3 = r2 > 0.58 ? 4 : max(f2 + 1, 3)
                return [1, f2, min(4, f3), 5]
            } else {
                let f2 = r1 < 0.42 ? 4 : 3
                let f3 = r2 > 0.58 ? 2 : min(f2 - 1, 3)
                return [5, f2, max(2, f3), 1]
            }
        }

        // 5+ note chord: distribute linearly across 1...5 (RH) or 5...1 (LH)
        return (0..<count).map { i in
            let t = Double(i) / Double(max(1, count - 1))
            let idx = Int((t * 4.0).rounded())
            return isRightHand ? (1 + idx) : (5 - idx)
        }
    }
}
