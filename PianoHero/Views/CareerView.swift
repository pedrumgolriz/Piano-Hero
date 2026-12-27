import SwiftUI

// MARK: - Arcade-style Career Mode View

struct CareerView: View {
    @ObservedObject var career: CareerManager
    @ObservedObject var engine: GameEngine
    @ObservedObject var bleManager: BLEMIDIManager
    let songs: [Song]
    let onPlayCareerGig: (Song, GameMode, CareerVenue) -> Void
    let onSwitchToQuickplay: () -> Void
    let onOpenBluetooth: () -> Void
    let onOpenSettings: () -> Void
    var onOpenProfile: () -> Void = {}
    var dailyStreak: Int = 0

    @State private var selectedVenueId: String = CareerManager.venues.first?.id ?? "venue-1-basement"

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let emerald = Color(red: 0.18, green: 0.92, blue: 0.42)
    private let amber = Color(red: 1.0, green: 0.58, blue: 0.12)

    private var songById: [String: Song] {
        Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
    }

    private var selectedVenue: CareerVenue {
        CareerManager.venues.first(where: { $0.id == selectedVenueId }) ?? CareerManager.venues[0]
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 580 || geo.size.width < 840
            ZStack {
                stageBackground

                VStack(spacing: 0) {
                    careerHeader(compact: compact)
                    chromeStatsStrip(compact: compact)

                    HStack(spacing: compact ? 10 : 18) {
                        venuesColumn(compact: compact)
                            .frame(width: max(230, min(330, geo.size.width * 0.31)))

                        gigSetlistColumn(compact: compact)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, compact ? 12 : 22)
                    .padding(.vertical, compact ? 10 : 16)
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            // Focus the highest unlocked venue that isn't 100% cleared yet
            if let nextOpen = CareerManager.venues.last(where: { career.isVenueUnlocked($0) }) {
                selectedVenueId = nextOpen.id
            }
        }
    }

    // MARK: - Stage Background

    private var stageBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.04, blue: 0.18),
                    Color(red: 0.04, green: 0.05, blue: 0.12),
                    Color(red: 0.01, green: 0.02, blue: 0.05)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [selectedVenue.accentColor.opacity(0.32), .clear],
                center: .topTrailing, startRadius: 20, endRadius: 680
            )
            RadialGradient(
                colors: [gold.opacity(0.18), .clear],
                center: .bottomLeading, startRadius: 10, endRadius: 560
            )
            RadialGradient(
                colors: [.clear, Color.black.opacity(0.55)],
                center: .center, startRadius: 260, endRadius: 1100
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Top Career Header

    private func careerHeader(compact: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                Text("CAREER TOUR")
                    .font(.system(size: compact ? 24 : 38, weight: .black, design: .default))
                    .italic()
                    .tracking(1.6)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, gold, Color(red: 1.0, green: 0.52, blue: 0.16), .white],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .shadow(color: gold.opacity(0.55), radius: 10)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if !compact {
                    HStack(spacing: 8) {
                        Text("PIANO HERO")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(gold, in: Capsule())
                        Text("TIER \(selectedVenue.tierNumber) • \(selectedVenue.name.uppercased())")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(selectedVenue.accentColor)
                    }
                }
            }

            Spacer(minLength: 8)

            Button(action: onOpenProfile) {
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: compact ? 11 : 12, weight: .black))
                        .foregroundStyle(Color(red: 1.0, green: 0.52, blue: 0.14))
                    Text("PROFILE")
                        .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                        .tracking(0.6)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("\(dailyStreak)d")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(gold)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.black.opacity(0.35), in: Capsule())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 9 : 12)
                .padding(.vertical, compact ? 6 : 8)
                .background(Color.white.opacity(0.11), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(red: 1.0, green: 0.52, blue: 0.14).opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Open Band Profile & Daily Practice Streak")

            // 1-Tap Quickplay Setlist Button
            Button(action: onSwitchToQuickplay) {
                HStack(spacing: 7) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 12, weight: .black))
                    Text("QUICKPLAY (\(songs.count) SONGS)")
                        .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 11 : 15)
                .padding(.vertical, compact ? 7 : 9)
                .background(
                    LinearGradient(colors: [cyan, Color(red: 0.16, green: 0.72, blue: 0.96)], startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
                .shadow(color: cyan.opacity(0.55), radius: 8)
            }
            .buttonStyle(.plain)

            // Bluetooth Piano Pill
            Button(action: onOpenBluetooth) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(bleManager.isConnected ? emerald : amber)
                        .frame(width: 8, height: 8)
                        .shadow(color: bleManager.isConnected ? emerald : amber, radius: 4)
                    Text(bleManager.isConnected ? (bleManager.connectedPeripheralName ?? "Piano Ready") : "Connect Piano")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder((bleManager.isConnected ? emerald : amber).opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, compact ? 14 : 24)
        .padding(.top, compact ? 10 : 16)
        .padding(.bottom, compact ? 8 : 12)
    }

    // MARK: - Brushed Chrome Career Stats Strip

    private func chromeStatsStrip(compact: Bool) -> some View {
        HStack(spacing: compact ? 10 : 20) {
            // Career Rank Badge
            HStack(spacing: 7) {
                Image(systemName: career.rank.icon)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(career.rank.color)
                Text(career.rank.rawValue.uppercased())
                    .font(.system(size: compact ? 11 : 13, weight: .black, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.68), in: Capsule())
            .overlay(Capsule().strokeBorder(career.rank.color.opacity(0.65), lineWidth: 1.2))

            // Total Career Stars
            HStack(spacing: 5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(gold)
                Text("\(career.totalStars) / \(CareerManager.maxTotalStars) ★")
                    .font(.system(size: compact ? 11 : 13, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.60), in: Capsule())
            .overlay(Capsule().strokeBorder(gold.opacity(0.45), lineWidth: 1))

            // Total Fans
            HStack(spacing: 5) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(cyan)
                Text("\(career.totalFans.formatted()) FANS")
                    .font(.system(size: compact ? 11 : 13, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.60), in: Capsule())
            .overlay(Capsule().strokeBorder(cyan.opacity(0.40), lineWidth: 1))

            Spacer()

            Text("Clear 3 songs → Unlock ENCORE • Clear ENCORE → Next Venue")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.78))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 14 : 24)
        .padding(.vertical, compact ? 6 : 8)
        .background(
            LinearGradient(
                colors: [Color(white: 0.86), Color(white: 0.70), Color(white: 0.56), Color(white: 0.76)],
                startPoint: .top, endPoint: .bottom
            )
        )
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.75)).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.5)).frame(height: 1.5) }
    }

    // MARK: - Left Column: 6 Venues

    private func venuesColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TOUR VENUES")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(2.0)
                .foregroundStyle(.white.opacity(0.65))
                .padding(.leading, 4)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(CareerManager.venues) { venue in
                        venueRow(venue, compact: compact)
                    }
                }
            }
        }
    }

    private func venueRow(_ venue: CareerVenue, compact: Bool) -> some View {
        let unlocked = career.isVenueUnlocked(venue)
        let active = selectedVenue.id == venue.id
        let earned = career.starsEarned(in: venue)
        let progress = Double(earned) / Double(max(1, venue.maxStars))

        return Button {
            withAnimation(.easeOut(duration: 0.16)) {
                selectedVenueId = venue.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(unlocked ? venue.accentColor.opacity(active ? 0.95 : 0.25) : Color.white.opacity(0.08))
                            .frame(width: 34, height: 34)
                        Image(systemName: unlocked ? venue.icon : "lock.fill")
                            .font(.system(size: 14, weight: .black))
                            .foregroundStyle(unlocked ? (active ? .black : venue.accentColor) : .white.opacity(0.4))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("TIER \(venue.tierNumber)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(unlocked ? venue.accentColor : .white.opacity(0.4))
                        Text(venue.name)
                            .font(.system(size: compact ? 13 : 15, weight: .black, design: .rounded))
                            .foregroundStyle(unlocked ? .white : .white.opacity(0.45))
                            .lineLimit(1)
                    }

                    Spacer()

                    Text("\(earned)/\(venue.maxStars) ★")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(earned > 0 ? gold : .white.opacity(0.45))
                }

                // Star Progress Bar
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [venue.accentColor, gold],
                                    startPoint: .leading, endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, g.size.width * CGFloat(progress)))
                    }
                }
                .frame(height: 5)
            }
            .padding(11)
            .background(
                active
                    ? LinearGradient(colors: [venue.accentColor.opacity(0.26), Color.black.opacity(0.75)], startPoint: .leading, endPoint: .trailing)
                    : LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.40)], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(active ? venue.accentColor : Color.white.opacity(0.12), lineWidth: active ? 2 : 1)
            )
            .shadow(color: active ? venue.accentColor.opacity(0.35) : .clear, radius: 10)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Column: Active Venue Gig Setlist

    private func gigSetlistColumn(compact: Bool) -> some View {
        let venue = selectedVenue
        let venueUnlocked = career.isVenueUnlocked(venue)
        let clearedMain = career.mainGigsClearedCount(in: venue)

        return VStack(alignment: .leading, spacing: 12) {
            // Venue Showcase Banner
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [venue.accentColor, venue.accentColor.opacity(0.45)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 52, height: 52)
                    Image(systemName: venueUnlocked ? venue.icon : "lock.fill")
                        .font(.system(size: 24, weight: .black))
                        .foregroundStyle(.black)
                }
                .shadow(color: venue.accentColor.opacity(0.55), radius: 12)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("TIER \(venue.tierNumber): \(venue.name.uppercased())")
                            .font(.system(size: compact ? 16 : 21, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        if !venueUnlocked {
                            Text("LOCKED")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.red.opacity(0.75), in: Capsule())
                        }
                    }
                    Text(venueUnlocked
                         ? venue.tagline
                         : "Clear the Tier \(venue.tierNumber - 1) Encore (or earn 15 ★ in Tier \(venue.tierNumber - 1)) to unlock this venue.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(clearedMain)/\(venue.mainGigs.count) MAIN GIGS")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(venue.accentColor)
                    Text("\(career.starsEarned(in: venue)) / \(venue.maxStars) STARS")
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(gold)
                }
            }
            .padding(14)
            .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(venue.accentColor.opacity(0.45), lineWidth: 1.5))

            // Gig Cards
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Array(venue.songs.enumerated()), id: \.element.id) { idx, gig in
                        gigCard(gig: gig, number: idx + 1, venue: venue, compact: compact)
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }

    private func gigCard(gig: CareerGig, number: Int, venue: CareerVenue, compact: Bool) -> some View {
        let song = songById[gig.songId]
        let unlocked = career.isGigUnlocked(gig, in: venue)
        let record = career.record(for: gig.songId)
        let cleared = record?.cleared == true
        let stars = record?.bestStars ?? 0
        let borderColor: Color = gig.isEncore
            ? (unlocked ? gold : Color.white.opacity(0.14))
            : (cleared ? emerald.opacity(0.7) : Color.white.opacity(0.15))

        return HStack(spacing: 12) {
            // Track number or Encore crown
            ZStack {
                Circle()
                    .fill(
                        gig.isEncore
                            ? (unlocked ? gold : Color.white.opacity(0.10))
                            : (cleared ? emerald : (unlocked ? venue.accentColor.opacity(0.25) : Color.white.opacity(0.08)))
                    )
                    .frame(width: 36, height: 36)
                if !unlocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(.white.opacity(0.45))
                } else if gig.isEncore {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(.black)
                } else if cleared {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .black))
                        .foregroundStyle(.black)
                } else {
                    Text("\(number)")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(venue.accentColor)
                }
            }

            // Song title, composer & gig subtitle
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    if gig.isEncore {
                        Text(venue.tierNumber == 6 ? "GRAND ENCORE" : "ENCORE")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(gold, in: Capsule())
                    }
                    Text(song?.title ?? gig.songId)
                        .font(.system(size: compact ? 14 : 16, weight: .black, design: .rounded))
                        .foregroundStyle(unlocked ? .white : .white.opacity(0.45))
                        .lineLimit(1)
                    Text("60s GIG")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(unlocked ? cyan : .white.opacity(0.35))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder((unlocked ? cyan : Color.white).opacity(0.45), lineWidth: 1))
                        .help("Each gig is 60 seconds of the song's most recognizable part")
                }

                HStack(spacing: 8) {
                    Text(song?.artist ?? "")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(unlocked ? 0.65 : 0.35))
                        .lineLimit(1)
                    Text("•")
                        .foregroundStyle(.white.opacity(0.35))
                    Text(gig.isEncore && !unlocked
                         ? "Clear 3 main gigs in \(venue.name) to unlock"
                         : gig.subtitle)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(gig.isEncore ? gold.opacity(unlocked ? 0.95 : 0.6) : venue.accentColor.opacity(0.85))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // Difficulty badge + Star Rating
            VStack(alignment: .trailing, spacing: 4) {
                if let diff = song?.difficulty {
                    Text(diff.rawValue)
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(diff.color, in: Capsule())
                }
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { i in
                        Image(systemName: i <= stars ? "star.fill" : "star")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(i <= stars ? gold : .white.opacity(0.22))
                    }
                }
            }

            // Action Buttons (PLAY GIG / PRACTICE / LISTEN)
            if let song, unlocked {
                HStack(spacing: 6) {
                    Button {
                        onPlayCareerGig(song, .play, venue)
                    } label: {
                        Text("PLAY GIG")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(gig.isEncore ? gold : emerald, in: Capsule())
                            .shadow(color: (gig.isEncore ? gold : emerald).opacity(0.45), radius: 6)
                    }
                    .buttonStyle(.plain)

                    Button {
                        onPlayCareerGig(song, .practice, venue)
                    } label: {
                        Text("PRACTICE")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.14), in: Capsule())
                            .overlay(Capsule().strokeBorder(cyan.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onPlayCareerGig(song, .listen, venue)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(cyan)
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.10), in: Circle())
                            .overlay(Circle().strokeBorder(cyan.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("Listen to this song")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, gig.isEncore ? 14 : 11)
        .background(
            gig.isEncore
                ? LinearGradient(
                    colors: [gold.opacity(unlocked ? 0.22 : 0.08), Color(red: 0.14, green: 0.06, blue: 0.22).opacity(0.85)],
                    startPoint: .leading, endPoint: .trailing
                )
                : LinearGradient(
                    colors: [Color.black.opacity(0.66), Color.black.opacity(0.48)],
                    startPoint: .leading, endPoint: .trailing
                ),
            in: RoundedRectangle(cornerRadius: 15)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(borderColor, lineWidth: gig.isEncore ? 2 : 1.2)
        )
        .shadow(color: (gig.isEncore && unlocked) ? gold.opacity(0.25) : .clear, radius: 12)
    }
}
