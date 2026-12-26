import SwiftUI

// MARK: - Real-Time Grand Staff Sheet Music Player (60-120fps Canvas)

struct SheetMusicPlayerView: View {
    @ObservedObject var engine: GameEngine

    private static let rhCyan = Color(red: 0.05, green: 0.68, blue: 0.92)
    private static let rhCyanGlow = Color(red: 0.15, green: 0.90, blue: 1.00)
    private static let lhAmber = Color(red: 0.92, green: 0.48, blue: 0.04)
    private static let lhAmberGlow = Color(red: 1.00, green: 0.66, blue: 0.14)
    private static let hitEmerald = Color(red: 0.12, green: 0.74, blue: 0.36)
    private static let missCrimson = Color(red: 0.88, green: 0.18, blue: 0.26)
    private static let inkColor = Color(red: 0.10, green: 0.11, blue: 0.15)
    private static let staffLineColor = Color(red: 0.24, green: 0.22, blue: 0.20).opacity(0.55)

    // Diatonic indices: C0 = 0, ..., G2 = 18? Wait:
    // Let's verify: C0 = midi 12 -> octave 1 * 7 + 0 = 7.
    // MIDI 60 (C4): 60 / 12 = 5 -> 5 * 7 + 0 = 35 (odd).
    // MIDI 64 (E4): 64 / 12 = 5 -> 5 * 7 + 2 = 37 (Treble line 1).
    // MIDI 77 (F5): 77 / 12 = 6 -> 6 * 7 + 3 = 45 (Treble line 5).
    // MIDI 43 (G2): 43 / 12 = 3 -> 3 * 7 + 4 = 25 (Bass line 1).
    // MIDI 57 (A3): 57 / 12 = 4 -> 4 * 7 + 5 = 33 (Bass line 5).
    private static let trebleBottomIdx = 37 // E4
    private static let trebleTopIdx = 45    // F5
    private static let bassBottomIdx = 25   // G2
    private static let bassTopIdx = 33      // A3
    private static let middleCIdx = 35      // C4

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                drawStageAndGrandStaff(ctx: &ctx, size: size, now: now)
            }
            .onChange(of: timeline.date) { _, newDate in
                engine.tick(now: newDate.timeIntervalSinceReferenceDate)
            }
        }
        .background(Color.black)
    }

    // MARK: - Main Drawing Pipeline

    private func drawStageAndGrandStaff(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        // 1. Concert Stage Backdrop
        let bg = CGRect(origin: .zero, size: size)
        ctx.fill(
            Path(bg),
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.04, green: 0.03, blue: 0.11),
                    Color(red: 0.03, green: 0.05, blue: 0.10),
                    Color(red: 0.01, green: 0.02, blue: 0.04)
                ]),
                startPoint: CGPoint(x: size.width * 0.5, y: 0),
                endPoint: CGPoint(x: size.width * 0.5, y: size.height)
            )
        )

        // Subtle spotlight behind the sheet card
        let spotCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.52)
        ctx.fill(
            Path(ellipseIn: CGRect(x: size.width * 0.08, y: size.height * 0.10, width: size.width * 0.84, height: size.height * 0.84)),
            with: .radialGradient(
                Gradient(colors: [Color.cyan.opacity(engine.isStageBoostActive ? 0.22 : 0.10), .clear]),
                center: spotCenter,
                startRadius: 20,
                endRadius: size.width * 0.45
            )
        )

        // 2. Parchment Sheet Music Card framed cleanly inside the HUD margins
        let topMargin: CGFloat = engine.mode == .practice ? 116 : 74
        let bottomMargin: CGFloat = 22
        let sideMargin: CGFloat = engine.mode == .listen ? max(24, size.width * 0.04) : max(164, size.width * 0.145)
        let cardW = max(300, size.width - sideMargin * 2)
        let cardH = max(180, size.height - topMargin - bottomMargin)
        let cardRect = CGRect(
            x: (size.width - cardW) * 0.5,
            y: topMargin,
            width: cardW,
            height: cardH
        )

        // Outer soft drop shadow & paper frame
        let cardPath = Path(roundedRect: cardRect, cornerRadius: 18)
        ctx.fill(
            Path(roundedRect: cardRect.offsetBy(dx: 0, dy: 6), cornerRadius: 18),
            with: .color(Color.black.opacity(0.60))
        )
        ctx.fill(
            cardPath,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.99, green: 0.98, blue: 0.95),
                    Color(red: 0.96, green: 0.94, blue: 0.89)
                ]),
                startPoint: CGPoint(x: cardRect.midX, y: cardRect.minY),
                endPoint: CGPoint(x: cardRect.midX, y: cardRect.maxY)
            )
        )
        ctx.stroke(
            cardPath,
            with: .color(engine.isStageBoostActive ? Self.rhCyanGlow : Color(red: 0.82, green: 0.78, blue: 0.70)),
            lineWidth: engine.isStageBoostActive ? 2.5 : 1.5
        )

        // 3. Grand Staff Geometry
        // Total diatonic span inside card: ~28 half-steps from C2 area up to C6 area
        let lineSpacing = max(9.0, min(16.5, cardH / 18.5))
        let halfStep = lineSpacing * 0.5
        let staffGap = lineSpacing * 4.4 // vertical gap between Treble E4 and Bass A3
        let staffBlockH = lineSpacing * 4 + staffGap + lineSpacing * 4
        let trebleTopY = cardRect.midY - staffBlockH * 0.5 + 4
        let trebleBottomY = trebleTopY + lineSpacing * 4
        let bassTopY = trebleBottomY + staffGap
        let bassBottomY = bassTopY + lineSpacing * 4

        let staffLeftX = cardRect.minX + 26
        let staffRightX = cardRect.maxX - 20
        let clefZoneRightX = staffLeftX + 58
        let playheadX = clefZoneRightX + (staffRightX - clefZoneRightX) * 0.22

        // Visible time window: 2.0s behind playhead, 6.5s ahead
        let behindSeconds: Double = 2.0
        let aheadSeconds: Double = 6.5
        let pxPerSecond = (staffRightX - playheadX) / CGFloat(aheadSeconds)

        // Clip everything inside the parchment card
        ctx.drawLayer { layer in
            layer.clip(to: cardPath)

            // 4. Draw Grand Staff Lines (5 Treble + 5 Bass)
            for i in 0..<5 {
                let ty = trebleTopY + CGFloat(i) * lineSpacing
                var tp = Path()
                tp.move(to: CGPoint(x: staffLeftX, y: ty))
                tp.addLine(to: CGPoint(x: staffRightX, y: ty))
                layer.stroke(tp, with: .color(Self.staffLineColor), lineWidth: 1.1)

                let by = bassTopY + CGFloat(i) * lineSpacing
                var bp = Path()
                bp.move(to: CGPoint(x: staffLeftX, y: by))
                bp.addLine(to: CGPoint(x: staffRightX, y: by))
                layer.stroke(bp, with: .color(Self.staffLineColor), lineWidth: 1.1)
            }

            // Left Grand Staff vertical barline + curly brace
            var leftBar = Path()
            leftBar.move(to: CGPoint(x: staffLeftX, y: trebleTopY))
            leftBar.addLine(to: CGPoint(x: staffLeftX, y: bassBottomY))
            layer.stroke(leftBar, with: .color(Self.inkColor.opacity(0.85)), lineWidth: 2.2)

            // Stylized brace curve left of barline
            let braceMidY = (trebleTopY + bassBottomY) * 0.5
            var brace = Path()
            brace.move(to: CGPoint(x: staffLeftX - 4, y: trebleTopY))
            brace.addCurve(
                to: CGPoint(x: staffLeftX - 13, y: braceMidY),
                control1: CGPoint(x: staffLeftX - 14, y: trebleTopY + staffBlockH * 0.14),
                control2: CGPoint(x: staffLeftX - 4, y: braceMidY - staffBlockH * 0.10)
            )
            brace.addCurve(
                to: CGPoint(x: staffLeftX - 4, y: bassBottomY),
                control1: CGPoint(x: staffLeftX - 4, y: braceMidY + staffBlockH * 0.10),
                control2: CGPoint(x: staffLeftX - 14, y: bassBottomY - staffBlockH * 0.14)
            )
            layer.stroke(brace, with: .color(Self.inkColor.opacity(0.85)), lineWidth: 2.0)

            // 5. Scrolling Measure Barlines (4 beats per measure at song BPM)
            let bpm = max(40.0, min(220.0, engine.song?.bpm ?? 120.0))
            let measureSec = (60.0 / bpm) * 4.0
            let minTime = engine.currentTime - behindSeconds
            let maxTime = engine.currentTime + aheadSeconds
            let firstMeasure = max(0, Int(floor(minTime / measureSec)))
            let lastMeasure = Int(ceil(maxTime / measureSec))
            for m in firstMeasure...max(firstMeasure, lastMeasure) {
                let mt = Double(m) * measureSec
                let mx = playheadX + CGFloat(mt - engine.currentTime) * pxPerSecond
                if mx > clefZoneRightX + 4 && mx < staffRightX {
                    var mp = Path()
                    mp.move(to: CGPoint(x: mx, y: trebleTopY))
                    mp.addLine(to: CGPoint(x: mx, y: bassBottomY))
                    layer.stroke(mp, with: .color(Self.inkColor.opacity(0.22)), lineWidth: 1.0)
                }
            }

            // 6. Glowing Playhead Line
            let playheadGlowRect = CGRect(x: playheadX - 10, y: trebleTopY - 26, width: 20, height: (bassBottomY - trebleTopY) + 52)
            layer.fill(
                Path(playheadGlowRect),
                with: .linearGradient(
                    Gradient(colors: [.clear, Self.rhCyanGlow.opacity(0.22), .clear]),
                    startPoint: CGPoint(x: playheadGlowRect.minX, y: playheadGlowRect.midY),
                    endPoint: CGPoint(x: playheadGlowRect.maxX, y: playheadGlowRect.midY)
                )
            )
            var phLine = Path()
            phLine.move(to: CGPoint(x: playheadX, y: trebleTopY - 22))
            phLine.addLine(to: CGPoint(x: playheadX, y: bassBottomY + 22))
            layer.stroke(phLine, with: .color(Self.rhCyan.opacity(0.88)), lineWidth: 2.2)

            // Small "NOW" triangle marker at top of playhead
            var tri = Path()
            tri.move(to: CGPoint(x: playheadX - 6, y: trebleTopY - 28))
            tri.addLine(to: CGPoint(x: playheadX + 6, y: trebleTopY - 28))
            tri.addLine(to: CGPoint(x: playheadX, y: trebleTopY - 20))
            tri.closeSubpath()
            layer.fill(tri, with: .color(Self.rhCyan))

            // 7. Draw Visible Notes (Fast Sliding Window: O(log N + visible))
            let visible = engine.sheetVisibleNotes(behind: behindSeconds, ahead: aheadSeconds)
            let noteW = lineSpacing * 1.18
            let noteH = lineSpacing * 0.84
            let pulse = 1.0 + 0.16 * sin(now * 8.5)

            for note in visible {
                let x = playheadX + CGFloat(note.startTime - engine.currentTime) * pxPerSecond
                guard x >= clefZoneRightX - 8 && x <= staffRightX + 16 else { continue }

                let midi = note.playableMidiNote
                let (dIdx, isSharp) = Self.diatonicPosition(for: midi)
                let isTreble = note.hand == .right
                let y = Self.yPosition(
                    diatonicIndex: dIdx,
                    isTreble: isTreble,
                    trebleBottomY: trebleBottomY,
                    bassBottomY: bassBottomY,
                    halfStep: halfStep
                )

                let state = engine.noteStates[note.id] ?? .upcoming
                let isWaiting = (state == .waiting) || engine.waitingGroupIds.contains(note.id)
                let isSustainingNow = (note.startTime <= engine.currentTime + 0.08 && note.endTime >= engine.currentTime - 0.06)
                let isPlayheadActive = isWaiting || (engine.mode == .listen && isSustainingNow) || (abs(note.startTime - engine.currentTime) <= 0.10 && state == .upcoming)

                let handColor = isTreble ? Self.rhCyan : Self.lhAmber
                let handGlow = isTreble ? Self.rhCyanGlow : Self.lhAmberGlow

                let noteColor: Color
                if isPlayheadActive {
                    noteColor = handColor
                } else if case .hit = state {
                    noteColor = Self.hitEmerald
                } else if state == .missed {
                    noteColor = Self.missCrimson
                } else {
                    noteColor = Self.inkColor
                }

                // 7a. Ledger Lines
                drawLedgerLines(
                    ctx: &layer,
                    x: x,
                    diatonicIndex: dIdx,
                    isTreble: isTreble,
                    trebleBottomY: trebleBottomY,
                    bassBottomY: bassBottomY,
                    halfStep: halfStep,
                    noteW: noteW
                )

                // 7b. Active / Waiting Glow Halo (synced with keyboard & piano LEDs!)
                if isPlayheadActive {
                    let haloR = max(noteW, noteH) * 1.15 * CGFloat(pulse)
                    let haloRect = CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)
                    layer.fill(
                        Path(ellipseIn: haloRect),
                        with: .radialGradient(
                            Gradient(colors: [handGlow.opacity(0.65), handGlow.opacity(0.18), .clear]),
                            center: CGPoint(x: x, y: y),
                            startRadius: 2,
                            endRadius: haloR
                        )
                    )
                    let ringR = max(noteW, noteH) * 0.78 * CGFloat(pulse)
                    let ringRect = CGRect(x: x - ringR, y: y - ringR * 0.85, width: ringR * 2, height: ringR * 1.7)
                    layer.stroke(Path(ellipseIn: ringRect), with: .color(handColor), lineWidth: 2.2)
                }

                // 7c. Sustain Ribbon for longer held notes (>= 0.45s)
                if note.duration >= 0.45 {
                    let endX = min(staffRightX, playheadX + CGFloat(note.endTime - engine.currentTime) * pxPerSecond)
                    if endX > x + noteW * 0.6 {
                        let barRect = CGRect(x: x + noteW * 0.35, y: y - 2.2, width: endX - (x + noteW * 0.35), height: 4.4)
                        layer.fill(
                            Path(roundedRect: barRect, cornerRadius: 2.2),
                            with: .color((isPlayheadActive ? handColor : noteColor).opacity(isPlayheadActive ? 0.48 : 0.20))
                        )
                    }
                }

                // 7d. Sharp Accidental (♯)
                if isSharp {
                    let sharpText = Text("♯")
                        .font(.system(size: lineSpacing * 1.25, weight: .bold, design: .serif))
                        .foregroundStyle(noteColor)
                    layer.draw(sharpText, at: CGPoint(x: x - noteW * 0.98, y: y))
                }

                // 7e. Notehead (Hollow for half/whole >= 0.9s, Filled for quarter/eighth/sixteenth)
                let isHollow = note.duration >= 0.90
                let isWhole = note.duration >= 1.85
                let headRect = CGRect(x: x - noteW * 0.5, y: y - noteH * 0.5, width: noteW, height: noteH)
                var rotated = Path(ellipseIn: CGRect(x: -noteW * 0.5, y: -noteH * 0.5, width: noteW, height: noteH))
                let tilt = CGAffineTransform(translationX: x, y: y).rotated(by: -0.26)
                rotated = rotated.applying(tilt)

                if isHollow {
                    layer.fill(rotated, with: .color(Color(red: 0.99, green: 0.98, blue: 0.95)))
                    layer.stroke(rotated, with: .color(noteColor), lineWidth: 2.2)
                } else {
                    layer.fill(rotated, with: .color(noteColor))
                }

                // 7f. Stem (for non-whole notes)
                if !isWhole {
                    let midStaffIdx = isTreble ? 41 : 29 // B4 for Treble, D3 for Bass
                    let stemUp = dIdx < midStaffIdx
                    let stemH = lineSpacing * 3.1
                    let stemX = stemUp ? (headRect.maxX - 1.2) : (headRect.minX + 1.2)
                    let stemYEnd = stemUp ? (y - stemH) : (y + stemH)
                    var stem = Path()
                    stem.move(to: CGPoint(x: stemX, y: y))
                    stem.addLine(to: CGPoint(x: stemX, y: stemYEnd))
                    layer.stroke(stem, with: .color(noteColor), lineWidth: 1.6)

                    // Eighth-note flag for quick notes (< 0.34s)
                    if note.duration < 0.34 {
                        var flag = Path()
                        flag.move(to: CGPoint(x: stemX, y: stemYEnd))
                        if stemUp {
                            flag.addQuadCurve(
                                to: CGPoint(x: stemX + lineSpacing * 0.72, y: stemYEnd + lineSpacing * 1.1),
                                control: CGPoint(x: stemX + lineSpacing * 0.95, y: stemYEnd + lineSpacing * 0.35)
                            )
                        } else {
                            flag.addQuadCurve(
                                to: CGPoint(x: stemX + lineSpacing * 0.72, y: stemYEnd - lineSpacing * 1.1),
                                control: CGPoint(x: stemX + lineSpacing * 0.95, y: stemYEnd - lineSpacing * 0.35)
                            )
                        }
                        layer.stroke(flag, with: .color(noteColor), lineWidth: 1.7)
                    }
                }

                // 7g. Finger Number (1–5) above Treble / below Bass when Finger Guides are ON
                if engine.showFingerGuides, let finger = note.finger {
                    let badgeY = isTreble ? (y - noteH * 0.9 - 10) : (y + noteH * 0.9 + 10)
                    let badgeSize: CGFloat = isPlayheadActive ? 17 : 15
                    let bRect = CGRect(x: x - badgeSize * 0.5, y: badgeY - badgeSize * 0.5, width: badgeSize, height: badgeSize)
                    layer.fill(
                        Path(ellipseIn: bRect),
                        with: .color(isPlayheadActive ? handColor : handColor.opacity(0.18))
                    )
                    layer.stroke(
                        Path(ellipseIn: bRect),
                        with: .color(handColor.opacity(isPlayheadActive ? 1.0 : 0.65)),
                        lineWidth: 1.0
                    )
                    let fText = Text("\(finger)")
                        .font(.system(size: isPlayheadActive ? 11 : 10, weight: .black, design: .rounded))
                        .foregroundStyle(isPlayheadActive ? Color.white : handColor)
                    layer.draw(fText, at: CGPoint(x: x, y: badgeY))
                }
            }

            // 8. Frosted Left Clef Mask so scrolled notes fade cleanly behind the clefs
            let maskRect = CGRect(x: cardRect.minX, y: cardRect.minY, width: (clefZoneRightX - cardRect.minX), height: cardRect.height)
            layer.fill(
                Path(maskRect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.985, green: 0.975, blue: 0.945),
                        Color(red: 0.985, green: 0.975, blue: 0.945).opacity(0.92),
                        Color(red: 0.985, green: 0.975, blue: 0.945).opacity(0.0)
                    ]),
                    startPoint: CGPoint(x: maskRect.minX, y: maskRect.midY),
                    endPoint: CGPoint(x: maskRect.maxX, y: maskRect.midY)
                )
            )

            // Re-draw left barline & clefs cleanly on top of the mask
            layer.stroke(leftBar, with: .color(Self.inkColor.opacity(0.90)), lineWidth: 2.2)
            layer.stroke(brace, with: .color(Self.inkColor.opacity(0.90)), lineWidth: 2.0)

            let trebleClef = Text("𝄞")
                .font(.system(size: lineSpacing * 5.2))
                .foregroundStyle(Self.inkColor)
            layer.draw(trebleClef, at: CGPoint(x: staffLeftX + 22, y: trebleTopY + lineSpacing * 2.1))

            let bassClef = Text("𝄢")
                .font(.system(size: lineSpacing * 3.8))
                .foregroundStyle(Self.inkColor)
            layer.draw(bassClef, at: CGPoint(x: staffLeftX + 22, y: bassTopY + lineSpacing * 1.65))

            // Subtle Hand Clef Labels (RH / LH)
            let rhTag = Text("RH")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .foregroundStyle(Self.rhCyan)
            layer.draw(rhTag, at: CGPoint(x: staffLeftX + 22, y: trebleTopY - 14))

            let lhTag = Text("LH")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .foregroundStyle(Self.lhAmber)
            layer.draw(lhTag, at: CGPoint(x: staffLeftX + 22, y: bassBottomY + 14))
        }
    }

    // MARK: - Staff Position & Ledger Line Helpers

    private static func diatonicPosition(for midi: Int) -> (index: Int, isSharp: Bool) {
        let octave = midi / 12
        let pc = ((midi % 12) + 12) % 12
        let step: Int
        let sharp: Bool
        switch pc {
        case 0:  step = 0; sharp = false // C
        case 1:  step = 0; sharp = true  // C#
        case 2:  step = 1; sharp = false // D
        case 3:  step = 1; sharp = true  // D#
        case 4:  step = 2; sharp = false // E
        case 5:  step = 3; sharp = false // F
        case 6:  step = 3; sharp = true  // F#
        case 7:  step = 4; sharp = false // G
        case 8:  step = 4; sharp = true  // G#
        case 9:  step = 5; sharp = false // A
        case 10: step = 5; sharp = true  // A#
        default: step = 6; sharp = false // B
        }
        return (octave * 7 + step, sharp)
    }

    private static func yPosition(
        diatonicIndex: Int,
        isTreble: Bool,
        trebleBottomY: CGFloat,
        bassBottomY: CGFloat,
        halfStep: CGFloat
    ) -> CGFloat {
        if isTreble {
            return trebleBottomY - CGFloat(diatonicIndex - trebleBottomIdx) * halfStep
        } else {
            return bassBottomY - CGFloat(diatonicIndex - bassBottomIdx) * halfStep
        }
    }

    private func drawLedgerLines(
        ctx: inout GraphicsContext,
        x: CGFloat,
        diatonicIndex: Int,
        isTreble: Bool,
        trebleBottomY: CGFloat,
        bassBottomY: CGFloat,
        halfStep: CGFloat,
        noteW: CGFloat
    ) {
        let halfW = noteW * 0.85
        let bottomLine = isTreble ? Self.trebleBottomIdx : Self.bassBottomIdx
        let topLine = isTreble ? Self.trebleTopIdx : Self.bassTopIdx

        if diatonicIndex <= bottomLine - 2 {
            var lineIdx = bottomLine - 2
            while lineIdx >= diatonicIndex {
                let ly = Self.yPosition(diatonicIndex: lineIdx, isTreble: isTreble, trebleBottomY: trebleBottomY, bassBottomY: bassBottomY, halfStep: halfStep)
                var lp = Path()
                lp.move(to: CGPoint(x: x - halfW, y: ly))
                lp.addLine(to: CGPoint(x: x + halfW, y: ly))
                ctx.stroke(lp, with: .color(Self.inkColor.opacity(0.65)), lineWidth: 1.2)
                lineIdx -= 2
            }
        } else if diatonicIndex >= topLine + 2 {
            var lineIdx = topLine + 2
            while lineIdx <= diatonicIndex {
                let ly = Self.yPosition(diatonicIndex: lineIdx, isTreble: isTreble, trebleBottomY: trebleBottomY, bassBottomY: bassBottomY, halfStep: halfStep)
                var lp = Path()
                lp.move(to: CGPoint(x: x - halfW, y: ly))
                lp.addLine(to: CGPoint(x: x + halfW, y: ly))
                ctx.stroke(lp, with: .color(Self.inkColor.opacity(0.65)), lineWidth: 1.2)
                lineIdx += 2
            }
        }
    }
}
