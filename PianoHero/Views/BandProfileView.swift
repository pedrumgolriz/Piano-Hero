import SwiftUI

// MARK: - Arcade Band Profile & Daily Practice Streak Sheet

struct BandProfileView: View {
    @ObservedObject var profile: BandProfileManager
    @Environment(\.dismiss) private var dismiss

    private let gold = Color(red: 1.0, green: 0.80, blue: 0.18)
    private let flameOrange = Color(red: 1.0, green: 0.45, blue: 0.12)
    private let cyan = Color(red: 0.12, green: 0.90, blue: 1.0)
    private let magenta = Color(red: 1.0, green: 0.24, blue: 0.62)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.04, blue: 0.10),
                    Color(red: 0.09, green: 0.06, blue: 0.16),
                    Color(red: 0.03, green: 0.03, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerRow
                    streakHeroCard
                    statsGrid
                    sevenDayChartCard
                    recentSessionsCard
                }
                .padding(22)
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, idealWidth: 700, minHeight: 560, idealHeight: 650)
        #endif
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("BAND PROFILE")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .tracking(2.0)
                    .foregroundStyle(
                        LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)
                    )
                Text("DAILY PRACTICE STREAK • TOUR STATS • RECENT GIGS")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(gold, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Streak Hero Banner

    private var streakHeroCard: some View {
        let streak = profile.currentDailyStreak
        let longest = profile.longestDailyStreak

        return HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [flameOrange.opacity(0.55), flameOrange.opacity(0.12)],
                            center: .center,
                            startRadius: 4,
                            endRadius: 34
                        )
                    )
                    .frame(width: 64, height: 64)
                    .overlay(Circle().strokeBorder(flameOrange.opacity(0.75), lineWidth: 2))

                Image(systemName: "flame.fill")
                    .font(.system(size: 30, weight: .black))
                    .foregroundStyle(
                        LinearGradient(colors: [gold, flameOrange], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: flameOrange.opacity(0.7), radius: 8)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(streak)")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(streak == 1 ? "DAY STREAK" : "DAY STREAK")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(gold)
                }
                Text(streak > 0
                     ? "Keep the tour alive! Complete 1 song or practice 1+ min daily."
                     : "Play a song or practice for 1 minute today to ignite your streak!")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text("BEST STREAK")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.5))
                Text("\(longest)d")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(cyan)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(cyan.opacity(0.35), lineWidth: 1))
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [flameOrange.opacity(0.18), Color.white.opacity(0.05)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(flameOrange.opacity(0.45), lineWidth: 1.5)
        )
    }

    // MARK: - 6-Stat Arcade Grid

    private var statsGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: cols, spacing: 10) {
            statTile(
                title: "TODAY",
                value: formatMinutes(profile.minutesToday),
                icon: "clock.fill",
                color: cyan
            )
            statTile(
                title: "TOTAL PRACTICE",
                value: formatMinutes(profile.totalMinutes),
                icon: "hourglass",
                color: gold
            )
            statTile(
                title: "SONGS COMPLETED",
                value: "\(profile.data.totalSongsCompleted)",
                icon: "music.note.list",
                color: Color(red: 0.20, green: 0.92, blue: 0.50)
            )
            statTile(
                title: "AVG ACCURACY",
                value: profile.data.accuracyCount > 0 ? String(format: "%.1f%%", profile.averageAccuracy) : "—",
                icon: "target",
                color: magenta
            )
            statTile(
                title: "TOTAL NOTES HIT",
                value: profile.data.totalNotesHit.formatted(),
                icon: "sparkles",
                color: Color(red: 0.65, green: 0.45, blue: 1.0)
            )
            statTile(
                title: "BEST NOTE STREAK",
                value: "\(profile.data.highestStreak)",
                icon: "bolt.fill",
                color: flameOrange
            )
        }
    }

    private func statTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(color.opacity(0.28), lineWidth: 1))
    }

    // MARK: - 7-Day Activity Bar Chart

    private var sevenDayChartCard: some View {
        let points = profile.last7Days
        let maxMins = max(5.0, points.map(\.minutes).max() ?? 5.0)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("7-DAY PRACTICE ACTIVITY")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(gold)
                Spacer()
                let weekTotal = points.reduce(0) { $0 + $1.minutes }
                Text("WEEK TOTAL: \(formatMinutes(weekTotal))")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }

            HStack(alignment: .bottom, spacing: 12) {
                ForEach(points) { pt in
                    let frac = max(0.06, min(1.0, pt.minutes / maxMins))
                    VStack(spacing: 6) {
                        Text(pt.minutes >= 0.5 ? "\(Int(round(pt.minutes)))m" : "0m")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(pt.isToday ? gold : .white.opacity(0.65))

                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.white.opacity(0.07))
                                .frame(height: 96)

                            RoundedRectangle(cornerRadius: 6)
                                .fill(
                                    LinearGradient(
                                        colors: pt.isToday
                                            ? [gold, flameOrange]
                                            : [cyan, Color(red: 0.28, green: 0.45, blue: 1.0)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: pt.minutes > 0.05 ? max(8, 96 * frac) : 4)
                                .shadow(color: (pt.isToday ? gold : cyan).opacity(pt.minutes > 0.05 ? 0.45 : 0), radius: 6)
                        }

                        Text(pt.dayLabel)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(pt.isToday ? gold : .white.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }

    // MARK: - Recent 10 Sessions

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RECENT SESSIONS")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(gold)

            if profile.data.recentSessions.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "pianokeys")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("No completed sessions yet. Finish a Practice or Play run to see your history here!")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 7) {
                    ForEach(profile.data.recentSessions) { s in
                        HStack(spacing: 10) {
                            Text(s.mode.uppercased())
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    s.mode == "Practice"
                                        ? Color(red: 0.20, green: 0.92, blue: 0.50)
                                        : magenta,
                                    in: Capsule()
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.songTitle)
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(s.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.5))
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.0f%%", s.accuracy))
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(s.accuracy >= 90 ? gold : cyan)
                                Text("\(s.score.formatted()) pts")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func formatMinutes(_ mins: Double) -> String {
        if mins < 1.0 && mins > 0 {
            return "<1m"
        }
        let total = Int(round(mins))
        if total >= 60 {
            return "\(total / 60)h \(total % 60)m"
        }
        return "\(total)m"
    }
}
