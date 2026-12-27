import SwiftUI

/// Interactive 61-key (C2–C7, MIDI 36–96) 3D-styled piano keyboard docked seamlessly
/// under the Arcade highway. Mirrors The ONE Piano COLOR's 61 red LED key lights!
struct PianoKeyboardView: View {
    let pressedNotes: Set<Int>
    let waitingNotes: Set<Int>
    let litLEDNotes: Set<Int>
    let stageBoost: Bool
    let horizontalInset: CGFloat
    var fingerGuides: [Int: (hand: PianoHand, finger: Int)] = [:]
    var showFingerGuides: Bool = true
    /// Optional per-key hand coloring for waiting target keys (Learning Mode: amber LH / cyan RH).
    var targetHands: [Int: PianoHand] = [:]
    let onNoteOn: (Int) -> Void
    let onNoteOff: (Int) -> Void

    @State private var draggedMidi: Int? = nil

    var body: some View {
        GeometryReader { geo in
            let usableWidth = max(200, geo.size.width - horizontalInset * 2)
            let keyHeight = geo.size.height

            ZStack(alignment: .topLeading) {
                // Dark brushed piano chassis behind keys
                LinearGradient(
                    colors: [Color(red: 0.06, green: 0.06, blue: 0.09), Color(red: 0.02, green: 0.02, blue: 0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Red felt strip along top of keys (authentic acoustic/digital piano detail)
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.65, green: 0.06, blue: 0.14), Color(red: 0.30, green: 0.02, blue: 0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: usableWidth, height: 5)
                    .offset(x: horizontalInset, y: 0)

                // White keys layer
                ForEach(PianoGeometry.orderedWhiteKeys, id: \.midi) { key in
                    whiteKeyView(key: key, usableWidth: usableWidth, keyHeight: keyHeight)
                }

                // Black keys layer on top
                ForEach(PianoGeometry.orderedBlackKeys, id: \.midi) { key in
                    blackKeyView(key: key, usableWidth: usableWidth, keyHeight: keyHeight)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let localX = value.location.x - horizontalInset
                        let localY = value.location.y
                        let hitMidi = hitTestMidi(x: localX, y: localY, usableWidth: usableWidth, keyHeight: keyHeight)
                        if hitMidi != draggedMidi {
                            if let old = draggedMidi { onNoteOff(old) }
                            if let new = hitMidi { onNoteOn(new) }
                            draggedMidi = hitMidi
                        }
                    }
                    .onEnded { _ in
                        if let old = draggedMidi {
                            onNoteOff(old)
                            draggedMidi = nil
                        }
                    }
            )
        }
    }

    @ViewBuilder
    private func whiteKeyView(key: PianoGeometry.KeyLayout, usableWidth: CGFloat, keyHeight: CGFloat) -> some View {
        let isPressed = pressedNotes.contains(key.midi)
        let isWaiting = waitingNotes.contains(key.midi)
        let isLEDLit = litLEDNotes.contains(key.midi) || isWaiting
        let w = usableWidth * CGFloat(key.width)
        let x = horizontalInset + usableWidth * CGFloat(key.minX)
        let noteColor = PianoGeometry.noteColor(for: key.midi, hand: key.midi >= 60 ? .right : .left, stageBoost: stageBoost)

        ZStack(alignment: .bottom) {
            // 3D Ivory Key Body
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(
                        colors: isPressed
                            ? [noteColor.opacity(0.95), noteColor.opacity(0.60)]
                            : (isWaiting
                                ? (targetHands[key.midi].map { [$0.guideColor.opacity(0.55), $0.guideColor.opacity(0.95)] }
                                    ?? [Color(red: 1.0, green: 0.78, blue: 0.84), Color(red: 1.0, green: 0.92, blue: 0.95)])
                                : [Color(red: 0.92, green: 0.93, blue: 0.96), Color.white, Color(red: 0.86, green: 0.88, blue: 0.92)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(isWaiting ? (targetHands[key.midi]?.guideColor ?? Color(red: 1.0, green: 0.18, blue: 0.38)) : Color.black.opacity(0.45), lineWidth: isWaiting ? 2.0 : 0.8)
                )
                .shadow(color: isPressed ? noteColor.opacity(0.7) : .black.opacity(0.35), radius: isPressed ? 6 : 2, y: isPressed ? 0 : 2)
                .offset(y: isPressed ? 3 : 0)

            // Red LED Guide Dot (mirrors The ONE Piano COLOR's physical red LEDs!)
            if isLEDLit {
                VStack {
                    Circle()
                        .fill(Color(red: 1.0, green: 0.14, blue: 0.24))
                        .frame(width: min(9, w * 0.48), height: min(9, w * 0.48))
                        .shadow(color: Color(red: 1.0, green: 0.12, blue: 0.28), radius: 6)
                        .padding(.top, 9)
                    Spacer()
                }
            }

            // Hand & Finger Guide Badge (1–5) on target white key
            if showFingerGuides, let guide = fingerGuides[key.midi] {
                VStack(spacing: 1) {
                    Text(guide.hand.shortTag)
                        .font(.system(size: max(7, min(9, w * 0.34)), weight: .black, design: .rounded))
                        .foregroundStyle(guide.hand.guideColor)
                    ZStack {
                        Circle()
                            .fill(guide.hand.guideColor)
                            .shadow(color: guide.hand.guideColor.opacity(0.85), radius: 5)
                        Circle()
                            .strokeBorder(Color.white.opacity(0.95), lineWidth: 1.3)
                        Text("\(guide.finger)")
                            .font(.system(size: max(10, min(14, w * 0.54)), weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                    }
                    .frame(width: max(16, min(24, w * 0.82)), height: max(16, min(24, w * 0.82)))
                }
                .padding(.bottom, (key.midi % 12 == 0 || isWaiting) ? 19 : 7)
            }

            // Octave C labels (C2..C7) + waiting key label
            if key.midi % 12 == 0 || isWaiting {
                Text(PianoGeometry.noteName(for: key.midi))
                    .font(.system(size: max(8, min(10.5, w * 0.40)), weight: .bold, design: .rounded))
                    .foregroundStyle(isPressed ? Color.white : (isWaiting ? Color(red: 0.85, green: 0.05, blue: 0.25) : Color.black.opacity(0.55)))
                    .padding(.bottom, 5)
            }
        }
        .frame(width: max(4, w - 1), height: keyHeight - 5)
        .offset(x: x + 0.5, y: 4)
    }

    @ViewBuilder
    private func blackKeyView(key: PianoGeometry.KeyLayout, usableWidth: CGFloat, keyHeight: CGFloat) -> some View {
        let isPressed = pressedNotes.contains(key.midi)
        let isWaiting = waitingNotes.contains(key.midi)
        let isLEDLit = litLEDNotes.contains(key.midi) || isWaiting
        let w = usableWidth * CGFloat(key.width)
        let h = (keyHeight - 5) * 0.62
        let x = horizontalInset + usableWidth * CGFloat(key.minX)
        let noteColor = PianoGeometry.noteColor(for: key.midi, hand: key.midi >= 60 ? .right : .left, stageBoost: stageBoost)

        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 3)
                .fill(
                    LinearGradient(
                        colors: isPressed
                            ? [noteColor, noteColor.opacity(0.65)]
                            : (isWaiting
                                ? (targetHands[key.midi].map { [$0.guideColor, $0.guideColor.opacity(0.55)] }
                                    ?? [Color(red: 0.88, green: 0.12, blue: 0.34), Color(red: 0.45, green: 0.05, blue: 0.18)])
                                : [Color(red: 0.22, green: 0.23, blue: 0.28), Color(red: 0.07, green: 0.07, blue: 0.10), Color(red: 0.14, green: 0.15, blue: 0.19)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(isWaiting ? Color(red: 1.0, green: 0.35, blue: 0.55) : Color.white.opacity(0.18), lineWidth: isWaiting ? 1.6 : 0.7)
                )
                .shadow(color: isPressed ? noteColor.opacity(0.8) : .black.opacity(0.75), radius: isPressed ? 6 : 3, y: isPressed ? 1 : 3)
                .offset(y: isPressed ? 2.5 : 0)

            // Red LED Guide Dot on black key
            if isLEDLit {
                Circle()
                    .fill(Color(red: 1.0, green: 0.18, blue: 0.30))
                    .frame(width: min(7, w * 0.52), height: min(7, w * 0.52))
                    .shadow(color: Color(red: 1.0, green: 0.12, blue: 0.28), radius: 5)
                    .padding(.top, 7)
            }

            // Hand & Finger Guide Badge (1–5) on target black key
            if showFingerGuides, let guide = fingerGuides[key.midi] {
                VStack(spacing: 1) {
                    Spacer()
                    Text(guide.hand.shortTag)
                        .font(.system(size: max(6.5, min(8.5, w * 0.45)), weight: .black, design: .rounded))
                        .foregroundStyle(guide.hand.guideColor)
                    ZStack {
                        Circle()
                            .fill(guide.hand.guideColor)
                            .shadow(color: guide.hand.guideColor.opacity(0.9), radius: 4)
                        Circle()
                            .strokeBorder(Color.white.opacity(0.95), lineWidth: 1.1)
                        Text("\(guide.finger)")
                            .font(.system(size: max(9, min(12, w * 0.65)), weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                    }
                    .frame(width: max(14, min(20, w * 0.95)), height: max(14, min(20, w * 0.95)))
                    .padding(.bottom, 5)
                }
            }
        }
        .frame(width: max(4, w), height: h)
        .offset(x: x, y: 4)
    }

    private func hitTestMidi(x: CGFloat, y: CGFloat, usableWidth: CGFloat, keyHeight: CGFloat) -> Int? {
        guard usableWidth > 0, x >= 0, x <= usableWidth else { return nil }
        let normX = Double(x / usableWidth)
        let blackHeight = (keyHeight - 5) * 0.62

        // Check black keys first if inside upper 62%
        if y <= blackHeight + 4 {
            for key in PianoGeometry.orderedBlackKeys {
                if normX >= key.minX && normX <= key.minX + key.width {
                    return key.midi
                }
            }
        }
        // Check white keys
        for key in PianoGeometry.orderedWhiteKeys {
            if normX >= key.minX && normX <= key.minX + key.width {
                return key.midi
            }
        }
        return nil
    }
}
