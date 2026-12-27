import SwiftUI

/// One finger the player should use right now: which hand, which finger (1 = Thumb ... 5 = Pinky), which key.
struct HandGuideCue: Equatable, Hashable, Identifiable {
    let hand: PianoHand
    let finger: Int
    let midiNote: Int

    var id: String { "\(hand.rawValue)-\(finger)-\(midiNote)" }
}

/// Visual "Two Small Hands" finger guide.
///
/// Draws two stylized top-down (palm-down, as seen looking down at the keys) hands side by side:
/// - Left Hand (warm amber): fingers left-to-right are Pinky 5, Ring 4, Middle 3, Index 2, Thumb 1.
/// - Right Hand (electric cyan): fingers left-to-right are Thumb 1, Index 2, Middle 3, Ring 4, Pinky 5.
///
/// Fingers that should be pressed right now glow in their hand color with the target note name
/// (e.g. "C4") floating above the fingertip. Works for single notes, chords and two-hand chords.
struct HandGuideView: View {
    let targets: [HandGuideCue]
    /// Keys the player is currently holding down (optional; marks matching target fingers as pressed).
    var pressedNotes: Set<Int> = []
    /// Compact layout for docking above the on-screen keyboard during Practice / Play / Listen.
    var compact: Bool = false
    /// Which hands to show (respects the RH / LH hand filter).
    var handFilter: HandFilter = .both

    private var showLeft: Bool { handFilter != .right }
    private var showRight: Bool { handFilter != .left }

    var body: some View {
        HStack(alignment: .bottom, spacing: compact ? 6 : 22) {
            if showLeft {
                IllustratedHandView(hand: .left, targets: targets.filter { $0.hand == .left }, pressedNotes: pressedNotes, compact: compact)
            }
            if showLeft && showRight {
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(width: 1, height: compact ? 58 : 130)
            }
            if showRight {
                IllustratedHandView(hand: .right, targets: targets.filter { $0.hand == .right }, pressedNotes: pressedNotes, compact: compact)
            }
        }
        .padding(.horizontal, compact ? 10 : 18)
        .padding(.vertical, compact ? 3 : 8)
        .background(
            RoundedRectangle(cornerRadius: compact ? 14 : 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.07, green: 0.06, blue: 0.14).opacity(0.92), Color(red: 0.02, green: 0.02, blue: 0.05).opacity(0.92)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 14 : 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [PianoHand.left.guideColor.opacity(0.45), Color.white.opacity(0.12), PianoHand.right.guideColor.opacity(0.45)],
                        startPoint: .leading, endPoint: .trailing
                    ),
                    lineWidth: 1.2
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        guard !targets.isEmpty else { return "Hand guide: no finger needed right now" }
        let parts = targets.map { cue in
            "\(cue.hand.rawValue) hand finger \(cue.finger) on \(PianoGeometry.noteName(for: cue.midiNote))"
        }
        return "Hand guide: " + parts.joined(separator: ", ")
    }
}

// MARK: - One Illustrated Hand

struct IllustratedHandView: View {
    let hand: PianoHand
    let targets: [HandGuideCue]
    var pressedNotes: Set<Int> = []
    var compact: Bool = false

    /// Design canvas for one hand (points). Fingers point up; the wrist is at the bottom.
    static let designSize = CGSize(width: 176, height: 176)
    /// Extra headroom above the design canvas for floating note labels.
    static let labelHeadroom: CGFloat = 22

    private var accent: Color { hand.guideColor }

    var body: some View {
        let handHeight: CGFloat = compact ? 84 : 150
        let scale = handHeight / Self.designSize.height
        let labelSpace = Self.labelHeadroom * scale

        VStack(spacing: compact ? 1 : 3) {
            chordLabelRow
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: targets.isEmpty)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = targets.isEmpty ? 0.0 : 0.5 + 0.5 * sin(t * 5.2)
                Canvas { context, size in
                    draw(in: &context, size: size, scale: scale, labelSpace: labelSpace, pulse: pulse)
                }
                .frame(
                    width: Self.designSize.width * scale,
                    height: handHeight + labelSpace
                )
            }

            HStack(spacing: 4) {
                Text(hand == .left ? "L" : "R")
                    .font(.system(size: compact ? 8 : 10, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: compact ? 12 : 16, height: compact ? 12 : 16)
                    .background(accent, in: Circle())
                Text(hand == .left ? "LEFT HAND" : "RIGHT HAND")
                    .font(.system(size: compact ? 8 : 11, weight: .black, design: .rounded))
                    .tracking(compact ? 0.6 : 1.2)
                    .foregroundStyle(accent)
                    .fixedSize()
            }
        }
    }

    /// Chord note labels (note + finger) in a single non-overlapping row above the hand.
    @ViewBuilder
    private var chordLabelRow: some View {
        let ordered = targets.sorted { a, b in
            // Left-to-right across the drawn hand.
            let ka = hand == .left ? a.finger : -a.finger
            let kb = hand == .left ? b.finger : -b.finger
            return ka > kb
        }
        HStack(spacing: compact ? 3 : 5) {
            if targets.count > 1 {
                ForEach(ordered) { cue in
                    Text("\(PianoGeometry.noteName(for: cue.midiNote))·\(cue.finger)")
                        .font(.system(size: compact ? 10 : 13, weight: .black, design: .rounded))
                        .foregroundStyle(.black)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, compact ? 5 : 7)
                        .padding(.vertical, compact ? 1.5 : 3)
                        .background(accent, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                        .shadow(color: accent.opacity(0.8), radius: 4)
                }
            }
        }
        .frame(height: compact ? 16 : 22)
    }

    // MARK: Geometry

    private struct FingerSpec {
        let finger: Int
        let base: CGPoint
        let tip: CGPoint
        let width: CGFloat
    }

    /// Right-hand finger layout (left-to-right: Thumb 1, Index 2, Middle 3, Ring 4, Pinky 5).
    private static let rightFingers: [FingerSpec] = [
        FingerSpec(finger: 1, base: CGPoint(x: 50, y: 118), tip: CGPoint(x: 17, y: 84), width: 25),
        FingerSpec(finger: 2, base: CGPoint(x: 60, y: 80), tip: CGPoint(x: 55, y: 36), width: 23),
        FingerSpec(finger: 3, base: CGPoint(x: 82, y: 74), tip: CGPoint(x: 82, y: 20), width: 24),
        FingerSpec(finger: 4, base: CGPoint(x: 104, y: 78), tip: CGPoint(x: 108, y: 34), width: 22),
        FingerSpec(finger: 5, base: CGPoint(x: 123, y: 88), tip: CGPoint(x: 131, y: 58), width: 19)
    ]

    private func fingers() -> [FingerSpec] {
        if hand == .right { return Self.rightFingers }
        // Mirror horizontally for the left hand: Pinky 5 ... Thumb 1 left-to-right.
        let w = Self.designSize.width
        return Self.rightFingers.map {
            FingerSpec(finger: $0.finger, base: CGPoint(x: w - $0.base.x, y: $0.base.y), tip: CGPoint(x: w - $0.tip.x, y: $0.tip.y), width: $0.width)
        }
    }

    private func palmPath() -> Path {
        var p = Path()
        // Right-hand palm outline, clockwise from the thumb-side wrist.
        let pts: [(CGPoint, CGPoint, CGPoint)] = [
            // (curve end, control1, control2) — built with quad curves below
        ]
        _ = pts
        let mirror = hand == .left
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: mirror ? Self.designSize.width - x : x, y: y) }

        p.move(to: P(50, 172))
        p.addQuadCurve(to: P(40, 112), control: P(41, 146))          // outer thumb-side edge
        p.addQuadCurve(to: P(50, 80), control: P(40, 86))            // up to index knuckle
        p.addQuadCurve(to: P(82, 72), control: P(66, 70))            // across knuckles
        p.addQuadCurve(to: P(124, 86), control: P(106, 70))          // to pinky knuckle
        p.addQuadCurve(to: P(128, 122), control: P(133, 100))        // outer pinky-side edge
        p.addQuadCurve(to: P(112, 172), control: P(124, 150))        // down to wrist
        p.addQuadCurve(to: P(50, 172), control: P(81, 180))          // wrist bottom
        p.closeSubpath()
        return p
    }

    private func fingerPath(_ f: FingerSpec) -> Path {
        let dx = f.tip.x - f.base.x
        let dy = f.tip.y - f.base.y
        let len = max(1, hypot(dx, dy))
        // Unit vector along the finger, and perpendicular.
        let ux = dx / len, uy = dy / len
        let px = -uy, py = ux
        let r = f.width / 2
        // Extend slightly past the tip for a rounded fingertip and below the base into the palm.
        let tipC = CGPoint(x: f.tip.x, y: f.tip.y)
        let baseC = CGPoint(x: f.base.x - ux * r * 0.6, y: f.base.y - uy * r * 0.6)

        var p = Path()
        p.move(to: CGPoint(x: baseC.x + px * r, y: baseC.y + py * r))
        p.addLine(to: CGPoint(x: tipC.x + px * r, y: tipC.y + py * r))
        // Rounded tip: semicircle from +perp side to -perp side passing through the tip direction.
        p.addArc(
            center: tipC,
            radius: r,
            startAngle: .radians(atan2(py, px)),
            endAngle: .radians(atan2(-py, -px)),
            clockwise: false
        )
        // Ensure the arc went around the fingertip (through +u), not back through the base.
        // addArc chooses direction by clockwise flag; verify by sampling midpoint below if needed.
        p.addLine(to: CGPoint(x: baseC.x - px * r, y: baseC.y - py * r))
        p.addArc(
            center: baseC,
            radius: r,
            startAngle: .radians(atan2(-py, -px)),
            endAngle: .radians(atan2(py, px)),
            clockwise: false
        )
        p.closeSubpath()
        return p
    }

    /// Rounded finger built from a capsule polygon whose tip cap bulges outward.
    private func capsulePath(_ f: FingerSpec) -> Path {
        let dx = f.tip.x - f.base.x
        let dy = f.tip.y - f.base.y
        let len = max(1, hypot(dx, dy))
        let ux = dx / len, uy = dy / len
        let r = f.width / 2
        let tip = f.tip
        let base = CGPoint(x: f.base.x - ux * r * 0.8, y: f.base.y - uy * r * 0.8)

        var p = Path()
        let steps = 14
        // Tip cap: angles sweeping around the tip from the left side to the right side, bulging toward +u.
        let perpAngle = atan2(ux, -uy) // angle of a perpendicular... computed explicitly below
        _ = perpAngle
        let leftPerp = CGPoint(x: -uy, y: ux)
        let a0 = atan2(leftPerp.y, leftPerp.x)
        // Sweep from left perp, through +u, to right perp.
        let uAngle = atan2(uy, ux)
        // Determine sweep direction so the midpoint lands on +u.
        var sweep = uAngle - a0
        while sweep > .pi { sweep -= 2 * .pi }
        while sweep < -.pi { sweep += 2 * .pi }
        let dir: CGFloat = sweep >= 0 ? 1 : -1

        for i in 0...steps {
            let a = a0 + dir * .pi * CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: tip.x + cos(a) * r, y: tip.y + sin(a) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        // Base cap: continue around the base from right perp through -u to left perp.
        let rightPerpAngle = a0 + dir * .pi
        for i in 0...steps {
            let a = rightPerpAngle + dir * .pi * CGFloat(i) / CGFloat(steps)
            p.addLine(to: CGPoint(x: base.x + cos(a) * r, y: base.y + sin(a) * r))
        }
        p.closeSubpath()
        return p
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize, scale: CGFloat, labelSpace: CGFloat, pulse: Double) {
        var ctx = context
        ctx.translateBy(x: 0, y: labelSpace)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: (Self.designSize.width - 150) / 2, y: 0)

        let skinTop = Color(red: 0.96, green: 0.86, blue: 0.78)
        let skinBottom = Color(red: 0.80, green: 0.64, blue: 0.55)
        let outline = Color(red: 0.36, green: 0.24, blue: 0.20).opacity(0.85)
        let skin = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [skinTop, skinBottom]),
            startPoint: CGPoint(x: 75, y: 10),
            endPoint: CGPoint(x: 75, y: 176)
        )

        let specs = fingers()

        // Soft shadow under the hand
        var shadowCtx = ctx
        shadowCtx.addFilter(.shadow(color: .black.opacity(0.55), radius: 5, x: 0, y: 3))
        for f in specs { shadowCtx.fill(capsulePath(f), with: .color(skinBottom)) }
        shadowCtx.fill(palmPath(), with: .color(skinBottom))

        // Fingers (drawn before palm so the palm covers the finger bases smoothly)
        for f in specs {
            let path = capsulePath(f)
            let cue = targets.first { $0.finger == f.finger }
            if let cue {
                var glow = ctx
                glow.addFilter(.shadow(color: accent.opacity(0.95), radius: 9 + 6 * pulse))
                glow.fill(path, with: .color(accent))
                ctx.fill(path, with: .color(accent))
                // Bright core highlight
                ctx.fill(path, with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)]),
                    startPoint: CGPoint(x: f.tip.x, y: f.tip.y - f.width / 2),
                    endPoint: CGPoint(x: f.base.x, y: f.base.y)
                ))
                ctx.stroke(path, with: .color(.white.opacity(0.95)), lineWidth: 2.0)
                if pressedNotes.contains(cue.midiNote) {
                    ctx.stroke(path, with: .color(.white), lineWidth: 3.4)
                }
            } else {
                ctx.fill(path, with: skin)
                // Subtle inactive tint of the hand color so each hand reads as Left / Right.
                ctx.fill(path, with: .color(accent.opacity(0.16)))
                ctx.stroke(path, with: .color(outline), lineWidth: 1.4)
            }
        }

        // Palm
        let palm = palmPath()
        ctx.fill(palm, with: skin)
        ctx.fill(palm, with: .color(accent.opacity(targets.isEmpty ? 0.14 : 0.20)))
        ctx.stroke(palm, with: .color(outline), lineWidth: 1.6)

        // Palm crease hints
        var crease = Path()
        let mirror = hand == .left
        func mx(_ x: CGFloat) -> CGFloat { mirror ? Self.designSize.width - x : x }
        crease.move(to: CGPoint(x: mx(58), y: 128))
        crease.addQuadCurve(to: CGPoint(x: mx(112), y: 112), control: CGPoint(x: mx(86), y: 132))
        ctx.stroke(crease, with: .color(outline.opacity(0.35)), lineWidth: 1.2)

        // Finger number badges (1–5) near each fingertip
        for f in specs {
            let cue = targets.first { $0.finger == f.finger }
            let dx = f.tip.x - f.base.x
            let dy = f.tip.y - f.base.y
            let len = max(1, hypot(dx, dy))
            let inset = f.width * 0.52
            let center = CGPoint(x: f.tip.x - dx / len * inset, y: f.tip.y - dy / len * inset)
            let badgeR: CGFloat = f.finger == 5 ? 7.6 : 8.6
            let badgeRect = CGRect(x: center.x - badgeR, y: center.y - badgeR, width: badgeR * 2, height: badgeR * 2)
            if cue != nil {
                ctx.fill(Path(ellipseIn: badgeRect), with: .color(.white.opacity(0.96)))
            } else {
                ctx.fill(Path(ellipseIn: badgeRect), with: .color(Color.black.opacity(0.55)))
                ctx.stroke(Path(ellipseIn: badgeRect), with: .color(accent.opacity(0.85)), lineWidth: 1.2)
            }
            let label = Text("\(f.finger)")
                .font(.system(size: 11.5, weight: .black, design: .rounded))
                .foregroundStyle(cue != nil ? Color.black : Color.white.opacity(0.92))
            ctx.draw(label, at: center)

            // Single target: floating note name right above that fingertip.
            if let cue, targets.count == 1 {
                let name = PianoGeometry.noteName(for: cue.midiNote)
                let resolved = ctx.resolve(Text(name).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(Color.black))
                let textSize = resolved.measure(in: CGSize(width: 80, height: 30))
                let pillW = textSize.width + 12
                let pillH: CGFloat = 19
                let tipEnd = CGPoint(x: f.tip.x + dx / len * (f.width / 2), y: f.tip.y + dy / len * (f.width / 2))
                var cy = tipEnd.y - pillH / 2 - 5
                var cx = tipEnd.x + (f.finger == 1 ? (mirror ? 8 : -8) : 0)
                cx = min(max(cx, pillW / 2 + 1 - 13), 150 - pillW / 2 - 1 + 13)
                cy = max(cy, -labelSpace / scale + pillH / 2 + 1)
                let pill = CGRect(x: cx - pillW / 2, y: cy - pillH / 2, width: pillW, height: pillH)
                var pillCtx = ctx
                pillCtx.addFilter(.shadow(color: accent.opacity(0.9), radius: 5 + 3 * pulse))
                pillCtx.fill(Path(roundedRect: pill, cornerRadius: pillH / 2), with: .color(accent))
                ctx.stroke(Path(roundedRect: pill, cornerRadius: pillH / 2), with: .color(.white.opacity(0.95)), lineWidth: 1.3)
                ctx.draw(resolved, at: CGPoint(x: cx, y: cy))
            }
        }

        // Chords: one evenly spaced row of note labels above the hand (never overlapping),
        // ordered left-to-right, each tagged with its finger number. Drawn at a legible minimum size.
        if false && targets.count > 1 {
            let ordered = specs.compactMap { f in targets.first { $0.finger == f.finger }.map { (f, $0) } }
            let n = CGFloat(max(1, ordered.count))
            let slot = Self.designSize.width / n
            let pillH: CGFloat = max(20, 17 / scale)
            let fontSize: CGFloat = max(12.5, 10.5 / scale)
            let cy = -labelSpace / scale + pillH / 2 + 2
            for (i, pair) in ordered.enumerated() {
                let cue = pair.1
                let name = "\(PianoGeometry.noteName(for: cue.midiNote))·\(cue.finger)"
                let resolved = ctx.resolve(Text(name).font(.system(size: fontSize, weight: .black, design: .rounded)).foregroundStyle(Color.black))
                let textSize = resolved.measure(in: CGSize(width: 200, height: 60))
                let pillW = max(slot - 3, textSize.width + 8)
                let cx = slot * (CGFloat(i) + 0.5) - (Self.designSize.width - 150) / 2
                let pill = CGRect(x: cx - pillW / 2, y: cy - pillH / 2, width: pillW, height: pillH)
                var pillCtx = ctx
                pillCtx.addFilter(.shadow(color: accent.opacity(0.9), radius: 4 + 3 * pulse))
                pillCtx.fill(Path(roundedRect: pill, cornerRadius: pillH / 2), with: .color(accent))
                ctx.stroke(Path(roundedRect: pill, cornerRadius: pillH / 2), with: .color(.white.opacity(0.95)), lineWidth: 1.2)
                ctx.draw(resolved, at: CGPoint(x: cx, y: cy))
            }
        }
    }
}
