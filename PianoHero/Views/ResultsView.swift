import SwiftUI

struct ResultsView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var profileStore: PlayerProfileStore
    let onReplay: () -> Void
    let onSwitchMode: () -> Void
    let onLibrary: () -> Void
    var onNextCareerSong: (() -> Void)? = nil
    var onBackToCareer: (() -> Void)? = nil

    var body: some View {
        if engine.mode == .listen {
            listenCompleteView
        } else if engine.mode == .practice {
            practiceCompleteView
        } else {
            scoredResultsView
        }
    }

    // MARK: - Listen Mode completion (no score / grade — it's a demo)

    private var listenCompleteView: some View {
        let cyan = Color(red: 0.15, green: 0.88, blue: 1.00)
        return ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.05, blue: 0.12),
                    Color(red: 0.04, green: 0.10, blue: 0.22),
                    Color(red: 0.02, green: 0.02, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [cyan.opacity(0.26), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(cyan.opacity(0.16))
                        .frame(width: 112, height: 112)
                        .overlay(Circle().strokeBorder(cyan.opacity(0.7), lineWidth: 3))
                        .shadow(color: cyan.opacity(0.6), radius: 18)
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 46, weight: .black))
                        .foregroundStyle(cyan)
                }

                VStack(spacing: 6) {
                    Text("LISTENING COMPLETE")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(3.0)
                        .foregroundStyle(cyan)
                    Text(engine.song?.title ?? "Song")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text(engine.song?.artist ?? "")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                    Text("Ready to try it yourself?")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 4)
                }

                HStack(spacing: 14) {
                    Button(action: onReplay) {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(cyan, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button { engine.switchMode(.practice) } label: {
                        Label("Practice This", systemImage: "hand.raised.fill")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Color(red: 0.22, green: 0.94, blue: 0.60), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button { engine.switchMode(.play) } label: {
                        Label("Play This", systemImage: "flame.fill")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(
                                LinearGradient(colors: [Color(red: 1.0, green: 0.84, blue: 0.16), Color(red: 1.0, green: 0.45, blue: 0.14)], startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)

                    Button(action: onLibrary) {
                        Label("Song Library", systemImage: "music.note.list")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(32)
        }
    }

    // MARK: - Practice Mode completion (encouraging summary — never a Play Mode high score / star record)

    private var practiceCompleteView: some View {
        let emerald = Color(red: 0.22, green: 0.94, blue: 0.60)
        let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
        let notesHit = engine.perfectCount + engine.greatCount + engine.goodCount
        let total = max(notesHit, engine.activeNotes.count)
        let dailyStreak = engine.bandProfile?.currentDailyStreak ?? 0
        let encouragement: String = {
            if total > 0 && notesHit >= total { return "Every note played — beautifully done!" }
            if engine.accuracy >= 90 { return "Great work! You're really getting this one." }
            if engine.accuracy >= 70 { return "Nice progress! Keep it up." }
            return "Good practice! Every run makes it easier."
        }()

        return ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.08, blue: 0.08),
                    Color(red: 0.03, green: 0.14, blue: 0.12),
                    Color(red: 0.02, green: 0.02, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [emerald.opacity(0.24), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 6) {
                        Text("PRACTICE COMPLETE!")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .tracking(3.0)
                            .foregroundStyle(emerald)
                        Text(engine.song?.title ?? "Song")
                            .font(.system(size: 36, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Text(engine.song?.artist ?? "")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(encouragement)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(gold)
                            .padding(.top, 4)
                    }

                    HStack(spacing: 14) {
                        practiceStat("NOTES PRACTICED", "\(notesHit) / \(total)", emerald)
                        practiceStat("ACCURACY", String(format: "%.0f%%", engine.accuracy), .cyan)
                        practiceStat("BEST STREAK", "\(engine.maxStreak)", gold)
                        practiceStat("DAILY STREAK", dailyStreak == 1 ? "1 day" : "\(dailyStreak) days", Color(red: 1.0, green: 0.55, blue: 0.25))
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.25))
                        Text(dailyStreak > 0 ? "Daily practice streak counted!" : "Practice session saved to your streak.")
                            .foregroundStyle(.white.opacity(0.8))
                        Text("•")
                            .foregroundStyle(.white.opacity(0.4))
                        Text("Practice doesn't change your Play Mode high score or stars.")
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))

                    HStack(spacing: 14) {
                        Button(action: onReplay) {
                            Label("Practice Again", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .background(emerald, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(action: onSwitchMode) {
                            Label("Try Play Mode", systemImage: "flame.fill")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .background(
                                    LinearGradient(colors: [Color(red: 1.0, green: 0.84, blue: 0.16), Color(red: 1.0, green: 0.45, blue: 0.14)], startPoint: .leading, endPoint: .trailing),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)

                        if let onBackToCareer {
                            Button(action: onBackToCareer) {
                                Label("Back to Career", systemImage: "trophy.fill")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(gold)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 13)
                                    .background(Color.white.opacity(0.12), in: Capsule())
                                    .overlay(Capsule().strokeBorder(gold.opacity(0.55), lineWidth: 1.2))
                            }
                            .buttonStyle(.plain)
                        }

                        Button(action: onLibrary) {
                            Label("Song Library", systemImage: "music.note.list")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .background(Color.white.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func practiceStat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.system(size: 26, weight: .black, design: .monospaced))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(width: 150)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(color.opacity(0.35), lineWidth: 1.2))
    }

    private var scoredResultsView: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.02, blue: 0.12),
                    Color(red: 0.12, green: 0.03, blue: 0.22),
                    Color(red: 0.02, green: 0.02, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [Color(red: 1.0, green: 0.72, blue: 0.12).opacity(0.24), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 22) {
                // Career Mode Outcome Banner (GIG CLEARED / ENCORE UNLOCKED / NEW VENUE UNLOCKED)
                if let outcome = engine.lastCareerOutcome {
                    careerOutcomeBanner(outcome)
                }

                // Shared Leaderboard Record Callout
                if engine.mode == .play, let recOutcome = engine.lastRecordOutcome {
                    if recOutcome.dethronedOtherPlayer,
                       let prevName = recOutcome.previousLeaderName,
                       let prevScore = recOutcome.previousLeaderScore {
                        HStack(spacing: 10) {
                            Text("👑")
                                .font(.system(size: 20))
                            Text("NEW #1! Beat \(prevName)'s \(prevScore.formatted())!")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 9)
                        .background(
                            LinearGradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.24), Color.orange], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: Color.orange.opacity(0.65), radius: 12)
                    } else if recOutcome.isNewPersonalBest {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .black))
                            Text(recOutcome.isNewOverallLeader ? "NEW #1 PERSONAL BEST!" : "NEW PERSONAL BEST!")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .tracking(1.0)
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.cyan, in: Capsule())
                    }
                }

                // Header
                VStack(spacing: 6) {
                    Text(engine.isCareerGig ? "CAREER GIG COMPLETE!" : (engine.mode == .play ? "STAGE COMPLETE!" : "PRACTICE COMPLETE!"))
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(3.0)
                        .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.22))

                    Text(engine.song?.title ?? "Song Complete")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(.white)

                    Text(engine.song?.artist ?? "")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))

                    if engine.mode == .play {
                        Text(engine.playDifficulty.shortLabel)
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(engine.playDifficulty.color, in: Capsule())
                            .padding(.top, 4)
                    }
                }

                // 5 Animated Gold Stars + Rank Badge
                HStack(spacing: 34) {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            ForEach(1...5, id: \.self) { i in
                                let lit = i <= engine.starRating
                                Image(systemName: lit ? "star.fill" : "star")
                                    .font(.system(size: 38, weight: .bold))
                                    .foregroundStyle(
                                        lit
                                            ? LinearGradient(colors: [.white, Color(red: 1.0, green: 0.82, blue: 0.12), Color.orange], startPoint: .top, endPoint: .bottom)
                                            : LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0.15)], startPoint: .top, endPoint: .bottom)
                                    )
                                    .shadow(color: lit ? Color.orange.opacity(0.85) : .clear, radius: 10)
                            }
                        }
                        Text(engine.score.formatted())
                            .font(.system(size: 48, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .shadow(color: Color.cyan.opacity(0.6), radius: 10)
                        Text("TOTAL SCORE")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(.white.opacity(0.58))
                    }

                    // Huge Grade Badge
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [gradeColor.opacity(0.35), Color.black.opacity(0.75)],
                                    center: .center,
                                    startRadius: 10,
                                    endRadius: 68
                                )
                            )
                            .frame(width: 124, height: 124)
                            .overlay(Circle().strokeBorder(gradeColor, lineWidth: 4))
                            .shadow(color: gradeColor.opacity(0.8), radius: 16)

                        Text(engine.grade)
                            .font(.system(size: 64, weight: .black, design: .rounded))
                            .foregroundStyle(gradeColor)
                            .shadow(color: gradeColor, radius: 10)
                    }
                }

                // Stats & Timing Breakdown Card
                HStack(spacing: 24) {
                    VStack(spacing: 12) {
                        statRow("ACCURACY", String(format: "%.1f%%", engine.accuracy), .cyan)
                        statRow("MAX STREAK", "\(engine.maxStreak) notes", Color(red: 1.0, green: 0.78, blue: 0.16))
                        statRow("NOTES HIT", "\(engine.perfectCount + engine.greatCount + engine.goodCount) / \(max(1, engine.totalJudgedNotes))", Color(red: 0.22, green: 0.95, blue: 0.50))
                        statRow("AVG TIMING", String(format: "%+.0f ms", engine.averageTimingOffsetMs), .white)
                        if engine.mode == .play && engine.wrongNotes > 0 {
                            statRow("WRONG NOTES", "\(engine.wrongNotes)", Color(red: 1.0, green: 0.32, blue: 0.36))
                        }
                    }
                    .frame(width: 240)

                    Divider()
                        .background(Color.white.opacity(0.18))
                        .frame(height: 140)

                    VStack(spacing: 10) {
                        timingBar("PERFECT", count: engine.perfectCount, total: max(1, engine.totalJudgedNotes), color: HitJudgement.perfect.color)
                        timingBar("GREAT", count: engine.greatCount, total: max(1, engine.totalJudgedNotes), color: HitJudgement.great.color)
                        timingBar("GOOD", count: engine.goodCount, total: max(1, engine.totalJudgedNotes), color: HitJudgement.good.color)
                        timingBar("MISS", count: engine.missCount, total: max(1, engine.totalJudgedNotes), color: HitJudgement.miss.color)
                    }
                    .frame(width: 290)
                }
                .padding(24)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.16), lineWidth: 1.2))

                // Shared Song Leaderboard across all profiles
                if engine.mode == .play, let songId = engine.song?.id {
                    let board = profileStore.leaderboard(for: songId)
                    if !board.isEmpty {
                        songLeaderboardCard(board)
                    }
                }

                // Action Buttons
                HStack(spacing: 14) {
                    if let onNextCareerSong {
                        Button(action: onNextCareerSong) {
                            Label("Next Career Song", systemImage: "forward.fill")
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 1.0, green: 0.84, blue: 0.22), Color(red: 1.0, green: 0.56, blue: 0.14)],
                                        startPoint: .leading, endPoint: .trailing
                                    ),
                                    in: Capsule()
                                )
                                .shadow(color: Color.orange.opacity(0.65), radius: 12)
                        }
                        .buttonStyle(.plain)
                    }

                    if let onBackToCareer {
                        Button(action: onBackToCareer) {
                            Label("Back to Career", systemImage: "trophy.fill")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.22))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 13)
                                .background(Color.white.opacity(0.12), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color(red: 1.0, green: 0.84, blue: 0.22).opacity(0.55), lineWidth: 1.2))
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: onReplay) {
                        Label("Play Again", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 13)
                            .background(
                                LinearGradient(colors: [Color(red: 1.0, green: 0.84, blue: 0.16), Color(red: 1.0, green: 0.45, blue: 0.14)], startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)

                    Button(action: onSwitchMode) {
                        Label(engine.mode == .play ? "Try Practice Mode" : "Try Play Mode", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onLibrary) {
                        Label("Song Library", systemImage: "music.note.list")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            }
        }
    }

    private func songLeaderboardCard(_ board: [LeaderboardEntry]) -> some View {
        let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
        let activeId = profileStore.activeProfileId

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Text("👑")
                        .font(.system(size: 14))
                    Text("SONG LEADERBOARD")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(gold)
                }
                Spacer()
                Text("\(board.count) player\(board.count == 1 ? "" : "s")")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }

            VStack(spacing: 6) {
                ForEach(Array(board.prefix(5).enumerated()), id: \.element.id) { idx, entry in
                    let isActive = entry.profile.id == activeId
                    HStack(spacing: 10) {
                        Text(idx == 0 ? "👑" : "#\(idx + 1)")
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundStyle(idx == 0 ? gold : .white.opacity(0.55))
                            .frame(width: 28, alignment: .leading)

                        Text(entry.profile.avatarEmoji)
                            .font(.system(size: 16))

                        Text(entry.profile.name)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if isActive {
                            Text("YOU")
                                .font(.system(size: 8, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(entry.profile.accentColor, in: Capsule())
                        }

                        Spacer()

                        Text(String(format: "%.0f%%", entry.record.bestAccuracy))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.cyan.opacity(0.9))

                        Text("\(entry.record.bestStars)★")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(gold)

                        Text(entry.record.bestScore.formatted())
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(idx == 0 ? gold : .white)
                            .frame(width: 82, alignment: .trailing)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isActive ? entry.profile.accentColor.opacity(0.16) : Color.white.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(isActive ? entry.profile.accentColor.opacity(0.65) : Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
            }
        }
        .padding(18)
        .frame(maxWidth: 590)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(gold.opacity(0.28), lineWidth: 1.2))
    }

    private func careerOutcomeBanner(_ outcome: CareerCompletionOutcome) -> some View {
        let headline: String
        let accent: Color
        if let venueName = outcome.nextVenueUnlockedName {
            headline = "NEW VENUE UNLOCKED: \(venueName.uppercased())!"
            accent = Color(red: 1.0, green: 0.26, blue: 0.68)
        } else if outcome.encoreUnlocked {
            headline = "ENCORE UNLOCKED IN \(outcome.venueName.uppercased())!"
            accent = Color(red: 1.0, green: 0.82, blue: 0.18)
        } else if outcome.gigCleared {
            headline = "GIG CLEARED! • \(outcome.venueName.uppercased())"
            accent = Color(red: 0.18, green: 0.94, blue: 0.50)
        } else {
            headline = "KEEP PRACTICING • EARN 3★ OR 60% TO CLEAR GIG"
            accent = Color.orange
        }

        return HStack(spacing: 12) {
            Image(systemName: outcome.gigCleared ? "trophy.fill" : "flame.fill")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(.black)
                .frame(width: 34, height: 34)
                .background(accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(accent)
                if outcome.fansGained > 0 {
                    Text("+\(outcome.fansGained.formatted()) NEW FANS!")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.68), in: Capsule())
        .overlay(Capsule().strokeBorder(accent, lineWidth: 2))
        .shadow(color: accent.opacity(0.55), radius: 14)
    }

    private var gradeColor: Color {
        switch engine.grade {
        case "S": return Color(red: 0.15, green: 0.96, blue: 1.0)
        case "A": return Color(red: 0.22, green: 0.95, blue: 0.48)
        case "B": return Color(red: 1.0, green: 0.82, blue: 0.16)
        case "C": return Color.orange
        default: return Color(red: 1.0, green: 0.25, blue: 0.35)
        }
    }

    private func statRow(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(value)
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundStyle(color)
        }
    }

    private func timingBar(_ label: String, count: Int, total: Int, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .frame(width: 64, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(color)
                        .frame(width: g.size.width * CGFloat(count) / CGFloat(total))
                }
            }
            .frame(height: 10)
            Text("\(count)")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 36, alignment: .trailing)
        }
    }
}
