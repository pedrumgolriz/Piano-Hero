import SwiftUI

// MARK: - Arcade "SELECT SONG" Console Menu

struct SongLibraryView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var bleManager: BLEMIDIManager
    @ObservedObject var profileStore: PlayerProfileStore
    let songs: [Song]
    let onSelectSong: (Song, GameMode) -> Void
    let onImportFile: () -> Void
    let onOpenBluetooth: () -> Void
    let onOpenSettings: () -> Void
    var onOpenCareer: () -> Void = {}
    var onOpenLearning: () -> Void = {}
    var learningCompleted: Int = 0
    var learningTotal: Int = 12
    var careerStars: Int = 0
    var onOpenProfile: () -> Void = {}
    var onOpenProfileSwitcher: () -> Void = {}
    var onOpenVersus: (Song?) -> Void = { _ in }
    var dailyStreak: Int = 0
    var onOpenCredits: () -> Void = {}

    @State private var searchText: String = ""
    @State private var selectedGenre: String = "All"
    @State private var selectedDifficulty: SongDifficulty? = nil
    @State private var selectedSongID: String? = nil
    @AppStorage("PianoHero.LibrarySort") private var sortRaw: String = LibrarySort.featured.rawValue
    @FocusState private var searchFocused: Bool
    @FocusState private var listFocused: Bool

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .featured }

    // Palette
    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let emerald = Color(red: 0.18, green: 0.92, blue: 0.42)
    private let amber = Color(red: 1.0, green: 0.58, blue: 0.12)
    private let violet = Color(red: 0.62, green: 0.42, blue: 1.0)

    // MARK: Filtering + sorting

    private var availableGenres: [String] {
        let preferredOrder = ["Classical", "Ragtime & Jazz", "Traditional", "Rock", "Animated Films", "Film & Games"]
        let presentGenres = Set(songs.filter { !$0.isImported }.map(\.genre))
        var list = ["All"]
        for g in preferredOrder where presentGenres.contains(g) {
            list.append(g)
        }
        for g in presentGenres.sorted() where !list.contains(g) {
            list.append(g)
        }
        if songs.contains(where: { $0.isImported }) { list.append("Imported") }
        return list
    }

    private func count(for genre: String) -> Int {
        if genre == "All" { return songs.count }
        if genre == "Imported" { return songs.filter(\.isImported).count }
        return songs.filter { !$0.isImported && $0.genre == genre }.count
    }

    private var catalogIndex: [String: Int] {
        var d: [String: Int] = [:]
        for (i, s) in songs.enumerated() where d[s.id] == nil { d[s.id] = i }
        return d
    }

    private var filteredSongs: [Song] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = songs.filter { song in
            let genreOK: Bool
            if selectedGenre == "All" {
                genreOK = true
            } else if selectedGenre == "Imported" {
                genreOK = song.isImported
            } else {
                genreOK = !song.isImported && song.genre == selectedGenre
            }
            guard genreOK else { return false }
            if let diff = selectedDifficulty, song.difficulty != diff { return false }
            if !q.isEmpty {
                return song.title.lowercased().contains(q)
                    || song.artist.lowercased().contains(q)
                    || song.genre.lowercased().contains(q)
            }
            return true
        }
        return sorted(base)
    }

    private func sorted(_ list: [Song]) -> [Song] {
        let order = catalogIndex
        func idx(_ s: Song) -> Int { order[s.id] ?? Int.max }
        func byTitle(_ a: Song, _ b: Song) -> Bool {
            let c = a.title.localizedCaseInsensitiveCompare(b.title)
            if c != .orderedSame { return c == .orderedAscending }
            return idx(a) < idx(b)
        }
        func featuredFirst(_ a: Song, _ b: Song) -> Bool {
            if a.featured != b.featured { return a.featured }
            if a.featured && b.featured && idx(a) != idx(b) { return idx(a) < idx(b) }
            return byTitle(a, b)
        }
        switch sort {
        case .featured:
            return list.sorted(by: featuredFirst)
        case .title:
            return list.sorted(by: byTitle)
        case .artist:
            return list.sorted { a, b in
                let c = a.artist.localizedCaseInsensitiveCompare(b.artist)
                if c != .orderedSame { return c == .orderedAscending }
                return byTitle(a, b)
            }
        case .difficulty:
            return list.sorted { a, b in
                if a.difficulty.rank != b.difficulty.rank { return a.difficulty.rank < b.difficulty.rank }
                return byTitle(a, b)
            }
        case .duration:
            return list.sorted { a, b in
                let da = a.metadataDuration ?? a.duration
                let db = b.metadataDuration ?? b.duration
                if da != db { return da < db }
                return byTitle(a, b)
            }
        case .highScore:
            return list.sorted { a, b in
                let sa = engine.highScores[a.id]?.bestScore ?? -1
                let sb = engine.highScores[b.id]?.bestScore ?? -1
                if sa != sb { return sa > sb }
                return featuredFirst(a, b)
            }
        case .lastPlayed:
            return list.sorted { a, b in
                let da = engine.lastPlayedDates[a.id]
                let db = engine.lastPlayedDates[b.id]
                switch (da, db) {
                case let (x?, y?):
                    if x != y { return x > y }
                    return featuredFirst(a, b)
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return featuredFirst(a, b)
                }
            }
        }
    }

    private var selectedSong: Song? {
        let list = filteredSongs
        if let id = selectedSongID, let s = list.first(where: { $0.id == id }) { return s }
        return list.first
    }

    private func displayVersion(_ song: Song) -> Song {
        song.id == BuiltInSongs.furEliseId
            ? BuiltInSongs.furEliseDisplayCard(inAMajor: engine.furEliseInAMajor, base: song)
            : song
    }

    // MARK: Body

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 560 || geo.size.width < 1000
            let narrow = geo.size.width < 760
            ZStack {
                stageBackground

                VStack(spacing: 0) {
                    Group {
                        if geo.size.width < 1400 {
                            stackedHeaderBanner(compact: true, narrow: narrow)
                        } else {
                            headerBanner(compact: compact, narrow: narrow)
                        }
                    }
                    chromeStrip(compact: compact, narrow: narrow)
                    filterChipsRow(compact: compact)
                    splitPanel(compact: compact, narrow: narrow, totalWidth: geo.size.width)
                    bottomActionBar(compact: compact, narrow: narrow)
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($listFocused)
        .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
        .onKeyPress(.downArrow) { moveSelection(1); return .handled }
        .onKeyPress(.return) { startSelected(.play); return .handled }
        .onKeyPress(keys: ["p", "l"]) { press in
            if searchFocused { return .ignored }
            startSelected(press.key == "p" ? .practice : .listen)
            return .handled
        }
        .onAppear {
            if selectedSongID == nil { selectedSongID = filteredSongs.first?.id }
            DispatchQueue.main.async { listFocused = true }
            PianoToneManager.shared.librarySelectedSong = selectedSong
        }
        .onChange(of: searchText) { _, _ in keepSelectionValid() }
        .onChange(of: selectedGenre) { _, _ in keepSelectionValid() }
        .onChange(of: selectedDifficulty) { _, _ in keepSelectionValid() }
        .onChange(of: selectedSongID) { _, _ in PianoToneManager.shared.librarySelectedSong = selectedSong }
    }

    private func keepSelectionValid() {
        let list = filteredSongs
        if let id = selectedSongID, list.contains(where: { $0.id == id }) { return }
        selectedSongID = list.first?.id
    }

    private func moveSelection(_ delta: Int) {
        let list = filteredSongs
        guard !list.isEmpty else { return }
        let current = list.firstIndex(where: { $0.id == selectedSong?.id }) ?? 0
        let next = max(0, min(list.count - 1, current + delta))
        selectedSongID = list[next].id
    }

    private func startSelected(_ mode: GameMode) {
        guard let s = selectedSong else { return }
        onSelectSong(displayVersion(s), mode)
    }

    // MARK: Background

    private var stageBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.16, blue: 0.20),
                    Color(red: 0.03, green: 0.07, blue: 0.14),
                    Color(red: 0.01, green: 0.02, blue: 0.05)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(red: 0.10, green: 0.62, blue: 0.70).opacity(0.38), .clear],
                center: .top, startRadius: 10, endRadius: 620
            )
            RadialGradient(
                colors: [Color(red: 0.42, green: 0.16, blue: 0.72).opacity(0.30), .clear],
                center: .bottomTrailing, startRadius: 10, endRadius: 640
            )
            // Subtle stage filigree swirls
            Canvas { ctx, size in
                for i in 0..<7 {
                    let r = CGFloat(60 + i * 46)
                    var p = Path()
                    p.addArc(center: CGPoint(x: size.width * 0.08, y: -20), radius: r,
                             startAngle: .degrees(10), endAngle: .degrees(150), clockwise: false)
                    ctx.stroke(p, with: .color(Color.cyan.opacity(0.05)), lineWidth: 2)
                    var q = Path()
                    q.addArc(center: CGPoint(x: size.width * 0.94, y: size.height + 10), radius: r,
                             startAngle: .degrees(190), endAngle: .degrees(340), clockwise: false)
                    ctx.stroke(q, with: .color(Color.purple.opacity(0.07)), lineWidth: 2)
                }
            }
            // Vignette
            RadialGradient(
                colors: [.clear, Color.black.opacity(0.55)],
                center: .center, startRadius: 260, endRadius: 1100
            )
        }
        .ignoresSafeArea()
    }

    // MARK: Header

    private func profileSwitcherPill(compact: Bool) -> some View {
        let p = profileStore.activeProfile
        return Button(action: onOpenProfileSwitcher) {
            HStack(spacing: 6) {
                Text(p.avatarEmoji)
                    .font(.system(size: compact ? 12 : 14))
                Text(p.name)
                    .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 6 : 8)
            .background(p.accentColor.opacity(0.22), in: Capsule())
            .overlay(Capsule().strokeBorder(p.accentColor.opacity(0.85), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .help("Switch Player Profile & View All-Profiles Leaderboard")
    }

    private func versusModePill(compact: Bool, narrow: Bool) -> some View {
        Button(action: { onOpenVersus(selectedSong) }) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.shield.fill")
                    .font(.system(size: compact ? 11 : 13, weight: .black))
                Text("VERSUS")
                    .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 6 : 9)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.24, blue: 0.68), Color(red: 0.56, green: 0.22, blue: 1.0)],
                    startPoint: .top, endPoint: .bottom
                ),
                in: Capsule()
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
            .shadow(color: Color(red: 0.96, green: 0.24, blue: 0.68).opacity(0.55), radius: 9)
        }
        .buttonStyle(.plain)
        .help("Turn-based pass-and-play Versus battle for 2–4 players")
    }

    private func headerBanner(compact: Bool, narrow: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                Text("SELECT SONG")
                    .font(.system(size: compact ? 26 : 40, weight: .black, design: .default))
                    .italic()
                    .tracking(1.5)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Color.white,
                                Color(red: 0.78, green: 0.96, blue: 1.0),
                                Color(red: 0.55, green: 0.86, blue: 0.95),
                                Color.white
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.cyan.opacity(0.65), radius: 10)
                    .shadow(color: Color.black.opacity(0.8), radius: 2, y: 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !compact {
                    HStack(spacing: 8) {
                        Text("PIANO HERO")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                LinearGradient(colors: [gold, Color(red: 1.0, green: 0.58, blue: 0.16)],
                                               startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                        Text("\(songs.count) SONGS")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(cyan)
                    }
                }
            }

            if compact {
                Text("\(songs.count) SONGS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(gold, in: Capsule())
            }

            Spacer(minLength: 8)

            profileSwitcherPill(compact: compact)

            Button(action: onOpenProfile) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: compact ? 11 : 12, weight: .black))
                        .foregroundStyle(Color(red: 1.0, green: 0.52, blue: 0.14))
                    Text("\(dailyStreak)d")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.18))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 8 : 10)
                .padding(.vertical, compact ? 6 : 8)
                .background(Color.white.opacity(0.11), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(red: 1.0, green: 0.52, blue: 0.14).opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Daily Practice Streak & Band Stats")

            versusModePill(compact: compact, narrow: narrow)

            Button(action: onOpenLearning) {
                HStack(spacing: 7) {
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: compact ? 11 : 13, weight: .black))
                    Text((narrow || compact) ? "LEARN" : "LEARNING MODE")
                        .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                    if !narrow {
                        Text("\(learningCompleted)/\(learningTotal)")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.25), in: Capsule())
                    }
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 6 : 9)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.30, green: 0.96, blue: 0.62), Color(red: 0.10, green: 0.78, blue: 0.62)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.65), lineWidth: 1))
                .shadow(color: Color(red: 0.20, green: 0.92, blue: 0.55).opacity(0.6), radius: 10)
            }
            .buttonStyle(.plain)
            .help("Learning Mode: step-by-step beginner lessons that lead into real songs")

            Button(action: onOpenCareer) {
                HStack(spacing: 7) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: compact ? 11 : 13, weight: .black))
                    Text("CAREER MODE")
                        .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                    if careerStars > 0 && !narrow {
                        Text("\(careerStars)★")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.25), in: Capsule())
                    }
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 6 : 9)
                .background(
                    LinearGradient(
                        colors: [gold, Color(red: 1.0, green: 0.56, blue: 0.14)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.65), lineWidth: 1))
                .shadow(color: gold.opacity(0.65), radius: 10)
            }
            .buttonStyle(.plain)

            PianoSoundButton(style: .library, compact: compact || narrow, song: selectedSong)

            bluetoothPill(compact: compact, narrow: narrow)

            Button(action: onOpenCredits) {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: compact ? 11 : 12, weight: .bold))
                        .foregroundStyle(gold)
                    if !narrow {
                        Text("CREDITS")
                            .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 9 : 12)
                .padding(.vertical, compact ? 6 : 8)
                .background(
                    LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(gold.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Credits, Open Source License & Tip Jar")

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: compact ? 14 : 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: compact ? 32 : 40, height: compact ? 32 : 40)
                    .background(
                        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                       startPoint: .top, endPoint: .bottom),
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .padding(.horizontal, compact ? 16 : 26)
        .padding(.top, compact ? 8 : 18)
        .padding(.bottom, compact ? 6 : 12)
    }

    /// iPad portrait / narrow windows: title on the first row, mode buttons on a second row so nothing is crushed.
    private func stackedHeaderBanner(compact: Bool, narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {

            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                Text("SELECT SONG")
                    .font(.system(size: compact ? 26 : 40, weight: .black, design: .default))
                    .italic()
                    .tracking(1.5)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Color.white,
                                Color(red: 0.78, green: 0.96, blue: 1.0),
                                Color(red: 0.55, green: 0.86, blue: 0.95),
                                Color.white
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.cyan.opacity(0.65), radius: 10)
                    .shadow(color: Color.black.opacity(0.8), radius: 2, y: 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !compact {
                    HStack(spacing: 8) {
                        Text("PIANO HERO")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                LinearGradient(colors: [gold, Color(red: 1.0, green: 0.58, blue: 0.16)],
                                               startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                        Text("\(songs.count) SONGS")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(cyan)
                    }
                }
            }

            if false {
                Text("\(songs.count) SONGS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(gold, in: Capsule())
            }

            Spacer(minLength: 8)


                Spacer(minLength: 8)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .center, spacing: 10) {
            profileSwitcherPill(compact: compact)

            Button(action: onOpenProfile) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: compact ? 11 : 12, weight: .black))
                        .foregroundStyle(Color(red: 1.0, green: 0.52, blue: 0.14))
                    Text("\(dailyStreak)d")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.18))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 8 : 10)
                .padding(.vertical, compact ? 6 : 8)
                .background(Color.white.opacity(0.11), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(red: 1.0, green: 0.52, blue: 0.14).opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Daily Practice Streak & Band Stats")

            versusModePill(compact: compact, narrow: narrow)

            Button(action: onOpenLearning) {
                HStack(spacing: 7) {
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: compact ? 11 : 13, weight: .black))
                    Text((narrow || compact) ? "LEARN" : "LEARNING MODE")
                        .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                    if !narrow {
                        Text("\(learningCompleted)/\(learningTotal)")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.25), in: Capsule())
                    }
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 6 : 9)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.30, green: 0.96, blue: 0.62), Color(red: 0.10, green: 0.78, blue: 0.62)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.65), lineWidth: 1))
                .shadow(color: Color(red: 0.20, green: 0.92, blue: 0.55).opacity(0.6), radius: 10)
            }
            .buttonStyle(.plain)
            .help("Learning Mode: step-by-step beginner lessons that lead into real songs")

            Button(action: onOpenCareer) {
                HStack(spacing: 7) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: compact ? 11 : 13, weight: .black))
                    Text("CAREER MODE")
                        .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                    if careerStars > 0 && !narrow {
                        Text("\(careerStars)★")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.25), in: Capsule())
                    }
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 6 : 9)
                .background(
                    LinearGradient(
                        colors: [gold, Color(red: 1.0, green: 0.56, blue: 0.14)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.65), lineWidth: 1))
                .shadow(color: gold.opacity(0.65), radius: 10)
            }
            .buttonStyle(.plain)

            PianoSoundButton(style: .library, compact: compact || narrow, song: selectedSong)

            bluetoothPill(compact: compact, narrow: narrow)

            Button(action: onOpenCredits) {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: compact ? 11 : 12, weight: .bold))
                        .foregroundStyle(gold)
                    if !narrow {
                        Text("CREDITS")
                            .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 9 : 12)
                .padding(.vertical, compact ? 6 : 8)
                .background(
                    LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(gold.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Credits, Open Source License & Tip Jar")

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: compact ? 14 : 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: compact ? 32 : 40, height: compact ? 32 : 40)
                    .background(
                        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                       startPoint: .top, endPoint: .bottom),
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Settings")

                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func bluetoothPill(compact: Bool, narrow: Bool) -> some View {
        let connected = bleManager.isConnected
        let tint = connected ? emerald : Color.orange
        return HStack(spacing: 8) {
            Button(action: onOpenBluetooth) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(tint)
                        .frame(width: 9, height: 9)
                        .shadow(color: tint, radius: 5)
                    Image(systemName: "pianokeys")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                    if !narrow {
                        Text(connected ? (bleManager.connectedPeripheralName ?? "Piano Connected") : "The ONE Piano COLOR")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Text(connected ? "CONNECTED" : "CONNECT")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tint, in: Capsule())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, compact ? 5 : 8)
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(0.6), lineWidth: 1.2))
            }
            .buttonStyle(.plain)
            .help(connected ? "Manage Bluetooth piano" : "Connect The ONE Piano COLOR")

            if !narrow {
                Button(action: { bleManager.testKeyLightsSweep() }) {
                    Image(systemName: "lightbulb.max.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(gold)
                        .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
                        .background(Color.black.opacity(0.45), in: Circle())
                        .overlay(Circle().strokeBorder(gold.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Test key LEDs")
            }
        }
    }

    // MARK: Brushed chrome sort & filter strip

    private func chromeStrip(compact: Bool, narrow: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            Text("SORT BY:")
                .font(.system(size: compact ? 12 : 15, weight: .black, design: .default))
                .tracking(1.0)
                .foregroundStyle(Color(white: 0.12))
                .fixedSize()

            Menu {
                ForEach(LibrarySort.allCases) { option in
                    Button {
                        sortRaw = option.rawValue
                    } label: {
                        if option == sort {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(option.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(sort.title)
                        .font(.system(size: compact ? 11 : 13, weight: .black, design: .rounded))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .black))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, compact ? 4 : 6)
                .background(
                    LinearGradient(colors: [Color(white: 0.28), Color(white: 0.08)], startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                TextField("", text: $searchText, prompt: Text(narrow ? "Search…" : "Search title, artist, or genre…").foregroundStyle(.white.opacity(0.45)))
                    .textFieldStyle(.plain)
                    .font(.system(size: compact ? 12 : 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .focused($searchFocused)
                    .onSubmit { searchFocused = false; listFocused = true }
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, compact ? 5 : 7)
            .frame(maxWidth: narrow ? 200 : 340)
            .background(Color(white: 0.08).opacity(0.92), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.black.opacity(0.6), lineWidth: 1))

            Text("\(filteredSongs.count) / \(songs.count)")
                .font(.system(size: compact ? 11 : 13, weight: .black, design: .monospaced))
                .foregroundStyle(Color(white: 0.12))
                .fixedSize()
        }
        .padding(.horizontal, compact ? 16 : 26)
        .padding(.vertical, compact ? 5 : 8)
        .background(chromeBackground)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.9)).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.7)).frame(height: 1.5) }
    }

    private var chromeBackground: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(white: 0.96), location: 0.0),
                    .init(color: Color(white: 0.74), location: 0.35),
                    .init(color: Color(white: 0.88), location: 0.55),
                    .init(color: Color(white: 0.62), location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            // Brushed horizontal grain
            Canvas { ctx, size in
                var y: CGFloat = 0
                var i = 0
                while y < size.height {
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    let dark = i % 3 == 0
                    ctx.stroke(p, with: .color(dark ? Color.black.opacity(0.05) : Color.white.opacity(0.10)), lineWidth: 0.6)
                    y += 1.5
                    i += 1
                }
            }
        }
    }

    // MARK: Filter chips

    private func filterChipsRow(compact: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("GENRE")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(availableGenres, id: \.self) { genre in
                    let active = selectedGenre == genre
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { selectedGenre = genre }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: genreIcon(for: genre))
                                .font(.system(size: 9, weight: .bold))
                            Text("\(genre.uppercased()) \(count(for: genre))")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .fixedSize()
                        }
                        .foregroundStyle(active ? .black : .white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(active ? genreAccent(for: genre) : Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().strokeBorder(active ? Color.white.opacity(0.5) : Color.white.opacity(0.16), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 6)

                Text("DIFFICULTY")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.5))
                difficultyChip(title: "ALL", diff: nil, color: .white)
                ForEach(SongDifficulty.allCases, id: \.self) { diff in
                    difficultyChip(title: diff.rawValue, diff: diff, color: diff.color)
                }

                if selectedGenre != "All" || selectedDifficulty != nil || !searchText.isEmpty {
                    Button {
                        searchText = ""
                        selectedGenre = "All"
                        selectedDifficulty = nil
                    } label: {
                        Text("RESET")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(cyan)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(Capsule().strokeBorder(cyan.opacity(0.6), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, compact ? 16 : 26)
            .padding(.vertical, compact ? 5 : 8)
        }
    }

    private func difficultyChip(title: String, diff: SongDifficulty?, color: Color) -> some View {
        let active = selectedDifficulty == diff
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { selectedDifficulty = diff }
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .fixedSize()
                .foregroundStyle(active ? .black : color.opacity(0.95))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(active ? color : Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(active ? Color.white.opacity(0.5) : color.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: Two-column split

    private func splitPanel(compact: Bool, narrow: Bool, totalWidth: CGFloat) -> some View {
        let inset: CGFloat = compact ? 12 : 22
        let leftWidth = max(narrow ? 210 : 250, min(440, (totalWidth - inset * 2) * (narrow ? 0.34 : 0.34)))
        return HStack(alignment: .top, spacing: compact ? 10 : 16) {
            leftShowcase(compact: compact)
                .frame(width: leftWidth)
            setlist(compact: compact, narrow: narrow)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, inset)
        .padding(.bottom, compact ? 6 : 12)
        .frame(maxHeight: .infinity)
    }

    // MARK: Left showcase

    private func leftShowcase(compact: Bool) -> some View {
        Group {
            if let song = selectedSong {
                let shown = displayVersion(song)
                GeometryReader { lg in
                  ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: compact ? 6 : 10) {
                        coverArt(shown, compact: compact,
                                 height: compact ? 118 : max(196, min(300, lg.size.height - (song.id == BuiltInSongs.furEliseId ? 370 : 330))))
                        if song.id == BuiltInSongs.furEliseId {
                            furEliseKeyToggle(compact: compact)
                        }
                        statsPanel(song, compact: compact)
                        playDifficultyPicker(compact: compact)
                    }
                    .frame(minHeight: lg.size.height, alignment: .top)
                  }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 34))
                        .foregroundStyle(.white.opacity(0.35))
                    Text("No song selected")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func genreGradient(_ song: Song) -> [Color] {
        if song.isImported {
            return [Color(red: 0.10, green: 0.45, blue: 0.55), Color(red: 0.04, green: 0.12, blue: 0.22)]
        }
        switch song.genre {
        case "Classical": return [Color(red: 0.16, green: 0.22, blue: 0.58), Color(red: 0.05, green: 0.05, blue: 0.20)]
        case "Rock": return [Color(red: 0.62, green: 0.08, blue: 0.16), Color(red: 0.12, green: 0.02, blue: 0.06)]
        case "Animated Films": return [Color(red: 0.36, green: 0.16, blue: 0.70), Color(red: 0.08, green: 0.04, blue: 0.26)]
        case "Film & Games": return [Color(red: 0.55, green: 0.30, blue: 0.08), Color(red: 0.16, green: 0.08, blue: 0.03)]
        case "Ragtime & Jazz": return [Color(red: 0.62, green: 0.40, blue: 0.08), Color(red: 0.16, green: 0.08, blue: 0.02)]
        case "Traditional": return [Color(red: 0.08, green: 0.46, blue: 0.32), Color(red: 0.02, green: 0.12, blue: 0.10)]
        default: return [song.accentColor.opacity(0.8), Color.black]
        }
    }

    private func coverArt(_ song: Song, compact: Bool, height: CGFloat) -> some View {
        let colors = genreGradient(song)
        return ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)

            // Spotlight rays
            Canvas { ctx, size in
                let origin = CGPoint(x: size.width * 0.5, y: -10)
                for i in 0..<9 {
                    let a = Double(i) * 20.0 + 5
                    let rad = a * .pi / 180
                    var p = Path()
                    p.move(to: origin)
                    p.addLine(to: CGPoint(x: origin.x + CGFloat(cos(rad)) * size.width * 1.4 - size.width * 0.3,
                                          y: origin.y + CGFloat(sin(rad)) * size.height * 1.6))
                    ctx.stroke(p, with: .color(Color.white.opacity(i % 2 == 0 ? 0.07 : 0.03)), lineWidth: 10)
                }
            }

            // Piano keys strip along the bottom
            HStack(spacing: 2) {
                ForEach(0..<14, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .overlay(Rectangle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.8))
                }
            }
            .frame(height: compact ? 22 : 34)
            .frame(maxHeight: .infinity, alignment: .bottom)

            // Emblem
            Image(systemName: song.isImported ? "doc.text.fill" : genreIcon(for: song.genre))
                .font(.system(size: compact ? 34 : 58, weight: .black))
                .foregroundStyle(
                    LinearGradient(colors: [.white, song.accentColor], startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: song.accentColor.opacity(0.9), radius: 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(compact ? 10 : 16)
                .opacity(0.95)

            VStack(alignment: .leading, spacing: compact ? 2 : 4) {
                Text(song.genre.uppercased() + (song.isImported && song.genre != "Imported" ? " • IMPORTED" : ""))
                    .font(.system(size: compact ? 8 : 10, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(genreAccent(for: song.isImported ? "Imported" : song.genre), in: Capsule())
                Text(song.title)
                    .font(.system(size: compact ? 15 : 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                Text(song.artist)
                    .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
            .padding(compact ? 10 : 14)
            .padding(.bottom, compact ? 4 : 8)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.75), Color(white: 0.45), Color.white.opacity(0.25)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 2
                )
        )
        .shadow(color: colors[0].opacity(0.55), radius: 14, y: 4)
    }

    private func furEliseKeyToggle(compact: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "tuningfork")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(gold)
            Text("KEY")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 2)
            Button {
                if engine.furEliseInAMajor { engine.toggleFurEliseKey() }
            } label: {
                Text("A Minor (Original)")
                    .font(.system(size: compact ? 9 : 10, weight: .black, design: .rounded))
                    .fixedSize()
                    .foregroundStyle(!engine.furEliseInAMajor ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(!engine.furEliseInAMajor ? Color(red: 1.0, green: 0.48, blue: 0.28) : Color.white.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
            Button {
                if !engine.furEliseInAMajor { engine.toggleFurEliseKey() }
            } label: {
                Text("A Major")
                    .font(.system(size: compact ? 9 : 10, weight: .black, design: .rounded))
                    .fixedSize()
                    .foregroundStyle(engine.furEliseInAMajor ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(engine.furEliseInAMajor ? gold : Color.white.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(gold.opacity(0.35), lineWidth: 1))
    }

    private func statsPanel(_ song: Song, compact: Bool) -> some View {
        let hs = engine.highScores[song.id]
        let last = engine.lastPlayedDates[song.id]
        let dur = max(1, song.metadataDuration ?? max(1, song.duration - 1.8))
        let nps = Double(song.displayNoteCount) / dur
        let labelW: CGFloat = compact ? 62 : 76

        return VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack {
                Text("DIFFICULTY & STATS")
                    .font(.system(size: compact ? 9 : 11, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(Color(white: 0.85))
                Spacer()
                Text(song.difficulty.rawValue)
                    .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(song.difficulty.color, in: Capsule())
            }

            HStack(spacing: 8) {
                statLabel("DIFFICULTY", width: labelW, compact: compact)
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(i < song.difficulty.meterSegments ? song.difficulty.color : Color.white.opacity(0.10))
                            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                            .shadow(color: i < song.difficulty.meterSegments ? song.difficulty.color.opacity(0.8) : .clear, radius: 4)
                            .frame(height: compact ? 8 : 11)
                    }
                }
            }

            HStack(spacing: 8) {
                statLabel("INTENSITY", width: labelW, compact: compact)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.10))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(LinearGradient(colors: [emerald, gold, amber, Color(red: 1.0, green: 0.2, blue: 0.6)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * CGFloat(min(1.0, nps / 10.0)))
                    }
                }
                .frame(height: compact ? 8 : 11)
                Text(String(format: "%.1f/s", nps))
                    .font(.system(size: compact ? 9 : 10, weight: .black, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize()
            }

            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)

            HStack(spacing: 6) {
                statTile("LENGTH", song.formattedDuration, compact: compact)
                statTile("NOTES", song.displayNoteCount.formatted(), compact: compact)
                statTile("TEMPO", "\(Int(song.bpm)) BPM", compact: compact)
            }

            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("BEST SCORE")
                        .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.55))
                    Text(hs.map { $0.bestScore.formatted() } ?? "—")
                        .font(.system(size: compact ? 14 : 18, weight: .black, design: .rounded))
                        .foregroundStyle(gold)
                }
                Spacer()
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in
                        let lit = i < (hs?.bestStars ?? 0)
                        Image(systemName: lit ? "star.fill" : "star")
                            .font(.system(size: compact ? 11 : 14, weight: .bold))
                            .foregroundStyle(lit ? gold : Color.white.opacity(0.22))
                            .shadow(color: lit ? gold.opacity(0.7) : .clear, radius: 4)
                    }
                }
            }

            if let leader = profileStore.leader(for: song.id) {
                let boardCount = profileStore.leaderboard(for: song.id).count
                let isMe = leader.profile.id == profileStore.activeProfileId
                Button(action: onOpenProfileSwitcher) {
                    HStack(spacing: 6) {
                        Text("👑")
                            .font(.system(size: compact ? 10 : 12))
                        Text(isMe ? "YOU LEAD" : leader.profile.name.uppercased())
                            .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(isMe ? emerald : gold)
                            .lineLimit(1)
                        Spacer()
                        Text(leader.record.bestScore.formatted())
                            .font(.system(size: compact ? 10 : 12, weight: .black, design: .monospaced))
                            .foregroundStyle(gold)
                        if boardCount > 1 {
                            Text("(\(boardCount))")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, compact ? 4 : 6)
                    .background(gold.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(gold.opacity(0.35), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: compact ? 9 : 11, weight: .bold))
                Text("LAST PLAYED")
                    .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(LastPlayedStore.label(for: last))
                    .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                    .foregroundStyle(last == nil ? .white.opacity(0.55) : cyan)
            }
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 8)
            .padding(.vertical, compact ? 4 : 6)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
        }
        .padding(compact ? 9 : 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(
                    LinearGradient(colors: [Color(white: 0.16).opacity(0.92), Color(white: 0.05).opacity(0.95)],
                                   startPoint: .top, endPoint: .bottom)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.2
                )
        )
    }

    private func statLabel(_ text: String, width: CGFloat, compact: Bool) -> some View {
        Text(text)
            .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
            .tracking(1.0)
            .foregroundStyle(.white.opacity(0.6))
            .frame(width: width, alignment: .leading)
    }

    private func statTile(_ label: String, _ value: String, compact: Bool) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: compact ? 7 : 8, weight: .black, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.system(size: compact ? 11 : 13, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 3 : 5)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
    }

    // MARK: Right setlist

    private func setlist(compact: Bool, narrow: Bool) -> some View {
        let list = filteredSongs
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                if list.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 34))
                            .foregroundStyle(.white.opacity(0.35))
                        Text("No songs match your filters")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                        Button("Show All \(songs.count) Songs") {
                            searchText = ""
                            selectedGenre = "All"
                            selectedDifficulty = nil
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, song in
                            setlistRow(song, index: index, compact: compact, narrow: narrow)
                                .id(song.id)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .onChange(of: selectedSongID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo(id, anchor: nil)
                }
            }
        }
        .background(
            LinearGradient(colors: [Color.black.opacity(0.62), Color(red: 0.02, green: 0.05, blue: 0.09).opacity(0.72)],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(
            Rectangle()
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.2
                )
        )
    }

    private func setlistRow(_ song: Song, index: Int, compact: Bool, narrow: Bool) -> some View {
        let selected = selectedSong?.id == song.id
        let shown = displayVersion(song)
        let hs = engine.highScores[song.id]
        let rowH: CGFloat = compact ? 32 : 40

        return ZStack {
            if selected {
                goldHighlight
            } else {
                (index % 2 == 0 ? Color.white.opacity(0.025) : Color.clear)
            }

            HStack(spacing: compact ? 8 : 12) {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: compact ? 10 : 11, weight: .black, design: .monospaced))
                    .foregroundStyle(selected ? Color.black.opacity(0.55) : Color.white.opacity(0.35))
                    .frame(width: 24, alignment: .trailing)

                Text(shown.title)
                    .font(.system(size: compact ? 13 : 16, weight: .black, design: .rounded))
                    .foregroundStyle(selected ? Color.black : Color.white)
                    .lineLimit(1)
                    .layoutPriority(2)

                if song.featured {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(selected ? Color.black.opacity(0.6) : gold)
                }

                if !narrow {
                    Text(shown.artist)
                        .font(.system(size: compact ? 11 : 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? Color.black.opacity(0.65) : Color(white: 0.68))
                        .lineLimit(1)
                        .layoutPriority(1)
                }

                Spacer(minLength: 6)

                if let leader = profileStore.leader(for: song.id) {
                    let isMe = leader.profile.id == profileStore.activeProfileId
                    HStack(spacing: 3) {
                        Text("👑")
                            .font(.system(size: 9))
                        Text(narrow ? leader.profile.name : "\(leader.profile.name) · \(leader.record.bestScore.formatted())")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? .black : (isMe ? emerald : gold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        selected
                            ? Color.black.opacity(0.14)
                            : (isMe ? emerald.opacity(0.15) : gold.opacity(0.14)),
                        in: Capsule()
                    )
                    .fixedSize()
                }

                if !narrow {
                    Text(song.isImported ? "IMPORTED" : song.genre.uppercased())
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(selected ? Color.black.opacity(0.7) : genreAccent(for: song.isImported ? "Imported" : song.genre))
                        .fixedSize()
                }

                Text(song.difficulty.rawValue)
                    .font(.system(size: 8, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(song.difficulty.color, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(selected ? 0.35 : 0), lineWidth: 0.8))
                    .fixedSize()

                Text(song.formattedDuration)
                    .font(.system(size: compact ? 10 : 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(selected ? Color.black.opacity(0.75) : Color.white.opacity(0.7))
                    .frame(width: 40, alignment: .trailing)

                if !compact {
                    HStack(spacing: 1) {
                        ForEach(0..<5, id: \.self) { i in
                            let lit = i < (hs?.bestStars ?? 0)
                            Image(systemName: lit ? "star.fill" : "star")
                                .font(.system(size: 8))
                                .foregroundStyle(lit ? (selected ? Color(red: 0.45, green: 0.28, blue: 0.0) : gold) : (selected ? Color.black.opacity(0.25) : Color.white.opacity(0.18)))
                        }
                    }
                    .frame(width: 52)
                }
            }
            .padding(.horizontal, compact ? 8 : 14)

            if selected {
                VStack {
                    DiamondPointer().fill(Color.white).frame(width: 18, height: 13).offset(y: -6)
                        .shadow(color: .black.opacity(0.5), radius: 1)
                    Spacer()
                    DiamondPointer().fill(Color.white).frame(width: 18, height: 13).offset(y: 6)
                        .shadow(color: .black.opacity(0.5), radius: 1)
                }
            }
        }
        .frame(height: rowH)
        .overlay(alignment: .bottom) {
            if !selected {
                Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            selectedSongID = song.id
            onSelectSong(displayVersion(song), .play)
        }
        .onTapGesture {
            selectedSongID = song.id
            searchFocused = false
            listFocused = true
        }
    }

    private var goldHighlight: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.98, green: 0.86, blue: 0.40), location: 0.0),
                    .init(color: Color(red: 0.90, green: 0.72, blue: 0.20), location: 0.45),
                    .init(color: Color(red: 0.70, green: 0.50, blue: 0.08), location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            // Subtle brushed texture
            Canvas { ctx, size in
                var x: CGFloat = 0
                var i = 0
                while x < size.width {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(i % 4 == 0 ? Color.white.opacity(0.10) : Color.black.opacity(0.04)), lineWidth: 0.7)
                    x += 3
                    i += 1
                }
            }
            VStack {
                Rectangle().fill(Color.white.opacity(0.75)).frame(height: 1.2)
                Spacer()
                Rectangle().fill(Color.black.opacity(0.45)).frame(height: 1.2)
            }
        }
    }

    // MARK: Play Mode difficulty (EASY | MED | HARD)

    private func playDifficultyPicker(compact: Bool) -> some View {
        VStack(spacing: compact ? 4 : 6) {
            Text("PLAY DIFFICULTY")
                .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 2) {
                ForEach(PracticeDifficulty.allCases) { tier in
                    let active = engine.playDifficulty == tier
                    Button {
                        engine.selectPlayDifficulty(tier)
                    } label: {
                        Text(tier == .medium ? "MED" : tier.shortLabel)
                            .font(.system(size: compact ? 9 : 11, weight: .black, design: .rounded))
                            .tracking(0.5)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(active ? .black : tier.color.opacity(0.95))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, compact ? 4 : 6)
                            .background(active ? tier.color : Color.clear, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(HUDView.playTierHelp(tier))
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(engine.playDifficulty.color.opacity(0.55), lineWidth: 1))

            Text(HUDView.playTierHands(engine.playDifficulty, handFilter: .both))
                .font(.system(size: compact ? 8 : 9, weight: .heavy, design: .rounded))
                .foregroundStyle(engine.playDifficulty.color.opacity(0.9))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(compact ? 8 : 10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Color(white: 0.16).opacity(0.92), Color(white: 0.05).opacity(0.95)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
        )
    }

    // MARK: Bottom fret-button action bar

    private func bottomActionBar(compact: Bool, narrow: Bool) -> some View {
        HStack(spacing: compact ? 8 : 18) {
            fretButton(color: emerald, label: narrow ? "PLAY" : "PLAY SONG", hint: "↵", compact: compact) { startSelected(.play) }
            fretButton(color: cyan, label: "PRACTICE", hint: "P", compact: compact) { startSelected(.practice) }
            fretButton(color: amber, label: narrow ? "LISTEN" : "LISTEN / PREVIEW", hint: "L", compact: compact) { startSelected(.listen) }
            fretButton(color: violet, label: narrow ? "IMPORT" : "IMPORT SHEET", hint: nil, compact: compact) { onImportFile() }
            Spacer(minLength: 4)
            fretButton(color: Color(white: 0.88), label: narrow ? "SORT" : "CHANGE SORTING", hint: nil, compact: compact) {
                withAnimation(.easeOut(duration: 0.15)) { sortRaw = sort.next.rawValue }
            }
        }
        .padding(.horizontal, compact ? 12 : 24)
        .padding(.vertical, compact ? 6 : 10)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Color(white: 0.13), Color(white: 0.03)], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.55), Color(white: 0.4)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1.5)
        }
    }

    private func fretButton(color: Color, label: String, hint: String?, compact: Bool, action: @escaping () -> Void) -> some View {
        let d: CGFloat = compact ? 20 : 26
        return Button(action: action) {
            HStack(spacing: compact ? 6 : 8) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(colors: [Color.white.opacity(0.85), color, color.opacity(0.75)],
                                           center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: d * 0.8)
                        )
                    Circle()
                        .strokeBorder(Color.black.opacity(0.75), lineWidth: 2)
                    Ellipse()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: d * 0.45, height: d * 0.22)
                        .offset(y: -d * 0.22)
                }
                .frame(width: d, height: d)
                .shadow(color: color.opacity(0.7), radius: 6)

                Text(label)
                    .font(.system(size: compact ? 10 : 13, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()

                #if os(macOS)
                if let hint, !compact {
                    Text(hint)
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
                }
                #endif
            }
            .padding(.horizontal, compact ? 8 : 12)
            .padding(.vertical, compact ? 4 : 6)
            .background(
                LinearGradient(colors: [Color.white.opacity(0.12), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                in: Capsule()
            )
            .overlay(Capsule().strokeBorder(color.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(label != "IMPORT SHEET" && label != "IMPORT" && selectedSong == nil)
    }

    // MARK: Genre helpers

    private func genreIcon(for genre: String) -> String {
        switch genre {
        case "All": return "sparkles"
        case "Classical": return "pianokeys"
        case "Rock": return "guitars.fill"
        case "Animated Films": return "wand.and.stars"
        case "Ragtime & Jazz": return "music.mic"
        case "Traditional": return "star.fill"
        case "Imported": return "doc.text.fill"
        default: return "music.note"
        }
    }

    private func genreAccent(for genre: String) -> Color {
        switch genre {
        case "All": return Color(red: 1.0, green: 0.84, blue: 0.18)
        case "Classical": return Color(red: 0.25, green: 0.90, blue: 1.0)
        case "Rock": return Color(red: 1.0, green: 0.34, blue: 0.42)
        case "Animated Films": return Color(red: 0.72, green: 0.56, blue: 1.0)
        case "Ragtime & Jazz": return Color(red: 1.0, green: 0.78, blue: 0.20)
        case "Traditional": return Color(red: 0.22, green: 0.94, blue: 0.60)
        case "Imported": return Color(red: 0.40, green: 0.85, blue: 0.90)
        default: return Color.cyan
        }
    }
}

/// Small diamond / chevron pointer used above and below the gold selected row.
struct DiamondPointer: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

