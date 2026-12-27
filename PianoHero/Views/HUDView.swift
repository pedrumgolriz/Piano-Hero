import SwiftUI

struct HUDView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var bleManager: BLEMIDIManager
    let onBackToLibrary: () -> Void
    let onOpenBluetooth: () -> Void
    let onOpenSettings: () -> Void
    let onImportFile: () -> Void

    static let listenCyan = Color(red: 0.15, green: 0.88, blue: 1.00)
    static let practiceEmerald = Color(red: 0.22, green: 0.94, blue: 0.60)
    static let playGold = Color(red: 1.0, green: 0.78, blue: 0.16)

    static func modeColor(_ m: GameMode) -> Color {
        switch m {
        case .listen: return listenCyan
        case .practice: return practiceEmerald
        case .play: return playGold
        }
    }


    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                topBar
                if engine.mode == .practice {
                    practiceTierPill
                } else if engine.mode == .play {
                    playTierPill
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)

            ZStack {
                if engine.mode == .listen {
                    VStack {
                        listenDemoPill
                            .padding(.top, 12)
                        Spacer()
                    }
                } else {
                    HStack(alignment: .center) {
                        if engine.mode == .practice {
                            // Practice: encouraging progress instead of arcade score / multiplier / Stage Boost.
                            practiceProgressCluster
                                .padding(.leading, 16)
                        } else {
                            leftArcadeCluster
                                .padding(.leading, 16)
                        }
                        Spacer()
                        if engine.mode != .practice {
                            rightStageMeter
                                .padding(.trailing, 16)
                        }
                    }
                }

                // Play Mode 1-Bar Count-In Overlay (1 -> 2 -> 3 -> 4 -> GO!)
                if let countText = engine.countInDisplayText {
                    countInOverlay(countText)
                }

                // Center Floating Judgement & Practice Wait Banner
                VStack(spacing: 10) {
                    if let banner = engine.streakBannerText {
                        Text(banner)
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: engine.isStageBoostActive
                                        ? [Color.cyan, Color.white]
                                        : [Color(red: 1.0, green: 0.88, blue: 0.25), Color(red: 1.0, green: 0.45, blue: 0.15)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                            .shadow(color: (engine.isStageBoostActive ? Color.cyan : Color.orange).opacity(0.65), radius: 10)
                    }

                    if engine.mode == .practice && engine.isWaitingForInput {
                        practiceWaitBanner
                    } else if engine.mode != .listen, let fj = engine.floatingJudgement {
                        judgementPopup(fj)
                    }
                }
                .frame(maxHeight: .infinity, alignment: engine.displayStyle == .sheet ? .bottom : .center)
                .padding(.bottom, engine.displayStyle == .sheet ? 36 : 0)
                .offset(y: engine.displayStyle == .sheet ? 0 : -44)

                if engine.showFingerGuides {
                    VStack {
                        Spacer()
                        handFingerLegendPill
                            .padding(.bottom, 6)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }


    private var heroSheetTogglePill: some View {
        HStack(spacing: 2) {
            ForEach(DisplayStyle.allCases) { style in
                let active = engine.displayStyle == style
                let bg: Color = active
                    ? (style == .hero ? Color(red: 0.96, green: 0.30, blue: 0.72) : Color(red: 0.98, green: 0.94, blue: 0.82))
                    : Color.clear
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        engine.displayStyle = style
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: style == .hero ? "sparkles" : "music.quarternote.3")
                            .font(.system(size: 9, weight: .black))
                        Text(style.rawValue.uppercased())
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(active ? .black : .white.opacity(0.78))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(bg, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(3)
        .background(Color.black.opacity(0.55), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        .help("Toggle between Arcade Highway and Grand Staff Sheet Music")
    }

    private var topBarFingerToggle: some View {
        Button {
            engine.showFingerGuides.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "hand.raised.fingers.spread.fill")
                    .font(.system(size: 10, weight: .bold))
                Text("1–5")
                    .font(.system(size: 10, weight: .black, design: .rounded))
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(engine.showFingerGuides ? .black : .white.opacity(0.75))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                engine.showFingerGuides ? Self.listenCyan : Color.white.opacity(0.12),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help("Toggle Hand & Finger Guides (1=Thumb ... 5=Pinky)")
    }

    private var handFingerLegendPill: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Text("L")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: 15, height: 15)
                    .background(PianoHand.left.guideColor, in: Circle())
                Text("Left Hand")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(PianoHand.left.guideColor)
            }
            Text("|")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.3))
            HStack(spacing: 5) {
                Text("R")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: 15, height: 15)
                    .background(PianoHand.right.guideColor, in: Circle())
                Text("Right Hand")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(PianoHand.right.guideColor)
            }
            Text("•")
                .foregroundStyle(.white.opacity(0.4))
            Text("1=Thumb … 5=Pinky")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.82))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.72), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    /// Width available to the top bar, measured live so the layout can adapt per device/orientation.
    /// Width of the player stage, supplied by ContentView (a GeometryReader there knows the real size).
    var availableWidth: CGFloat = 0
    private var topBarWidth: CGFloat { availableWidth }
    /// Minimum bar width that fits every control plus the Sound pill on one row.
    private static let singleRowMinWidth: CGFloat = 1240

    private var modeSegmentedPill: some View {
        HStack(spacing: 2) {
            ForEach(GameMode.allCases) { m in
                let active = engine.mode == m
                Button {
                    if engine.song != nil, engine.mode != m {
                        engine.switchMode(m)
                    }
                } label: {
                    HStack(spacing: 4) {
                        if m == .listen {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 9, weight: .black))
                        }
                        Text(m.rawValue.uppercased())
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(active ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            active ? Self.modeColor(m) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.black.opacity(0.55), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: - Top Translucent Stage Bar

    private var topBar: some View {
        // Keep the single-row bar whenever it fits (macOS, wide iPad landscape).
        // On narrower widths (iPad portrait, iPhone) the Sound pill moves to its own
        // slim row underneath so nothing in the main row gets squeezed or wraps.
        // Width-driven layout (ViewThatFits can't be used here: flexible children like the
        // progress bar let an over-wide row report that it "fits" by compressing its pills).
        //  1. Wide (macOS, large iPad landscape): everything, including Sound, on one row.
        //  2. Medium (iPad portrait / landscape): Sound moves to a slim second row.
        //  3. Narrow (iPhone portrait): the main row scrolls horizontally, Sound on the second row.
        Group {
            if topBarWidth >= Self.singleRowMinWidth {
                topBarRow(includeSound: true)
            } else {
                // iPad / iPhone: the original controls keep their natural size on a horizontally
                // scrollable row (nothing squeezed or wrapped), and Sound sits on a slim row below.
                VStack(alignment: .trailing, spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        topBarRow(includeSound: false)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    PianoSoundButton(style: .player, song: engine.song)
                        .padding(.trailing, 12)
                }
            }
        }
        // Measure the width the parent offers (not the row's own ideal width, which can be
        // wider than the screen and would otherwise lock the layout into the single-row mode).
        .frame(maxWidth: .infinity)
    }

    private func topBarRow(includeSound: Bool) -> some View {
        let row = HStack(spacing: 10) {
            Button(action: onBackToLibrary) {
                Label("Songs", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)

            // Song Title + Compact Progress Bar (never truncates short titles!)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(engine.song?.title ?? "PianoHero")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: true, vertical: false)
                    if let diff = engine.song?.difficulty {
                        Text(diff.rawValue)
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(diff.color, in: Capsule())
                    }
                    if engine.isCareerGig {
                        Text("60s GIG")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.black)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color(red: 1.0, green: 0.82, blue: 0.22), in: Capsule())
                            .help("Career gig: 60 seconds of the song's most recognizable part")
                    }
                    if let vsPlayer = engine.activeVersusPlayer {
                        HStack(spacing: 4) {
                            Text("VS")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .tracking(0.8)
                            Text("\(vsPlayer.avatarEmoji) \(vsPlayer.name)")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.black)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(vsPlayer.accentColor, in: Capsule())
                        if engine.isVersusShortExcerpt {
                            Text("60s")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.cyan, in: Capsule())
                        }
                    }
                }
                progressScrubberBar
            }

            if engine.song?.id == BuiltInSongs.furEliseId {
                Button(action: { engine.toggleFurEliseKey() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "tuningfork")
                            .font(.system(size: 11, weight: .bold))
                        Text(engine.furEliseInAMajor ? "A Major" : "A Minor")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(engine.furEliseInAMajor ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        engine.furEliseInAMajor
                            ? Color(red: 1.0, green: 0.84, blue: 0.25)
                            : Color(red: 0.45, green: 0.22, blue: 0.85),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 6)

            modeSegmentedPill

            if includeSound {
                PianoSoundButton(style: .player, song: engine.song)
            }

            heroSheetTogglePill
            if engine.mode != .practice {
                topBarFingerToggle
            }

            Menu {
                ForEach([0.5, 0.6, 0.7, 0.75, 0.8, 0.9, 1.0], id: \.self) { spd in
                    Button("\(Int(round(spd * 100)))% Speed") { engine.speedMultiplier = spd }
                }
            } label: {
                Text("\(Int(round(engine.speedMultiplier * 100)))%")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(engine.autoRampEnabled ? Color(red: 1.0, green: 0.78, blue: 0.18) : .white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)

            transposeMenu
            if engine.mode != .listen {
                metronomeToggleButton
            }

            Menu {
                ForEach(HandFilter.allCases) { hf in
                    Button {
                        engine.setHandFilter(hf)
                    } label: {
                        if engine.handFilter == hf {
                            Label(hf.rawValue, systemImage: "checkmark")
                        } else {
                            Text(hf.rawValue)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(engine.handFilter.rawValue)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.white)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.14), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: true, vertical: false)

            Button(action: { engine.togglePause() }) {
                Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)

            Button(action: { engine.restart() }) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)

            Button(action: onOpenBluetooth) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(bleManager.isConnected ? Color(red: 0.16, green: 0.95, blue: 0.45) : Color.orange)
                        .frame(width: 8, height: 8)
                        .shadow(color: bleManager.isConnected ? .green : .orange, radius: 4)
                    Text(bleManager.isConnected ? (bleManager.connectedPeripheralName ?? "Piano") : "Connect Piano")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.13), in: Capsule())
                .overlay(Capsule().strokeBorder(bleManager.isConnected ? Color.green.opacity(0.5) : Color.orange.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button(action: onImportFile) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial.opacity(0.85), in: RoundedRectangle(cornerRadius: 16))
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        return row
    }

    // MARK: - Compact Left Arcade Cluster (tucked cleanly left of the chrome rail!)

    private var leftArcadeCluster: some View {
        VStack(alignment: .center, spacing: 12) {
            // Rolling Score Plate
            VStack(spacing: 2) {
                Text("SCORE")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(2.0)
                    .foregroundStyle(Color.white.opacity(0.65))
                Text(engine.score.formatted())
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 0.85, green: 0.92, blue: 1.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: (engine.isStageBoostActive ? Color.cyan : Color.purple).opacity(0.85), radius: 8)
            }
            .frame(width: 136)
            .padding(.vertical, 9)
            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1.2
                    )
            )

            // Circular Neon Multiplier Dial
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.78))
                    .frame(width: 82, height: 82)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 2))

                let segs = min(10, engine.streak % 10 == 0 && engine.streak > 0 ? 10 : engine.streak % 10)
                let ringColor: Color = engine.isStageBoostActive
                    ? .cyan
                    : (engine.baseMultiplier >= 4 ? Color(red: 1.0, green: 0.25, blue: 0.80) : Color(red: 1.0, green: 0.78, blue: 0.16))
                Circle()
                    .trim(from: 0, to: CGFloat(segs) / 10.0)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 68, height: 68)
                    .shadow(color: ringColor.opacity(0.9), radius: 7)

                VStack(spacing: -2) {
                    Text("\(engine.effectiveMultiplier)x")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(ringColor)
                        .shadow(color: ringColor.opacity(0.9), radius: 6)
                    Text("\(engine.streak) STREAK")
                        .font(.system(size: 8.5, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }

            // Stage Boost Bar (stacked cleanly underneath — never overlaps rail!)
            VStack(spacing: 5) {
                Text(engine.isStageBoostActive ? "BOOSTED!" : "STAGE BOOST")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(engine.stageBoost >= 0.5 || engine.isStageBoostActive ? Color.cyan : Color.white.opacity(0.65))

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.75))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.0, green: 0.65, blue: 1.0), Color(red: 0.25, green: 1.0, blue: 1.0)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: g.size.width * max(0, min(1, engine.stageBoost)))
                            .shadow(color: .cyan.opacity(0.9), radius: 6)
                    }
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                }
                .frame(width: 112, height: 10)

                // Boost activates automatically at full charge — no tap needed.
                if engine.isStageBoostActive {
                    Text("ACTIVE! 2X")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Color.cyan, in: Capsule())
                        .shadow(color: .cyan.opacity(0.8), radius: 6)
                } else {
                    HStack(spacing: 6) {
                        Text("AUTO")
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(Color.cyan.opacity(0.85))
                        Text(String(format: "%.0f%% ACC", engine.accuracy))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: 136)
            .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        }
        .offset(y: -36)
    }

    // MARK: - Practice Progress Cluster (encouraging, no arcade score)

    private var practiceProgressCluster: some View {
        let emerald = Self.practiceEmerald
        let total = max(1, engine.activeNotes.count)
        let done = min(total, engine.perfectCount + engine.greatCount + engine.goodCount)
        let frac = CGFloat(done) / CGFloat(total)
        return VStack(alignment: .center, spacing: 12) {
            VStack(spacing: 2) {
                Text("PRACTICE")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(2.0)
                    .foregroundStyle(emerald)
                Text("\(done) / \(total)")
                    .font(.system(size: 24, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                Text("NOTES")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(width: 136)
            .padding(.vertical, 9)
            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(emerald.opacity(0.45), lineWidth: 1.2))

            VStack(spacing: 5) {
                Text("\(engine.streak) STREAK")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.22))
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.75))
                        Capsule()
                            .fill(emerald)
                            .frame(width: g.size.width * max(0, min(1, frac)))
                    }
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                }
                .frame(width: 112, height: 8)
                Text("BEST \(engine.maxStreak)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: 136)
            .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        }
        .offset(y: -36)
    }

    // MARK: - Authentic Curved Arcade Stage Meter Gauge

    private var rightStageMeter: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.black.opacity(0.72))
                    .frame(width: 126, height: 148)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom),
                                lineWidth: 1.4
                            )
                    )

                VStack(spacing: 4) {
                    Text("STAGE METER")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.75))

                    // Curved Arcade Speedometer Arc (Red -> Yellow -> Green) + Live Needle
                    ZStack {
                        // Red zone (left)
                        Circle()
                            .trim(from: 0.0, to: 0.16)
                            .stroke(Color(red: 1.0, green: 0.18, blue: 0.26), style: StrokeStyle(lineWidth: 12, lineCap: .butt))
                            .rotationEffect(.degrees(180))
                            .frame(width: 84, height: 84)
                        // Yellow zone (middle)
                        Circle()
                            .trim(from: 0.17, to: 0.33)
                            .stroke(Color(red: 1.0, green: 0.82, blue: 0.12), style: StrokeStyle(lineWidth: 12, lineCap: .butt))
                            .rotationEffect(.degrees(180))
                            .frame(width: 84, height: 84)
                        // Green zone (right)
                        Circle()
                            .trim(from: 0.34, to: 0.50)
                            .stroke(Color(red: 0.14, green: 0.94, blue: 0.44), style: StrokeStyle(lineWidth: 12, lineCap: .butt))
                            .rotationEffect(.degrees(180))
                            .frame(width: 84, height: 84)
                            .shadow(color: Color.green.opacity(0.6), radius: 6)

                        // Glowing Needle
                        let angle = -90.0 + max(0.03, min(0.97, engine.stageMeter)) * 180.0
                        Capsule()
                            .fill(Color.white)
                            .frame(width: 3.5, height: 34)
                            .offset(y: -15)
                            .rotationEffect(.degrees(angle))
                            .shadow(color: .white, radius: 5)

                        // Chrome center pivot cap
                        Circle()
                            .fill(
                                RadialGradient(colors: [.white, Color(white: 0.45)], center: .topLeading, startRadius: 1, endRadius: 8)
                            )
                            .frame(width: 12, height: 12)
                    }
                    .frame(width: 96, height: 58)
                    .offset(y: 18)

                    Text(engine.stageMeter >= 0.66 ? "ON FIRE!" : (engine.stageMeter >= 0.33 ? "GROOVING" : "DANGER"))
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(
                            engine.stageMeter >= 0.66
                                ? Color(red: 0.2, green: 0.96, blue: 0.48)
                                : (engine.stageMeter >= 0.33 ? Color.yellow : Color.red)
                        )
                        .padding(.top, 14)
                }
            }
        }
        .offset(y: -36)
    }

    private func judgementPopup(_ fj: FloatingJudgement) -> some View {
        VStack(spacing: 2) {
            Text(fj.judgement.rawValue)
                .font(.system(size: 38, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, fj.judgement.color],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: fj.judgement.color.opacity(0.95), radius: 14)
                .shadow(color: .black, radius: 3, y: 2)

            if let hint = fj.timingHint {
                Text(hint)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(2.0)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.55), in: Capsule())
            }
        }
    }

    // MARK: - Practice Tier Pill (EASY | MEDIUM | HARD | FULL + LOOP)

    private var practiceTierPill: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(PracticeDifficulty.allCases) { tier in
                    let active = engine.practiceDifficulty == tier
                    Button {
                        engine.selectPracticeDifficulty(tier)
                    } label: {
                        Text(tier.shortLabel)
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(active ? .black : tier.color.opacity(0.95))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? tier.color : Color.clear, in: Capsule())
                            .shadow(color: active ? tier.color.opacity(0.75) : .clear, radius: 6)
                    }
                    .buttonStyle(.plain)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 1, height: 14)
                    .padding(.horizontal, 2)

                Button {
                    engine.togglePracticeFullSong()
                } label: {
                    Text("FULL SONG")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(0.5)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(engine.practiceFullSong ? .black : .white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            engine.practiceFullSong
                                ? Color(red: 0.72, green: 0.55, blue: 1.0)
                                : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help("Practice the Full Song with the selected tier")
            }
            .padding(3)
            .background(Color.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(engine.practiceDifficulty.color.opacity(0.55), lineWidth: 1))
            .help(engine.practiceTierSummary)

            Button {
                engine.loopPracticeSection.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "repeat")
                        .font(.system(size: 11, weight: .bold))
                    Text("LOOP")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(engine.loopPracticeSection ? .black : .white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    engine.loopPracticeSection
                        ? Color(red: 0.15, green: 0.92, blue: 1.0)
                        : Color.white.opacity(0.12),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .help("Repeat this practice passage")

            // A-B Loop Marker Controls
            HStack(spacing: 2) {
                Button {
                    engine.setLoopPointA()
                } label: {
                    Text("A")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(engine.loopPointA != nil ? .black : .white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            engine.loopPointA != nil ? Color(red: 0.15, green: 0.92, blue: 1.0) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help("Set Loop Start (A) at current time")

                Button {
                    engine.setLoopPointB()
                } label: {
                    Text("B")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(engine.loopPointB != nil ? .black : .white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            engine.loopPointB != nil ? Color(red: 1.0, green: 0.80, blue: 0.18) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help("Set Loop End (B) at current time and loop A–B")

                if engine.loopPointA != nil || engine.loopPointB != nil {
                    Button {
                        engine.clearABLoop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .help("Clear A–B loop markers")
                }
            }
            .padding(2)
            .background(Color.black.opacity(0.5), in: Capsule())
            .overlay(
                Capsule().strokeBorder(
                    engine.hasValidABLoop ? Color(red: 0.15, green: 0.92, blue: 1.0).opacity(0.7) : Color.white.opacity(0.2),
                    lineWidth: 1
                )
            )

            // Auto-Ramp Speed Trainer (+5% per clean loop up to 100%)
            Button {
                engine.toggleAutoRamp()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gauge.with.needle.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("RAMP")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(engine.autoRampEnabled ? .black : .white.opacity(0.8))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    engine.autoRampEnabled
                        ? Color(red: 1.0, green: 0.56, blue: 0.14)
                        : Color.white.opacity(0.12),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .help("Auto-Ramp Speed Trainer: +5% speed each time you finish a loop cleanly up to 100%")

            Button {
                engine.practiceStrictChords.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: engine.practiceStrictChords ? "checkmark.seal.fill" : "seal")
                        .font(.system(size: 11, weight: .bold))
                    Text("STRICT")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(engine.practiceStrictChords ? .black : .white.opacity(0.7))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    engine.practiceStrictChords
                        ? Color(red: 1.0, green: 0.80, blue: 0.18)
                        : Color.white.opacity(0.10),
                    in: Capsule()
                )
                .overlay(
                    Capsule().strokeBorder(
                        engine.practiceStrictChords ? Color.clear : Color.white.opacity(0.22),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(.plain)
            .help(engine.practiceStrictChords
                  ? "Strict Mode ON: every key of a chord must be held down together"
                  : "Strict Mode OFF: chord notes can be checked off one at a time")

            Button {
                engine.showFingerGuides.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "hand.raised.fingers.spread.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("FINGERS")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(engine.showFingerGuides ? .black : .white.opacity(0.7))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    engine.showFingerGuides
                        ? Self.listenCyan
                        : Color.white.opacity(0.10),
                    in: Capsule()
                )
                .overlay(
                    Capsule().strokeBorder(
                        engine.showFingerGuides ? Color.clear : Color.white.opacity(0.22),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(.plain)
            .help("Show or hide Left/Right Hand & Finger (1–5) guides")

            Text(engine.practiceTierSummary)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(engine.practiceDifficulty.color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(Capsule().strokeBorder(engine.practiceDifficulty.color.opacity(0.45), lineWidth: 1))
        }
    }

    // MARK: - Play Mode Difficulty Pill (EASY | MEDIUM | HARD) on its own secondary strip

    private var playTierPill: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(PracticeDifficulty.allCases) { tier in
                    let active = engine.playDifficulty == tier
                    Button {
                        engine.selectPlayDifficulty(tier)
                    } label: {
                        Text(tier.shortLabel)
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(active ? .black : tier.color.opacity(0.95))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? tier.color : Color.clear, in: Capsule())
                            .shadow(color: active ? tier.color.opacity(0.75) : .clear, radius: 6)
                    }
                    .buttonStyle(.plain)
                    .help(Self.playTierHelp(tier))
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(engine.playDifficulty.color.opacity(0.55), lineWidth: 1))

            Text(Self.playTierHands(engine.playDifficulty, handFilter: engine.handFilter))
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(engine.playDifficulty.color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(Capsule().strokeBorder(engine.playDifficulty.color.opacity(0.45), lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }

    static func playTierHands(_ tier: PracticeDifficulty, handFilter: HandFilter) -> String {
        switch tier {
        case .easy: return handFilter == .left ? "LEFT HAND" : "RIGHT HAND"
        case .medium: return "2 HANDS • SIMPLIFIED"
        case .hard: return "FULL ARRANGEMENT"
        }
    }

    static func playTierHelp(_ tier: PracticeDifficulty) -> String {
        switch tier {
        case .easy: return "Easy: the full song with the right-hand melody only"
        case .medium: return "Medium: the full song with simplified two-hand parts"
        case .hard: return "Hard: the full song with the complete arrangement"
        }
    }

    // MARK: - Listen Mode Demo Player Pill

    private var listenDemoPill: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: engine.isPaused ? "pause.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12, weight: .black))
                Text(engine.isPaused ? "LISTENING • PAUSED" : "LISTENING • DEMO PLAYER")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(Self.listenCyan)

            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: 1, height: 18)

            Button {
                engine.switchMode(.practice)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "hand.raised.fill")
                    Text("Practice This")
                }
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Self.practiceEmerald, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                engine.switchMode(.play)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                    Text("Play This")
                }
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Self.playGold, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.66), in: Capsule())
        .overlay(Capsule().strokeBorder(Self.listenCyan.opacity(0.55), lineWidth: 1.2))
        .shadow(color: Self.listenCyan.opacity(0.35), radius: 10)
    }

    private var practiceWaitBanner: some View {
        let details = engine.waitingNoteDetails
        let lhNotes = details.filter { $0.hand == .left }
        let rhNotes = details.filter { $0.hand == .right }
        let fallbackNames = engine.waitingNotes.sorted().map { PianoGeometry.noteName(for: $0) }.joined(separator: "  +  ")

        return VStack(spacing: 6) {
            Text("PRACTICE • PLAY TO CONTINUE")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.8)
                .foregroundStyle(Color(red: 0.25, green: 0.98, blue: 0.65))

            if engine.showFingerGuides && !details.isEmpty {
                HStack(spacing: 14) {
                    if !lhNotes.isEmpty {
                        handWaitCluster(label: "LH", hand: .left, notes: lhNotes)
                    }
                    if !lhNotes.isEmpty && !rhNotes.isEmpty {
                        Text("•")
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    if !rhNotes.isEmpty {
                        handWaitCluster(label: "RH", hand: .right, notes: rhNotes)
                    }
                }
            } else {
                Text(fallbackNames)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: Color(red: 1.0, green: 0.20, blue: 0.45), radius: 10)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color(red: 1.0, green: 0.25, blue: 0.48), lineWidth: 2)
        )
        .shadow(color: Color(red: 1.0, green: 0.18, blue: 0.42).opacity(0.55), radius: 14)
    }

    private func handWaitCluster(label: String, hand: PianoHand, notes: [PianoNote]) -> some View {
        let formatted = notes.map { n in
            if let f = n.finger {
                return "\(n.noteName) (\(f))"
            }
            return n.noteName
        }.joined(separator: " + ")

        return HStack(spacing: 7) {
            Text(label)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(hand.guideColor, in: Capsule())
            Text(formatted)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: hand.guideColor.opacity(0.75), radius: 8)
        }
    }

    private var progressScrubberBar: some View {
        GeometryReader { g in
            let frac = max(0, min(1, engine.playbackProgressFraction))
            let w = max(1, g.size.width)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: 6)

                if let aFrac = engine.loopPointAFraction, let bFrac = engine.loopPointBFraction, bFrac > aFrac {
                    Capsule()
                        .fill(Color(red: 0.15, green: 0.92, blue: 1.0).opacity(0.38))
                        .frame(width: max(4, w * (bFrac - aFrac)), height: 6)
                        .offset(x: w * aFrac)
                }

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: engine.isStageBoostActive
                                ? [.cyan, .blue]
                                : [Color(red: 1.0, green: 0.32, blue: 0.65), Color(red: 1.0, green: 0.78, blue: 0.16)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * frac, height: 6)

                if let aFrac = engine.loopPointAFraction {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(red: 0.15, green: 0.92, blue: 1.0))
                        .frame(width: 3, height: 12)
                        .offset(x: max(0, min(w - 3, w * aFrac - 1.5)))
                }

                if let bFrac = engine.loopPointBFraction {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(red: 1.0, green: 0.80, blue: 0.18))
                        .frame(width: 3, height: 12)
                        .offset(x: max(0, min(w - 3, w * bFrac - 1.5)))
                }

                Circle()
                    .fill(.white)
                    .frame(width: 10, height: 10)
                    .shadow(color: Color.white.opacity(0.75), radius: 3)
                    .offset(x: max(0, min(w - 10, w * frac - 5)))
            }
            .frame(height: 14)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        let f = max(0, min(1, Double(val.location.x / w)))
                        engine.scrub(toFraction: f)
                    }
            )
        }
        .frame(width: 185, height: 14)
        .help("Click or drag to scrub anywhere in the song")
    }

    private var transposeMenu: some View {
        let st = engine.transposeSemitones
        return Menu {
            ForEach((-6...6).reversed(), id: \.self) { val in
                Button {
                    engine.setTranspose(val)
                } label: {
                    let label = val == 0 ? "0 (Original Key)" : (val > 0 ? "+\(val) semitones" : "\(val) semitones")
                    if engine.transposeSemitones == val {
                        Label(label, systemImage: "checkmark")
                    } else {
                        Text(label)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "tuningfork")
                    .font(.system(size: 10, weight: .bold))
                Text(st == 0 ? "KEY 0" : (st > 0 ? "KEY +\(st)" : "KEY \(st)"))
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .monospacedDigit()
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(st != 0 ? .black : .white.opacity(0.88))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                st != 0 ? Color(red: 1.0, green: 0.80, blue: 0.18) : Color.white.opacity(0.12),
                in: Capsule()
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: true, vertical: false)
        .help("Transpose song pitch (-6 to +6 semitones)")
    }

    private var metronomeToggleButton: some View {
        Button {
            engine.metronomeEnabled.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "metronome.fill")
                    .font(.system(size: 10, weight: .bold))
                Text("CLICK")
                    .font(.system(size: 10, weight: .black, design: .rounded))
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(engine.metronomeEnabled ? .black : .white.opacity(0.8))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                engine.metronomeEnabled
                    ? Color(red: 0.20, green: 0.92, blue: 0.50)
                    : Color.white.opacity(0.12),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help("Toggle beat metronome click track")
    }

    private func countInOverlay(_ text: String) -> some View {
        let isGo = (text == "GO!")
        return VStack(spacing: 6) {
            Text(text)
                .id(engine.countInBeatNumber)
                .font(.system(size: isGo ? 76 : 92, weight: .black, design: .rounded))
                .tracking(isGo ? 4 : 0)
                .foregroundStyle(
                    LinearGradient(
                        colors: isGo
                            ? [Color(red: 0.20, green: 0.96, blue: 0.55), Color(red: 0.15, green: 0.92, blue: 1.0)]
                            : [Color.white, Color(red: 1.0, green: 0.80, blue: 0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: (isGo ? Color.cyan : Color.orange).opacity(0.85), radius: 18)
                .transition(.scale(scale: 0.55).combined(with: .opacity))
            if !isGo {
                Text("GET READY")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(3.0)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 20)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder((isGo ? Color.cyan : Color(red: 1.0, green: 0.80, blue: 0.18)).opacity(0.6), lineWidth: 2)
        )
        .animation(.spring(response: 0.22, dampingFraction: 0.65), value: engine.countInBeatNumber)
    }
}
