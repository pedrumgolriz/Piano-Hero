import SwiftUI

// MARK: - Profile Switcher & All-Profiles Leaderboard Sheet

struct ProfileSwitcherView: View {
    @ObservedObject var profileStore: PlayerProfileStore
    let songs: [Song]
    var onOpenBandStats: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case players = "Players"
        case leaderboard = "Rankings"
        var id: String { rawValue }
    }

    @State private var selectedTab: Tab = .players
    @State private var showingEditor = false
    @State private var editingProfile: PlayerProfile? = nil
    @State private var draftName: String = ""
    @State private var draftEmoji: String = "🎹"
    @State private var draftHex: String = "38BDF8"
    @State private var profileToDelete: PlayerProfile? = nil

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let emerald = Color(red: 0.18, green: 0.92, blue: 0.42)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.05, blue: 0.13),
                    Color(red: 0.02, green: 0.03, blue: 0.08)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                Divider().overlay(Color.white.opacity(0.12))

                if showingEditor {
                    profileEditorForm
                } else {
                    tabBar
                    ScrollView(.vertical, showsIndicators: true) {
                        if selectedTab == .players {
                            playersListContent
                        } else {
                            rankingsContent
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 620, minHeight: 520, idealHeight: 620)
        #endif
        .alert(
            "Delete \(profileToDelete?.name ?? "Profile")?",
            isPresented: Binding(
                get: { profileToDelete != nil },
                set: { if !$0 { profileToDelete = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) { profileToDelete = nil }
            Button("Delete", role: .destructive) {
                if let target = profileToDelete {
                    profileStore.deleteProfile(target.id)
                }
                profileToDelete = nil
            }
        } message: {
            Text("This removes this player's Career progress, Learning progress, streak, and song scores.")
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(profileStore.activeProfile.accentColor.opacity(0.22))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(profileStore.activeProfile.accentColor.opacity(0.75), lineWidth: 1.5))
                Text(profileStore.activeProfile.avatarEmoji)
                    .font(.system(size: 20))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(showingEditor ? (editingProfile == nil ? "NEW PLAYER PROFILE" : "EDIT PROFILE") : "PLAYER PROFILES")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(.white)
                Text("Separate Career & Learning progress • Shared song leaderboards")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
            }

            Spacer()

            if !showingEditor, let onOpenBandStats {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        onOpenBandStats()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.orange)
                        Text("STREAK")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                if showingEditor {
                    showingEditor = false
                    editingProfile = nil
                } else {
                    dismiss()
                }
            } label: {
                Text(showingEditor ? "Cancel" : "Done")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Tabs

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(Tab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selectedTab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab == .players ? "person.2.fill" : "crown.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(tab.rawValue.uppercased())
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.8)
                    }
                    .foregroundStyle(active ? .black : .white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(active ? (tab == .players ? cyan : gold) : Color.white.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: - Players Tab

    private var playersListContent: some View {
        let rankingsById = Dictionary(uniqueKeysWithValues: profileStore.allProfileRankings().map { ($0.profile.id, $0) })

        return VStack(spacing: 12) {
            ForEach(profileStore.profiles) { profile in
                let isActive = profile.id == profileStore.activeProfileId
                let stats = rankingsById[profile.id]

                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(profile.accentColor.opacity(isActive ? 0.30 : 0.15))
                            .frame(width: 48, height: 48)
                            .overlay(
                                Circle().strokeBorder(
                                    profile.accentColor.opacity(isActive ? 1.0 : 0.45),
                                    lineWidth: isActive ? 2.5 : 1.2
                                )
                            )
                        Text(profile.avatarEmoji)
                            .font(.system(size: 24))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(profile.name)
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            if isActive {
                                Text("ACTIVE")
                                    .font(.system(size: 9, weight: .black, design: .rounded))
                                    .tracking(0.8)
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(profile.accentColor, in: Capsule())
                            }
                        }

                        HStack(spacing: 10) {
                            statBadge("👑", "\(stats?.crowns ?? 0)")
                            statBadge("★", "\(stats?.totalStars ?? 0)")
                            statBadge("🏆", "\(stats?.careerStars ?? 0)★")
                            statBadge("🎓", "\(stats?.lessonsCompleted ?? 0)/\(LearningCurriculum.allLessons.count)")
                            statBadge("🔥", "\(stats?.dailyStreak ?? 0)d")
                        }
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        if !isActive {
                            Button {
                                profileStore.switchProfile(to: profile.id)
                            } label: {
                                Text("SWITCH")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(profile.accentColor, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            beginEdit(profile)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.8))
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.10), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Edit profile")

                        if profileStore.profiles.count > 1 {
                            Button {
                                profileToDelete = profile
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.42))
                                    .frame(width: 30, height: 30)
                                    .background(Color.red.opacity(0.14), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Delete profile")
                        }
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(isActive ? profile.accentColor.opacity(0.14) : Color.white.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(isActive ? profile.accentColor.opacity(0.8) : Color.white.opacity(0.12), lineWidth: isActive ? 1.8 : 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture {
                    if !isActive {
                        profileStore.switchProfile(to: profile.id)
                    }
                }
            }

            Button {
                beginCreate()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text("ADD NEW PLAYER")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(1.0)
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    LinearGradient(colors: [cyan, emerald], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14)
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(20)
    }

    private func statBadge(_ icon: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(icon).font(.system(size: 10))
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.78))
        }
    }

    // MARK: - Rankings Tab

    private var rankingsContent: some View {
        let rankings = profileStore.allProfileRankings()
        let songMap = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
        let scoredSongs = profileStore.allSongIdsWithScores()
            .compactMap { id -> (Song, [LeaderboardEntry])? in
                guard let song = songMap[id] else { return nil }
                let board = profileStore.leaderboard(for: id)
                return board.isEmpty ? nil : (song, board)
            }
            .sorted { a, b in
                if a.1.count != b.1.count { return a.1.count > b.1.count }
                return (a.1.first?.record.bestScore ?? 0) > (b.1.first?.record.bestScore ?? 0)
            }

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("OVERALL PLAYER RANKINGS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(gold)

                ForEach(Array(rankings.enumerated()), id: \.element.id) { idx, rank in
                    let isActive = rank.profile.id == profileStore.activeProfileId
                    HStack(spacing: 12) {
                        Text("#\(idx + 1)")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(idx == 0 ? gold : (idx == 1 ? Color(white: 0.85) : Color.white.opacity(0.55)))
                            .frame(width: 30, alignment: .leading)

                        Text(rank.profile.avatarEmoji)
                            .font(.system(size: 20))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(rank.profile.name)
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                if isActive {
                                    Text("YOU")
                                        .font(.system(size: 8, weight: .black, design: .rounded))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(rank.profile.accentColor, in: Capsule())
                                }
                            }
                            Text("\(rank.songsPlayed) songs • Career \(rank.careerStars)★ • Learn \(rank.lessonsCompleted)/\(LearningCurriculum.allLessons.count) • 🔥 \(rank.dailyStreak)d")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.60))
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                Text("👑")
                                    .font(.system(size: 12))
                                Text("\(rank.crowns)")
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                                    .foregroundStyle(gold)
                            }
                            Text("\(rank.totalStars)★ total")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(idx == 0 ? gold.opacity(0.11) : Color.white.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(idx == 0 ? gold.opacity(0.45) : Color.white.opacity(0.10), lineWidth: 1)
                    )
                }
            }

            if !scoredSongs.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("SONG HIGH SCORE CROWNS")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(cyan)

                    ForEach(scoredSongs.prefix(20), id: \.0.id) { song, board in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(song.title)
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(board.count) player\(board.count == 1 ? "" : "s")")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.5))
                            }

                            ForEach(Array(board.prefix(4).enumerated()), id: \.element.id) { pos, entry in
                                HStack(spacing: 8) {
                                    Text(pos == 0 ? "👑" : "#\(pos + 1)")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundStyle(pos == 0 ? gold : .white.opacity(0.5))
                                        .frame(width: 24, alignment: .leading)
                                    Text(entry.profile.avatarEmoji)
                                        .font(.system(size: 13))
                                    Text(entry.profile.name)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(pos == 0 ? 1.0 : 0.8))
                                    Spacer()
                                    Text("\(entry.record.bestStars)★")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(gold)
                                    Text(entry.record.bestScore.formatted())
                                        .font(.system(size: 12, weight: .black, design: .monospaced))
                                        .foregroundStyle(pos == 0 ? gold : .white.opacity(0.85))
                                        .frame(width: 72, alignment: .trailing)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Text("No Play Mode scores yet!")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Finish any song in Play Mode or Versus Mode to claim crowns on the shared leaderboard.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
        }
        .padding(20)
    }

    // MARK: - Create / Edit Form

    private var profileEditorForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: draftHex).opacity(0.25))
                            .frame(width: 64, height: 64)
                            .overlay(Circle().strokeBorder(Color(hex: draftHex), lineWidth: 2.5))
                        Text(draftEmoji)
                            .font(.system(size: 32))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("PLAYER NAME")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.6))
                        TextField("Enter player name", text: $draftName)
                            .textFieldStyle(.plain)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: draftHex).opacity(0.7), lineWidth: 1.2))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("AVATAR")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.6))

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(PlayerProfile.avatarPresets, id: \.self) { emoji in
                            let selected = draftEmoji == emoji
                            Button {
                                draftEmoji = emoji
                            } label: {
                                Text(emoji)
                                    .font(.system(size: 24))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(
                                        selected ? Color(hex: draftHex).opacity(0.30) : Color.white.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .strokeBorder(selected ? Color(hex: draftHex) : Color.white.opacity(0.12), lineWidth: selected ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("COLOR")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.6))

                    HStack(spacing: 10) {
                        ForEach(PlayerProfile.colorPresets, id: \.hex) { preset in
                            let selected = draftHex == preset.hex
                            Button {
                                draftHex = preset.hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: preset.hex))
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: selected ? 3 : 0)
                                    )
                                    .shadow(color: selected ? Color(hex: preset.hex).opacity(0.8) : .clear, radius: 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    saveEditor()
                } label: {
                    Text(editingProfile == nil ? "CREATE & SWITCH TO PLAYER" : "SAVE CHANGES")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color(hex: draftHex), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(22)
        }
    }

    private func beginCreate() {
        editingProfile = nil
        draftName = ""
        let nextIdx = profileStore.profiles.count
        draftEmoji = PlayerProfile.avatarPresets[nextIdx % PlayerProfile.avatarPresets.count]
        draftHex = PlayerProfile.colorPresets[nextIdx % PlayerProfile.colorPresets.count].hex
        showingEditor = true
    }

    private func beginEdit(_ profile: PlayerProfile) {
        editingProfile = profile
        draftName = profile.name
        draftEmoji = profile.avatarEmoji
        draftHex = profile.accentHex
        showingEditor = true
    }

    private func saveEditor() {
        if let existing = editingProfile {
            profileStore.updateProfile(existing.id, name: draftName, avatarEmoji: draftEmoji, accentHex: draftHex)
        } else {
            let created = profileStore.addProfile(name: draftName, avatarEmoji: draftEmoji, accentHex: draftHex)
            profileStore.switchProfile(to: created.id)
        }
        showingEditor = false
        editingProfile = nil
    }
}
