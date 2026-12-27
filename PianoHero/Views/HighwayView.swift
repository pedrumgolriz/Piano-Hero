import SwiftUI

/// True 3D Perspective Arcade Highway rendered at 60–120fps via TimelineView + Canvas.
/// Bottom edge of the trapezoid aligns 1:1 with the 61-key piano keyboard docked directly beneath it.
struct HighwayView: View {
    @ObservedObject var engine: GameEngine
    let keyboardHorizontalInset: CGFloat

    // Perspective geometry constants
    private let topWidthRatio: CGFloat = 0.36
    private let horizonYRatio: CGFloat = 0.05
    private let strikeLineYRatio: CGFloat = 0.935

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                drawStageBackdrop(ctx: &ctx, size: size, now: now)
                drawHighwaySurface(ctx: &ctx, size: size, now: now)
                drawBeatLines(ctx: &ctx, size: size)
                drawStrikeLine(ctx: &ctx, size: size, now: now)
                drawNotes(ctx: &ctx, size: size, now: now)
                drawParticlesAndShockwaves(ctx: &ctx, size: size, now: now)
            }
            .onChange(of: timeline.date) { _, newDate in
                engine.tick(now: newDate.timeIntervalSinceReferenceDate)
            }
        }
    }

    // MARK: - Perspective Projection Helpers

    private func highwayBounds(size: CGSize) -> (topY: CGFloat, bottomY: CGFloat, topLeft: CGFloat, topWidth: CGFloat, bottomLeft: CGFloat, bottomWidth: CGFloat) {
        let topY = size.height * horizonYRatio
        let bottomY = size.height * strikeLineYRatio
        let bottomWidth = max(200, size.width - keyboardHorizontalInset * 2)
        let bottomLeft = keyboardHorizontalInset
        let topWidth = bottomWidth * topWidthRatio
        let topLeft = (size.width - topWidth) * 0.5
        return (topY, bottomY, topLeft, topWidth, bottomLeft, bottomWidth)
    }

    /// Maps linear progress p in [0 (horizon) ... 1 (strike line)] to foreshortened perspective depth
    private func depthFactor(_ p: Double) -> CGFloat {
        let clamped = max(0.0, min(1.12, p))
        return CGFloat(pow(clamped, 1.85))
    }

    private func project(normX: Double, progress: Double, size: CGSize) -> (x: CGFloat, y: CGFloat, scale: CGFloat) {
        let b = highwayBounds(size: size)
        let d = depthFactor(progress)
        let y = b.topY + (b.bottomY - b.topY) * d
        let rowWidth = b.topWidth + (b.bottomWidth - b.topWidth) * d
        let rowLeft = b.topLeft + (b.bottomLeft - b.topLeft) * d
        let x = rowLeft + rowWidth * CGFloat(normX)
        let scale = rowWidth / b.bottomWidth
        return (x, y, scale)
    }

    // MARK: - 1. Concert Stage Backdrop & Volumetric Spotlights

    private func drawStageBackdrop(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        let sp = engine.isStageBoostActive

        // Deep concert arena gradient
        let bgColors: [Color] = sp
            ? [Color(red: 0.02, green: 0.08, blue: 0.18), Color(red: 0.03, green: 0.16, blue: 0.28), Color(red: 0.01, green: 0.03, blue: 0.08)]
            : [Color(red: 0.03, green: 0.02, blue: 0.09), Color(red: 0.08, green: 0.03, blue: 0.16), Color(red: 0.02, green: 0.02, blue: 0.05)]

        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: bgColors),
                startPoint: CGPoint(x: size.width * 0.5, y: 0),
                endPoint: CGPoint(x: size.width * 0.5, y: size.height)
            )
        )

        // Animated sweeping volumetric concert spotlights
        let beatPulse = 0.5 + 0.5 * sin(engine.currentTime * .pi * 2.0 * ((engine.song?.bpm ?? 120) / 60.0))
        let sway1 = sin(now * 0.55) * 0.14
        let sway2 = cos(now * 0.42) * 0.14

        let spot1Color = sp
            ? Color(red: 0.0, green: 0.90, blue: 1.0).opacity(0.22 + beatPulse * 0.08)
            : Color(red: 0.65, green: 0.18, blue: 1.0).opacity(0.18 + beatPulse * 0.06)
        let spot2Color = sp
            ? Color(red: 0.20, green: 0.60, blue: 1.0).opacity(0.22 + beatPulse * 0.08)
            : Color(red: 1.0, green: 0.28, blue: 0.52).opacity(0.16 + beatPulse * 0.06)

        drawSpotlightBeam(ctx: &ctx, origin: CGPoint(x: size.width * 0.12, y: -20), targetX: size.width * (0.42 + sway1), bottomY: size.height * 0.95, spread: size.width * 0.24, color: spot1Color)
        drawSpotlightBeam(ctx: &ctx, origin: CGPoint(x: size.width * 0.88, y: -20), targetX: size.width * (0.58 + sway2), bottomY: size.height * 0.95, spread: size.width * 0.24, color: spot2Color)

        // Horizon stage glow behind the highway vanishing point
        let b = highwayBounds(size: size)
        let horizonCenter = CGPoint(x: size.width * 0.5, y: b.topY + 12)
        let haloColor = sp
            ? Color(red: 0.1, green: 0.95, blue: 1.0).opacity(0.35)
            : Color(red: 0.95, green: 0.35, blue: 0.85).opacity(0.24 + beatPulse * 0.08)
        let haloRect = CGRect(x: horizonCenter.x - size.width * 0.32, y: horizonCenter.y - 80, width: size.width * 0.64, height: 180)
        ctx.fill(
            Path(ellipseIn: haloRect),
            with: .radialGradient(
                Gradient(colors: [haloColor, .clear]),
                center: horizonCenter,
                startRadius: 4,
                endRadius: size.width * 0.32
            )
        )
    }

    private func drawSpotlightBeam(ctx: inout GraphicsContext, origin: CGPoint, targetX: CGFloat, bottomY: CGFloat, spread: CGFloat, color: Color) {
        var path = Path()
        path.move(to: origin)
        path.addLine(to: CGPoint(x: targetX - spread * 0.5, y: bottomY))
        path.addLine(to: CGPoint(x: targetX + spread * 0.5, y: bottomY))
        path.closeSubpath()
        ctx.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [color, color.opacity(0.25), .clear]),
                startPoint: origin,
                endPoint: CGPoint(x: targetX, y: bottomY)
            )
        )
    }

    // MARK: - 2. 3D Perspective Highway Surface & Metallic Chrome Rails

    private func drawHighwaySurface(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        let b = highwayBounds(size: size)
        let sp = engine.isStageBoostActive

        // Highway trapezoid extending slightly below strike line to meet the keyboard cleanly
        let extBottomY = size.height
        let extProgress = Double((extBottomY - b.topY) / max(1, b.bottomY - b.topY))
        let extWidth = b.topWidth + (b.bottomWidth - b.topWidth) * CGFloat(extProgress)
        let extLeft = b.topLeft + (b.bottomLeft - b.topLeft) * CGFloat(extProgress)

        var deck = Path()
        deck.move(to: CGPoint(x: b.topLeft, y: b.topY))
        deck.addLine(to: CGPoint(x: b.topLeft + b.topWidth, y: b.topY))
        deck.addLine(to: CGPoint(x: extLeft + extWidth, y: extBottomY))
        deck.addLine(to: CGPoint(x: extLeft, y: extBottomY))
        deck.closeSubpath()

        // Glossy dark fretboard gradient
        let deckColors: [Color] = sp
            ? [Color(red: 0.02, green: 0.08, blue: 0.16).opacity(0.92), Color(red: 0.04, green: 0.14, blue: 0.24).opacity(0.96), Color(red: 0.02, green: 0.06, blue: 0.12)]
            : [Color(red: 0.04, green: 0.04, blue: 0.08).opacity(0.92), Color(red: 0.07, green: 0.06, blue: 0.12).opacity(0.96), Color(red: 0.03, green: 0.03, blue: 0.06)]

        ctx.fill(
            deck,
            with: .linearGradient(
                Gradient(colors: deckColors),
                startPoint: CGPoint(x: size.width * 0.5, y: b.topY),
                endPoint: CGPoint(x: size.width * 0.5, y: extBottomY)
            )
        )

        // Subtle center gloss reflection on fretboard
        var sheen = Path()
        sheen.move(to: CGPoint(x: b.topLeft + b.topWidth * 0.30, y: b.topY))
        sheen.addLine(to: CGPoint(x: b.topLeft + b.topWidth * 0.70, y: b.topY))
        sheen.addLine(to: CGPoint(x: extLeft + extWidth * 0.68, y: extBottomY))
        sheen.addLine(to: CGPoint(x: extLeft + extWidth * 0.32, y: extBottomY))
        sheen.closeSubpath()
        ctx.fill(sheen, with: .color(Color.white.opacity(sp ? 0.05 : 0.028)))

        // Subtle black-key shadow lanes + glowing active-key lane highlights
        for key in PianoGeometry.orderedBlackKeys {
            var lane = Path()
            lane.move(to: CGPoint(x: b.topLeft + b.topWidth * CGFloat(key.minX), y: b.topY))
            lane.addLine(to: CGPoint(x: b.topLeft + b.topWidth * CGFloat(key.minX + key.width), y: b.topY))
            lane.addLine(to: CGPoint(x: extLeft + extWidth * CGFloat(key.minX + key.width), y: extBottomY))
            lane.addLine(to: CGPoint(x: extLeft + extWidth * CGFloat(key.minX), y: extBottomY))
            lane.closeSubpath()
            ctx.fill(lane, with: .color(Color.black.opacity(0.28)))
        }

        // Highlight lanes for currently pressed or waiting keys!
        let highlighted = engine.activePressedKeys.union(engine.waitingNotes)
        for midi in highlighted {
            let k = PianoGeometry.layout(for: midi)
            let isWait = engine.waitingNotes.contains(midi)
            let laneColor: Color = isWait
                ? Color(red: 1.0, green: 0.25, blue: 0.45).opacity(0.18 + 0.12 * sin(now * 8.0))
                : PianoGeometry.noteColor(for: midi, hand: midi >= 60 ? .right : .left, stageBoost: sp).opacity(0.22)
            var lane = Path()
            lane.move(to: CGPoint(x: b.topLeft + b.topWidth * CGFloat(k.minX), y: b.topY))
            lane.addLine(to: CGPoint(x: b.topLeft + b.topWidth * CGFloat(k.minX + k.width), y: b.topY))
            lane.addLine(to: CGPoint(x: extLeft + extWidth * CGFloat(k.minX + k.width), y: extBottomY))
            lane.addLine(to: CGPoint(x: extLeft + extWidth * CGFloat(k.minX), y: extBottomY))
            lane.closeSubpath()
            ctx.fill(
                lane,
                with: .linearGradient(
                    Gradient(colors: [.clear, laneColor.opacity(0.5), laneColor]),
                    startPoint: CGPoint(x: 0, y: b.topY),
                    endPoint: CGPoint(x: 0, y: extBottomY)
                )
            )
        }

        // Perspective octave divider lines (C2, C3, C4 Middle C, C5, C6, C7)
        for octaveMidi in stride(from: 36, through: 96, by: 12) {
            let k = PianoGeometry.layout(for: octaveMidi)
            let isMiddleC = (octaveMidi == 60)
            var line = Path()
            line.move(to: CGPoint(x: b.topLeft + b.topWidth * CGFloat(k.minX), y: b.topY))
            line.addLine(to: CGPoint(x: extLeft + extWidth * CGFloat(k.minX), y: extBottomY))
            ctx.stroke(
                line,
                with: .color(isMiddleC ? Color.cyan.opacity(0.38) : Color.white.opacity(0.11)),
                lineWidth: isMiddleC ? 1.5 : 0.9
            )
        }

        // Brushed Metallic Chrome Side Rails + Glowing Neon Trim
        let railGlow = sp ? Color(red: 0.1, green: 0.95, blue: 1.0) : Color(red: 0.88, green: 0.35, blue: 1.0)
        drawChromeRail(ctx: &ctx, topX: b.topLeft, bottomX: extLeft, topY: b.topY, bottomY: extBottomY, side: -1, glowColor: railGlow)
        drawChromeRail(ctx: &ctx, topX: b.topLeft + b.topWidth, bottomX: extLeft + extWidth, topY: b.topY, bottomY: extBottomY, side: 1, glowColor: railGlow)
    }

    private func drawChromeRail(ctx: inout GraphicsContext, topX: CGFloat, bottomX: CGFloat, topY: CGFloat, bottomY: CGFloat, side: CGFloat, glowColor: Color) {
        let topThick: CGFloat = 5
        let botThick: CGFloat = 13

        // Outer neon aura
        var glowPath = Path()
        glowPath.move(to: CGPoint(x: topX, y: topY))
        glowPath.addLine(to: CGPoint(x: bottomX, y: bottomY))
        ctx.stroke(glowPath, with: .color(glowColor.opacity(0.35)), lineWidth: 14)

        // Metallic rail body
        var rail = Path()
        rail.move(to: CGPoint(x: topX, y: topY))
        rail.addLine(to: CGPoint(x: topX + side * topThick, y: topY))
        rail.addLine(to: CGPoint(x: bottomX + side * botThick, y: bottomY))
        rail.addLine(to: CGPoint(x: bottomX, y: bottomY))
        rail.closeSubpath()

        ctx.fill(
            rail,
            with: .linearGradient(
                Gradient(colors: [
                    Color(white: 0.45),
                    Color(white: 0.95),
                    Color(white: 0.30),
                    Color(white: 0.78)
                ]),
                startPoint: CGPoint(x: min(topX, bottomX), y: topY),
                endPoint: CGPoint(x: max(topX, bottomX) + side * botThick, y: bottomY)
            )
        )

        // Inner neon edge pinstripe
        var neonLine = Path()
        neonLine.move(to: CGPoint(x: topX, y: topY))
        neonLine.addLine(to: CGPoint(x: bottomX, y: bottomY))
        ctx.stroke(neonLine, with: .color(glowColor.opacity(0.95)), lineWidth: 2.2)
    }

    // MARK: - 3. Foreshortened Scrolling Measure & Beat Bars

    private func drawBeatLines(ctx: inout GraphicsContext, size: CGSize) {
        let bpm = engine.song?.bpm ?? 120.0
        let spb = 60.0 / bpm
        let lookahead = GameEngine.highwayLookahead
        let firstBeat = Int(floor(engine.currentTime / spb))
        let lastBeat = Int(ceil((engine.currentTime + lookahead) / spb))

        for beat in firstBeat...lastBeat {
            let beatTime = Double(beat) * spb
            let progress = 1.0 - (beatTime - engine.currentTime) / lookahead
            guard progress > 0.02 && progress <= 1.02 else { continue }

            let isMeasure = (beat % 4 == 0)
            let pL = project(normX: 0.0, progress: progress, size: size)
            let pR = project(normX: 1.0, progress: progress, size: size)

            var line = Path()
            line.move(to: CGPoint(x: pL.x, y: pL.y))
            line.addLine(to: CGPoint(x: pR.x, y: pR.y))

            let alpha = Double(progress) * (isMeasure ? 0.42 : 0.16)
            ctx.stroke(
                line,
                with: .color(Color.white.opacity(alpha)),
                lineWidth: isMeasure ? max(1.0, 2.2 * pL.scale) : max(0.6, 1.0 * pL.scale)
            )
        }
    }

    // MARK: - 4. Glowing Metallic Strike Line (Fret Bar)

    private func drawStrikeLine(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        let b = highwayBounds(size: size)
        let sp = engine.isStageBoostActive
        let y = b.bottomY

        // Wide neon glow strip along strike bar
        let glowRect = CGRect(x: b.bottomLeft, y: y - 10, width: b.bottomWidth, height: 20)
        let barColor = sp ? Color(red: 0.1, green: 0.95, blue: 1.0) : Color(red: 1.0, green: 0.72, blue: 0.18)
        ctx.fill(
            Path(glowRect),
            with: .linearGradient(
                Gradient(colors: [.clear, barColor.opacity(0.38), .clear]),
                startPoint: CGPoint(x: 0, y: y - 10),
                endPoint: CGPoint(x: 0, y: y + 10)
            )
        )

        // Crisp metallic fret bar core
        let coreRect = CGRect(x: b.bottomLeft, y: y - 2.5, width: b.bottomWidth, height: 5)
        ctx.fill(
            Path(roundedRect: coreRect, cornerRadius: 2.5),
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.92), barColor, Color.white.opacity(0.7)]),
                startPoint: CGPoint(x: b.bottomLeft, y: y - 2.5),
                endPoint: CGPoint(x: b.bottomLeft, y: y + 2.5)
            )
        )

        // Wrong-note red flash across the strike line (Play Mode extra-key penalty)
        let wrongAge = now - engine.wrongNoteFlashAt
        if wrongAge >= 0 && wrongAge < 0.45 {
            let a = 1.0 - wrongAge / 0.45
            let flashRect = CGRect(x: b.bottomLeft, y: y - 16, width: b.bottomWidth, height: 32)
            ctx.fill(
                Path(flashRect),
                with: .linearGradient(
                    Gradient(colors: [.clear, Color(red: 1.0, green: 0.12, blue: 0.18).opacity(0.75 * a), .clear]),
                    startPoint: CGPoint(x: 0, y: y - 16),
                    endPoint: CGPoint(x: 0, y: y + 16)
                )
            )
        }

        // Bright key hit flares on strike line
        for (midi, intensity) in engine.keyFlareIntensity {
            let k = PianoGeometry.layout(for: midi)
            let cx = b.bottomLeft + b.bottomWidth * CGFloat(k.centerX)
            let col = PianoGeometry.noteColor(for: midi, hand: midi >= 60 ? .right : .left, stageBoost: sp)
            let r = CGFloat(28.0 * intensity)
            let flareRect = CGRect(x: cx - r, y: y - r * 0.75, width: r * 2, height: r * 1.5)
            ctx.fill(
                Path(ellipseIn: flareRect),
                with: .radialGradient(
                    Gradient(colors: [Color.white.opacity(0.95 * intensity), col.opacity(0.75 * intensity), .clear]),
                    center: CGPoint(x: cx, y: y),
                    startRadius: 2,
                    endRadius: r
                )
            )
        }
    }

    // MARK: - 5. 3D Beveled Glowing Note Gems & Sustain Tails

    private func drawNotes(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        let lookahead = GameEngine.highwayLookahead
        let sp = engine.isStageBoostActive
        let b = highwayBounds(size: size)

        // Collect visible notes sorted far-to-near so closer gems layer cleanly on top.
        // Sliding window over the cached, start-time-sorted active notes: O(visible), not O(song).
        let visible = engine.highwayVisibleNotes()

        for note in visible {
            let state = engine.noteStates[note.id] ?? .upcoming
            let midi = note.playableMidiNote
            let layout = PianoGeometry.layout(for: midi)
            let baseColor = PianoGeometry.noteColor(for: midi, hand: note.hand, stageBoost: sp)

            let startProg = 1.0 - (note.startTime - engine.currentTime) / lookahead
            let endProg = 1.0 - (note.endTime - engine.currentTime) / lookahead

            // 1. Draw glowing tapered Sustain Tail if note has meaningful duration
            if note.duration > 0.24 {
                let clampedHeadProg: Double
                if case .hit = state {
                    clampedHeadProg = min(1.0, startProg)
                } else {
                    clampedHeadProg = min(1.02, startProg)
                }
                let clampedTailProg = max(0.01, endProg)
                if clampedHeadProg > clampedTailProg + 0.005 {
                    let headP = project(normX: layout.centerX, progress: clampedHeadProg, size: size)
                    let tailP = project(normX: layout.centerX, progress: clampedTailProg, size: size)
                    let headHalfW = max(2.2, b.bottomWidth * CGFloat(layout.width) * headP.scale * 0.26)
                    let tailHalfW = max(1.4, b.bottomWidth * CGFloat(layout.width) * tailP.scale * 0.22)

                    var tailPath = Path()
                    tailPath.move(to: CGPoint(x: tailP.x - tailHalfW, y: tailP.y))
                    tailPath.addLine(to: CGPoint(x: tailP.x + tailHalfW, y: tailP.y))
                    tailPath.addLine(to: CGPoint(x: headP.x + headHalfW, y: headP.y))
                    tailPath.addLine(to: CGPoint(x: headP.x - headHalfW, y: headP.y))
                    tailPath.closeSubpath()

                    let held = engine.isSustainHeld(note)
                    let dropped = engine.isSustainDropped(note)
                    let tailOpacity = (state == .missed) ? 0.22 : (dropped ? 0.26 : 0.78)
                    // Outer tail glow
                    if !held {
                        ctx.stroke(tailPath, with: .color(baseColor.opacity(tailOpacity * 0.55)), lineWidth: 5 * headP.scale)
                    }
                    // Inner bright tail core
                    ctx.fill(
                        tailPath,
                        with: .linearGradient(
                            Gradient(colors: [baseColor.opacity(tailOpacity * 0.45), baseColor.opacity(tailOpacity), Color.white.opacity(tailOpacity * 0.8)]),
                            startPoint: CGPoint(x: tailP.x, y: tailP.y),
                            endPoint: CGPoint(x: headP.x, y: headP.y)
                        )
                    )
                    if held {
                        drawSustainWiggle(
                            ctx: &ctx, size: size, now: now,
                            normX: layout.centerX,
                            fromProg: clampedTailProg, toProg: clampedHeadProg,
                            tailHalfW: tailHalfW, headHalfW: headHalfW,
                            color: baseColor, boost: sp
                        )
                    }
                }
            }

            // Skip drawing the gem head if already hit
            if case .hit = state { continue }

            guard startProg > 0.01 && startProg <= 1.05 else { continue }

            let p = project(normX: layout.centerX, progress: startProg, size: size)
            let keyPixelW = b.bottomWidth * CGFloat(layout.width) * p.scale
            let gemW = max(7.0, keyPixelW * (layout.isBlack ? 1.05 : 0.90))
            let gemH = max(6.0, min(22.0, 20.5 * p.scale))
            let gemRect = CGRect(x: p.x - gemW * 0.5, y: p.y - gemH * 0.5, width: gemW, height: gemH)
            let corner = min(gemW, gemH) * 0.42
            let opacity: Double = (state == .missed) ? 0.28 : min(1.0, startProg * 2.2)

            // Outer neon bloom
            let haloRect = gemRect.insetBy(dx: -gemW * 0.28, dy: -gemH * 0.45)
            ctx.fill(
                Path(ellipseIn: haloRect),
                with: .radialGradient(
                    Gradient(colors: [baseColor.opacity(0.60 * opacity), .clear]),
                    center: CGPoint(x: p.x, y: p.y),
                    startRadius: 1,
                    endRadius: max(haloRect.width, haloRect.height) * 0.55
                )
            )

            // Dark 3D base bezel / shadow
            let baseRect = gemRect.offsetBy(dx: 0, dy: 2.0 * p.scale)
            ctx.fill(Path(roundedRect: baseRect, cornerRadius: corner), with: .color(Color.black.opacity(0.75 * opacity)))

            // Vibrant 3D beveled gem body
            let gemPath = Path(roundedRect: gemRect, cornerRadius: corner)
            ctx.fill(
                gemPath,
                with: .linearGradient(
                    Gradient(colors: [
                        Color.white.opacity(0.92 * opacity),
                        baseColor.opacity(opacity),
                        baseColor.opacity(0.65 * opacity)
                    ]),
                    startPoint: CGPoint(x: gemRect.midX, y: gemRect.minY),
                    endPoint: CGPoint(x: gemRect.midX, y: gemRect.maxY)
                )
            )

            // Bright neon rim
            ctx.stroke(gemPath, with: .color(Color.white.opacity(0.85 * opacity)), lineWidth: max(0.8, 1.5 * p.scale))

            // Top specular glass gloss crescent
            let glossRect = CGRect(
                x: gemRect.minX + gemW * 0.16,
                y: gemRect.minY + gemH * 0.12,
                width: gemW * 0.68,
                height: gemH * 0.34
            )
            ctx.fill(Path(roundedRect: glossRect, cornerRadius: glossRect.height * 0.5), with: .color(Color.white.opacity(0.72 * opacity)))

            // Finger numbers are shown by the Two Small Hands guide above the keyboard (and on Sheet Music),
            // keeping the falling highway notes clean.

            // Practice Mode Waiting Chord Ring + Note Name Pill!
            if state == .waiting {
                let pulse = 1.0 + 0.28 * sin(now * 8.0)
                let ringR = max(gemW, gemH) * 0.95 * CGFloat(pulse)
                let ringRect = CGRect(x: p.x - ringR, y: p.y - ringR * 0.65, width: ringR * 2, height: ringR * 1.3)
                ctx.stroke(Path(ellipseIn: ringRect), with: .color(Color(red: 1.0, green: 0.25, blue: 0.45)), lineWidth: 2.6)

                // Floating note + hand/finger callout badge (e.g. "C#5 • R3")
                let labelStr = (engine.showFingerGuides && note.finger != nil)
                    ? "\(note.noteName) • \(note.hand.shortTag)\(note.finger!)"
                    : note.noteName
                let badgeW: CGFloat = (engine.showFingerGuides && note.finger != nil) ? 58 : 38
                let badgeText = Text(labelStr)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(Color.white)
                let badgeCenter = CGPoint(x: p.x, y: p.y - gemH - 18)
                let badgeRect = CGRect(x: badgeCenter.x - badgeW * 0.5, y: badgeCenter.y - 10, width: badgeW, height: 20)
                ctx.fill(Path(roundedRect: badgeRect, cornerRadius: 6), with: .color(engine.showFingerGuides ? note.hand.guideColor.opacity(0.92) : Color(red: 0.95, green: 0.15, blue: 0.40)))
                ctx.stroke(Path(roundedRect: badgeRect, cornerRadius: 6), with: .color(Color.white.opacity(0.92)), lineWidth: 1.2)
                ctx.draw(badgeText, at: badgeCenter)
            }
        }
    }

    // MARK: - 5b. Animated Sustain "Wiggle" Ribbon (while a long note is actively held)

    /// Draws a glowing, undulating sine-wave ribbon along the remaining sustain tail, plus a
    /// crackling flare where the held note meets the strike line. ~18 segments, stack-only math.
    private func drawSustainWiggle(
        ctx: inout GraphicsContext, size: CGSize, now: Double,
        normX: Double, fromProg: Double, toProg: Double,
        tailHalfW: CGFloat, headHalfW: CGFloat,
        color: Color, boost: Bool
    ) {
        let segments = 18
        let span = toProg - fromProg
        guard span > 0.004 else { return }
        let b = highwayBounds(size: size)
        let ribbonColor: Color = boost ? Color(red: 0.25, green: 0.95, blue: 1.0) : color

        var wave = Path()
        var headPoint = CGPoint.zero
        for i in 0...segments {
            let f = Double(i) / Double(segments)          // 0 = far tail end, 1 = strike line
            let prog = fromProg + span * f
            let p = project(normX: normX, progress: prog, size: size)
            // Amplitude grows toward the strike line; phase scrolls upward with time.
            let amp = (2.0 + 7.0 * f) * Double(max(0.35, p.scale)) * Double(b.bottomWidth) / 900.0 * 1.6
            let phase = prog * 34.0 - now * 11.0
            let wobble = sin(phase) * amp + sin(phase * 2.3 + 1.1) * amp * 0.28
            let pt = CGPoint(x: p.x + CGFloat(wobble), y: p.y)
            if i == 0 { wave.move(to: pt) } else { wave.addLine(to: pt) }
            if i == segments { headPoint = pt }
        }

        let scale = max(0.4, headHalfW / 6.0)
        // Soft wide outer neon glow
        ctx.stroke(wave, with: .color(ribbonColor.opacity(0.28)), style: StrokeStyle(lineWidth: 16 * scale + 6, lineCap: .round, lineJoin: .round))
        // Bright electric undulating ribbon
        ctx.stroke(wave, with: .color(ribbonColor.opacity(0.92)), style: StrokeStyle(lineWidth: 6.5 * scale + 2.2, lineCap: .round, lineJoin: .round))
        // Crisp white-hot core
        ctx.stroke(wave, with: .color(Color.white.opacity(boost ? 1.0 : 0.88)), style: StrokeStyle(lineWidth: 2.2 * scale + 0.9, lineCap: .round, lineJoin: .round))

        // Crackling burst / flare at the strike line where the held key meets the highway
        let flick = 0.75 + 0.25 * sin(now * 37.0) + 0.12 * sin(now * 91.0)
        let r = CGFloat(20.0 + 16.0 * flick) * max(0.6, min(1.4, scale))
        let flareRect = CGRect(x: headPoint.x - r, y: headPoint.y - r * 0.8, width: r * 2, height: r * 1.6)
        ctx.fill(
            Path(ellipseIn: flareRect),
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.95), ribbonColor.opacity(0.75), .clear]),
                center: headPoint,
                startRadius: 1,
                endRadius: r
            )
        )
        // A few crackle spikes radiating from the flare
        var spikes = Path()
        for k in 0..<6 {
            let ang = Double(k) / 6.0 * .pi * 2.0 + now * 6.0
            let len = Double(r) * (0.9 + 0.6 * abs(sin(now * 23.0 + Double(k) * 1.7)))
            spikes.move(to: headPoint)
            spikes.addLine(to: CGPoint(x: headPoint.x + CGFloat(cos(ang) * len), y: headPoint.y + CGFloat(sin(ang) * len * 0.55)))
        }
        ctx.stroke(spikes, with: .color(Color.white.opacity(0.55 * flick)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
    }

    // MARK: - 6. Hit Flame/Spark Particles & Shockwave Rings

    private func drawParticlesAndShockwaves(ctx: inout GraphicsContext, size: CGSize, now: Double) {
        let b = highwayBounds(size: size)
        let y = b.bottomY

        for ring in engine.shockwaves {
            let rawAge = now - ring.bornAt
            let age = engine.isDemoHeld ? 0.16 : rawAge
            let t = max(0, min(1, age / ring.duration))
            let cx = b.bottomLeft + b.bottomWidth * CGFloat(ring.x)
            let radius = 12.0 + 48.0 * t
            let rect = CGRect(x: cx - radius, y: y - radius * 0.55, width: radius * 2, height: radius * 1.1)
            ctx.stroke(
                Path(ellipseIn: rect),
                with: .color(ring.color.opacity((1.0 - t) * 0.9)),
                lineWidth: CGFloat(3.5 * (1.0 - t))
            )
        }

        for p in engine.particles {
            let rawAge = now - p.bornAt
            let age = engine.isDemoHeld ? 0.12 : rawAge
            let t = max(0, min(1, age / p.lifetime))
            let px = b.bottomLeft + b.bottomWidth * CGFloat(p.x)
            let py = y + CGFloat(p.y) * size.height * 0.55
            let r = CGFloat(p.size * (1.0 - t * 0.65))
            let rect = CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(p.color.opacity(1.0 - t)))
        }
    }
}
