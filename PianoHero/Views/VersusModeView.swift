import SwiftUI

// MARK: - Versus Mode Setup Sheet

struct VersusSetupSheet: View {
    @ObservedObject var profileStore: PlayerProfileStore
    let songs: [Song]
    let initialSong: Song?
    let onStartVersus: (VersusSession) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPlayerIds: [UUID] = []
    @State private var selectedSongId: String = ""
    @State private var matchLength: VersusMatchLength = .showdown60s
    @State private var songSearch: String = ""

    // Inline quick-add player
    @State private var showQuickAdd = false
    @State private var quickName = ""
    @State private var quickEmoji = "🎸"
    @State private var quickHex = "F59E0B"

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let magenta = Color(red: 0.96, green: 0.26, blue: 0.68)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)

    private var filteredSongs: [Song] {
        let q = songSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return songs }
        return songs.filter {
            $0.title.lowercased().contains(q)
            || $0.artist.lowercased().contains(q)
            || $0.genre.lowercased().contains(q)
        }
    }

    private var selectedSong: Song? {
        songs.first(where: { $0.id == selectedSongId }) ?? songs.first
    }

    private var selectedPlayers: [PlayerProfile] {
        selectedPlayerIds.compactMap { id in profileStore.profile(for: id) }
    }

    private var canStart: Bool {
        selectedPlayers.count >= 2 && selectedPlayers.count <= 4 && selectedSong != nil
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.03, blue: 0.16),
                    Color(red: 0.03, green: 0.03, blue: 0.09)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(spacing: 12) {
                    Image(systemName: "bolt.shield.fill")
                        .font(.system(size: 24, weight: .black))
                        .foregroundStyle(magenta)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VERSUS MODE")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(.white)
                        Text("Pass-and-play turn-based battle — 2 to 4 players on the same piano")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                Divider().overlay(Color.white.opacity(0.12))

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 18) {
                        playersSection
                        matchLengthSection
                        songPickerSection
                    }
                    .padding(20)
                }

                Divider().overlay(Color.white.opacity(0.12))

                // Bottom Start Bar
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let s = selectedSong {
                            Text(s.title)
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Text("\(selectedPlayers.count) players • \(matchLength.rawValue)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(selectedPlayers.count >= 2 ? cyan : Color.orange)
                    }

                    Spacer()

                    Button {
                        guard let song = selectedSong, selectedPlayers.count >= 2 else { return }
                        let session = VersusSession(
                            song: song,
                            players: selectedPlayers,
                            matchLength: matchLength
                        )
                        dismiss()
                        onStartVersus(session)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 14, weight: .black))
                            Text("START VERSUS")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .tracking(1.0)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(
                            canStart
                                ? LinearGradient(colors: [magenta, Color(red: 0.56, green: 0.22, blue: 1.0)], startPoint: .leading, endPoint: .trailing)
                                : LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.10)], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: canStart ? magenta.opacity(0.55) : .clear, radius: 12)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canStart)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
        }
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 620, idealWidth: 680, minHeight: 580, idealHeight: 680)
        #endif
        .onAppear {
            if selectedSongId.isEmpty {
                selectedSongId = initialSong?.id ?? songs.first?.id ?? ""
            }
            if selectedPlayerIds.isEmpty {
                // Pre-select active profile + second profile if available
                selectedPlayerIds = [profileStore.activeProfileId]
                if let second = profileStore.profiles.first(where: { $0.id != profileStore.activeProfileId }) {
                    selectedPlayerIds.append(second.id)
                }
            }
            let nextIdx = profileStore.profiles.count
            quickEmoji = PlayerProfile.avatarPresets[nextIdx % PlayerProfile.avatarPresets.count]
            quickHex = PlayerProfile.colorPresets[nextIdx % PlayerProfile.colorPresets.count].hex
        }
    }

    // MARK: - Sections

    private var playersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("1. PICK 2–4 PLAYERS (TAP IN TURN ORDER)")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(gold)
                Spacer()
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { showQuickAdd.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showQuickAdd ? "xmark" : "plus")
                            .font(.system(size: 10, weight: .black))
                        Text(showQuickAdd ? "Close" : "New Player")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(cyan, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if showQuickAdd {
                HStack(spacing: 10) {
                    Menu {
                        ForEach(PlayerProfile.avatarPresets, id: \.self) { emoji in
                            Button(emoji) { quickEmoji = emoji }
                        }
                    } label: {
                        Text(quickEmoji)
                            .font(.system(size: 22))
                            .frame(width: 40, height: 38)
                            .background(Color(hex: quickHex).opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: quickHex), lineWidth: 1.2))
                    }
                    .menuStyle(.borderlessButton)

                    TextField("Friend's name", text: $quickName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))

                    Button("Add") {
                        let created = profileStore.addProfile(name: quickName, avatarEmoji: quickEmoji, accentHex: quickHex)
                        if selectedPlayerIds.count < 4 {
                            selectedPlayerIds.append(created.id)
                        }
                        quickName = ""
                        let nextIdx = profileStore.profiles.count
                        quickEmoji = PlayerProfile.avatarPresets[nextIdx % PlayerProfile.avatarPresets.count]
                        quickHex = PlayerProfile.colorPresets[nextIdx % PlayerProfile.colorPresets.count].hex
                        showQuickAdd = false
                    }
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(gold, in: RoundedRectangle(cornerRadius: 8))
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(cyan.opacity(0.45), lineWidth: 1))
            }

            if profileStore.profiles.count < 2 {
                HStack(spacing: 8) {
                    Image(systemName: "person.badge.plus")
                        .foregroundStyle(.orange)
                    Text("Add at least one more player above to start a Versus battle!")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(profileStore.profiles) { profile in
                    let orderIdx = selectedPlayerIds.firstIndex(of: profile.id)
                    let isSelected = orderIdx != nil

                    Button {
                        if let idx = orderIdx {
                            selectedPlayerIds.remove(at: idx)
                        } else if selectedPlayerIds.count < 4 {
                            selectedPlayerIds.append(profile.id)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Text(profile.avatarEmoji)
                                .font(.system(size: 22))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.name)
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(isSelected ? "Turn #\((orderIdx ?? 0) + 1)" : "Tap to join")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(isSelected ? profile.accentColor : .white.opacity(0.45))
                            }
                            Spacer()
                            if let idx = orderIdx {
                                Text("\(idx + 1)")
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundStyle(.black)
                                    .frame(width: 24, height: 24)
                                    .background(profile.accentColor, in: Circle())
                            }
                        }
                        .padding(10)
                        .background(
                            isSelected ? profile.accentColor.opacity(0.20) : Color.white.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(isSelected ? profile.accentColor : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var matchLengthSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("2. MATCH LENGTH")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(gold)

            HStack(spacing: 10) {
                ForEach(VersusMatchLength.allCases) { option in
                    let active = matchLength == option
                    Button {
                        matchLength = option
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Image(systemName: option == .showdown60s ? "timer" : "music.note")
                                    .font(.system(size: 12, weight: .bold))
                                Text(option.rawValue)
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                            }
                            .foregroundStyle(active ? .black : .white)

                            Text(option.subtitle)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(active ? .black.opacity(0.75) : .white.opacity(0.58))
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            active
                                ? LinearGradient(colors: [gold, Color.orange], startPoint: .topLeading, endPoint: .bottomTrailing)
                                : LinearGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(active ? Color.white.opacity(0.6) : Color.white.opacity(0.12), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var songPickerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("3. PICK A SONG")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(gold)
                Spacer()
                Button {
                    if let random = songs.randomElement() {
                        selectedSongId = random.id
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "shuffle")
                            .font(.system(size: 11, weight: .bold))
                        Text("Random Song!")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(magenta.opacity(0.75), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.5))
                TextField("Search \(songs.count) songs...", text: $songSearch)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                if !songSearch.isEmpty {
                    Button { songSearch = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 4) {
                    ForEach(filteredSongs) { song in
                        let selected = song.id == selectedSong?.id
                        let leader = profileStore.leader(for: song.id)
                        Button {
                            selectedSongId = song.id
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(song.title)
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                        .foregroundStyle(selected ? .black : .white)
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundStyle(selected ? .black.opacity(0.7) : .white.opacity(0.55))
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let leader {
                                    Text("👑 \(leader.profile.name) · \(leader.record.bestScore.formatted())")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(selected ? .black.opacity(0.8) : gold)
                                        .lineLimit(1)
                                }
                                Text(song.difficulty.rawValue)
                                    .font(.system(size: 8, weight: .black, design: .rounded))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(song.difficulty.color, in: Capsule())
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                selected ? gold : Color.white.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 190)
            .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

// MARK: - Versus Handoff ("UP NEXT") Screen

struct VersusHandoffView: View {
    let session: VersusSession
    let onReadyPlay: () -> Void
    let onCancel: () -> Void

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)

    var body: some View {
        let player = session.currentPlayer

        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.03, blue: 0.14),
                    Color(red: 0.02, green: 0.02, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [player.accentColor.opacity(0.32), .clear],
                center: .center,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                // Round + Song header
                HStack(spacing: 10) {
                    Text("VERSUS • PLAYER \(session.currentTurnIndex + 1) OF \(session.players.count)")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(2.0)
                        .foregroundStyle(gold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(gold.opacity(0.14), in: Capsule())

                    Text(session.matchLength.badgeText)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.cyan, in: Capsule())
                }

                Text(session.song.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))

                // Big Avatar + Pass the Bench callout
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(player.accentColor.opacity(0.24))
                            .frame(width: 116, height: 116)
                            .overlay(Circle().strokeBorder(player.accentColor, lineWidth: 4))
                            .shadow(color: player.accentColor.opacity(0.75), radius: 22)
                        Text(player.avatarEmoji)
                            .font(.system(size: 56))
                    }

                    Text("PASS THE BENCH")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(3.0)
                        .foregroundStyle(.white.opacity(0.65))

                    Text("\(player.name.uppercased())'S TURN!")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: player.accentColor.opacity(0.7), radius: 14)
                }

                // Score to Beat card (if anyone has already played)
                if let leader = session.leaderSoFar {
                    VStack(spacing: 8) {
                        Text("SCORE TO BEAT")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(2.0)
                            .foregroundStyle(gold)
                        HStack(spacing: 10) {
                            Text("👑")
                                .font(.system(size: 20))
                            Text(leader.score.formatted())
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                            Text("(\(leader.player.avatarEmoji) \(leader.player.name) · \(String(format: "%.0f%%", leader.accuracy)))")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(gold.opacity(0.55), lineWidth: 1.5))
                }

                // Action buttons
                HStack(spacing: 14) {
                    Button(action: onReadyPlay) {
                        HStack(spacing: 10) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 16, weight: .black))
                            Text("I'M READY — PLAY!")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .tracking(1.0)
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 34)
                        .padding(.vertical, 16)
                        .background(player.accentColor, in: Capsule())
                        .shadow(color: player.accentColor.opacity(0.75), radius: 16)
                    }
                    .buttonStyle(.plain)

                    Button(action: onCancel) {
                        Text("Exit Versus")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
            }
            .padding(32)
        }
    }
}

// MARK: - Versus Turn Recap Screen (Between Players)

struct VersusTurnRecapView: View {
    let session: VersusSession
    let onNextPlayer: () -> Void
    let onCancel: () -> Void

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)

    var body: some View {
        let result = session.lastResult
        let next = session.nextPlayer

        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.03, blue: 0.14),
                    Color(red: 0.02, green: 0.02, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Text("TURN COMPLETE!")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .tracking(2.5)
                    .foregroundStyle(gold)

                if let result {
                    HStack(spacing: 12) {
                        Text(result.player.avatarEmoji)
                            .font(.system(size: 40))
                        Text(result.player.name)
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }

                    Text(result.score.formatted())
                        .font(.system(size: 54, weight: .black, design: .monospaced))
                        .foregroundStyle(result.player.accentColor)
                        .shadow(color: result.player.accentColor.opacity(0.65), radius: 14)

                    HStack(spacing: 18) {
                        recapPill("ACCURACY", String(format: "%.1f%%", result.accuracy), cyan)
                        recapPill("STARS", "\(result.stars)★", gold)
                        recapPill("GRADE", result.grade, .white)
                        recapPill("STREAK", "\(result.maxStreak)", Color(red: 0.22, green: 0.95, blue: 0.50))
                    }

                    if let outcome = result.recordOutcome, outcome.dethronedOtherPlayer,
                       let prevName = outcome.previousLeaderName, let prevScore = outcome.previousLeaderScore {
                        Text("👑 NEW ALL-TIME #1! Beat \(prevName)'s \(prevScore.formatted())!")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(gold, in: Capsule())
                    } else if let leader = session.leaderSoFar {
                        if leader.player.id == result.player.id {
                            Text("👑 CURRENT MATCH LEADER!")
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(gold)
                        } else {
                            let behind = max(0, leader.score - result.score)
                            Text("\(behind.formatted()) pts behind \(leader.player.name)")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }

                HStack(spacing: 14) {
                    Button(action: onNextPlayer) {
                        HStack(spacing: 8) {
                            Text("NEXT: \(next?.avatarEmoji ?? "") \(next?.name ?? "Next Player")")
                                .font(.system(size: 15, weight: .black, design: .rounded))
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .black))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(next?.accentColor ?? cyan, in: Capsule())
                        .shadow(color: (next?.accentColor ?? cyan).opacity(0.6), radius: 12)
                    }
                    .buttonStyle(.plain)

                    Button(action: onCancel) {
                        Text("End Match")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
            }
            .padding(32)
        }
    }

    private func recapPill(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .black, design: .monospaced))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9, weight: .black, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(width: 108)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Versus Final Podium & Comparison Screen

struct VersusResultsView: View {
    let session: VersusSession
    let onRematch: () -> Void
    let onPickNewSong: () -> Void
    let onBackToLibrary: () -> Void

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let magenta = Color(red: 0.96, green: 0.26, blue: 0.68)

    var body: some View {
        let ranked = session.rankedResults
        let winner = session.winner

        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.03, blue: 0.16),
                    Color(red: 0.04, green: 0.02, blue: 0.10),
                    Color(red: 0.02, green: 0.02, blue: 0.05)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [gold.opacity(0.28), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()
            Color.clear
                .frame(width: 0, height: 0)
                .onAppear { CrowdAudioEngine.shared.playReaction(stars: 5) }
                .onDisappear { CrowdAudioEngine.shared.stop() }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 22) {
                    // Winner Banner
                    VStack(spacing: 8) {
                        Text(session.isTie ? "🤝 IT'S A TIE!" : "🏆 VERSUS WINNER!")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .tracking(3.0)
                            .foregroundStyle(gold)

                        if let winner {
                            HStack(spacing: 14) {
                                Text(winner.player.avatarEmoji)
                                    .font(.system(size: 48))
                                Text(session.isTie ? "DEAD HEAT!" : winner.player.name.uppercased())
                                    .font(.system(size: 42, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .shadow(color: gold.opacity(0.75), radius: 14)
                            }

                            if !session.isTie && session.victoryMargin > 0 {
                                Text("Won by \(session.victoryMargin.formatted()) points on \(session.song.title)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.8))
                            } else {
                                Text(session.song.title)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }

                    // Ranked Comparison Table
                    VStack(spacing: 10) {
                        HStack {
                            Text("RANK")
                                .frame(width: 48, alignment: .leading)
                            Text("PLAYER")
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("SCORE")
                                .frame(width: 96, alignment: .trailing)
                            Text("ACC")
                                .frame(width: 68, alignment: .trailing)
                            Text("STREAK")
                                .frame(width: 66, alignment: .trailing)
                            Text("STARS")
                                .frame(width: 72, alignment: .trailing)
                        }
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.horizontal, 16)

                        ForEach(Array(ranked.enumerated()), id: \.element.id) { idx, entry in
                            let isFirst = idx == 0 && !session.isTie
                            HStack {
                                Text(idx == 0 ? "👑" : "#\(idx + 1)")
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                                    .foregroundStyle(idx == 0 ? gold : .white.opacity(0.7))
                                    .frame(width: 48, alignment: .leading)

                                HStack(spacing: 10) {
                                    Text(entry.player.avatarEmoji)
                                        .font(.system(size: 22))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(entry.player.name)
                                            .font(.system(size: 15, weight: .black, design: .rounded))
                                            .foregroundStyle(.white)
                                        if let outcome = entry.recordOutcome, outcome.dethronedOtherPlayer {
                                            Text("NEW ALL-TIME #1!")
                                                .font(.system(size: 9, weight: .black, design: .rounded))
                                                .foregroundStyle(gold)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(entry.score.formatted())
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                                    .foregroundStyle(isFirst ? gold : .white)
                                    .frame(width: 96, alignment: .trailing)

                                Text(String(format: "%.1f%%", entry.accuracy))
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(cyan)
                                    .frame(width: 68, alignment: .trailing)

                                Text("\(entry.maxStreak)")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .frame(width: 66, alignment: .trailing)

                                HStack(spacing: 2) {
                                    Text("\(entry.stars)★")
                                        .font(.system(size: 13, weight: .black, design: .monospaced))
                                        .foregroundStyle(gold)
                                    Text(entry.grade)
                                        .font(.system(size: 11, weight: .black, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                                .frame(width: 72, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(isFirst ? gold.opacity(0.16) : Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(isFirst ? gold.opacity(0.75) : Color.white.opacity(0.12), lineWidth: isFirst ? 1.8 : 1)
                            )
                        }
                    }
                    .frame(maxWidth: 680)

                    // Action Buttons
                    HStack(spacing: 14) {
                        Button(action: onRematch) {
                            Label("Rematch", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 13)
                                .background(gold, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(action: onPickNewSong) {
                            Label("Pick New Song", systemImage: "music.note.list")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .background(
                                    LinearGradient(colors: [magenta, Color(red: 0.56, green: 0.22, blue: 1.0)], startPoint: .leading, endPoint: .trailing),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)

                        Button(action: onBackToLibrary) {
                            Label("Back to Library", systemImage: "house.fill")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 13)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 6)
                }
                .padding(32)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
