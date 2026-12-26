import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @StateObject private var bleManager = BLEMIDIManager()
    @StateObject private var engine = GameEngine()
    @StateObject private var career = CareerManager()
    @StateObject private var bandProfile = BandProfileManager()
    @State private var showCareerMode = false

    @State private var songs: [Song] = BuiltInSongs.all
    @State private var showBluetoothSheet = false
    @State private var showSettingsSheet = false
    @State private var showProfileSheet = false
    @State private var showCreditsSheet = false
    @State private var showFileImporter = false
    @State private var isDropTargeted = false
    @State private var importErrorMessage: String? = nil

    #if os(macOS)
    @State private var keyDownMonitor: Any?
    @State private var keyUpMonitor: Any?
    @State private var heldMacKeys: Set<String> = []
    #endif

    // Mac computer keyboard -> MIDI note mapping (two octaves)
    private static let macKeyToMidi: [String: Int] = [
        // Lower octave (C3..B3)
        "z": 48, "x": 50, "c": 52, "v": 53, "b": 55, "n": 57, "m": 59,
        // Middle octave (C4..E5)
        "a": 60, "w": 61, "s": 62, "e": 63, "d": 64, "f": 65, "t": 66,
        "g": 67, "y": 68, "h": 69, "u": 70, "j": 71, "k": 72, "o": 73, "l": 74, "p": 75
    ]

    private let allowedContentTypes: [UTType] = {
        var types: [UTType] = [.midi, .xml, .data]
        if let mxl = UTType(filenameExtension: "mxl") { types.append(mxl) }
        if let musicxml = UTType(filenameExtension: "musicxml") { types.append(musicxml) }
        return types
    }()

    var body: some View {
        ZStack {
            if engine.isFinished {
                let nextCareerId = engine.activeCareerVenue != nil ? engine.song.flatMap { career.nextCareerSongId(after: $0.id) } : nil
                let nextCareerSong = nextCareerId.flatMap { id in songs.first(where: { $0.id == id }) }
                let nextCareerVenue = nextCareerId.flatMap { career.venue(containing: $0) }

                ResultsView(
                    engine: engine,
                    onReplay: { engine.restart() },
                    onSwitchMode: {
                        if let s = engine.song {
                            let nextMode: GameMode = (engine.mode == .play) ? .practice : .play
                            engine.startSong(s, mode: nextMode, careerVenue: engine.activeCareerVenue)
                        }
                    },
                    onLibrary: {
                        showCareerMode = false
                        engine.stopToLibrary()
                    },
                    onNextCareerSong: (nextCareerSong != nil && nextCareerVenue != nil) ? {
                        if let ns = nextCareerSong, let nv = nextCareerVenue {
                            engine.startSong(ns, mode: .play, careerVenue: nv)
                        }
                    } : nil,
                    onBackToCareer: engine.activeCareerVenue != nil ? {
                        showCareerMode = true
                        engine.stopToLibrary()
                    } : nil
                )
            } else if engine.isPlaying {
                stagePlayView
            } else if showCareerMode {
                CareerView(
                    career: career,
                    engine: engine,
                    bleManager: bleManager,
                    songs: songs,
                    onPlayCareerGig: { song, mode, venue in
                        engine.startSong(song, mode: mode, careerVenue: venue)
                    },
                    onSwitchToQuickplay: { showCareerMode = false },
                    onOpenBluetooth: { showBluetoothSheet = true },
                    onOpenSettings: { showSettingsSheet = true },
                    onOpenProfile: { showProfileSheet = true },
                    dailyStreak: bandProfile.currentDailyStreak
                )
            } else {
                SongLibraryView(
                    engine: engine,
                    bleManager: bleManager,
                    songs: songs,
                    onSelectSong: { song, mode in
                        engine.startSong(song, mode: mode, careerVenue: nil)
                    },
                    onImportFile: { showFileImporter = true },
                    onOpenBluetooth: { showBluetoothSheet = true },
                    onOpenSettings: { showSettingsSheet = true },
                    onOpenCareer: { showCareerMode = true },
                    careerStars: career.totalStars,
                    onOpenProfile: { showProfileSheet = true },
                    dailyStreak: bandProfile.currentDailyStreak,
                    onOpenCredits: { showCreditsSheet = true }
                )
            }

            // Glowing Arcade Drag & Drop Overlay
            if isDropTargeted {
                dropOverlay
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            engine.bleManager = bleManager
            engine.careerManager = career
            engine.bandProfile = bandProfile
            bleManager.onNoteOn = { midi, vel in
                engine.handleUserNoteOn(midi: midi, velocity: vel)
            }
            bleManager.onNoteOff = { midi in
                engine.handleUserNoteOff(midi: midi)
            }
            applyDemoLaunchArgIfPresent()
            #if os(macOS)
            installMacKeyboardMonitors()
            #endif
        }
        .onDisappear {
            #if os(macOS)
            removeMacKeyboardMonitors()
            #endif
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: allowedContentTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    importSheetMusic(from: url)
                }
            case .failure(let err):
                importErrorMessage = err.localizedDescription
            }
        }
        .sheet(isPresented: $showBluetoothSheet) {
            BluetoothSheetView(bleManager: bleManager)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsSheetView(engine: engine, bleManager: bleManager, career: career, onOpenCredits: { showCreditsSheet = true })
        }
        .sheet(isPresented: $showProfileSheet) {
            BandProfileView(profile: bandProfile)
        }
        .sheet(isPresented: $showCreditsSheet) {
            CreditsView()
        }
        .alert("Sheet Music Import", isPresented: Binding(
            get: { importErrorMessage != nil },
            set: { if !$0 { importErrorMessage = nil } }
        )) {
            Button("OK") { importErrorMessage = nil }
        } message: {
            Text(importErrorMessage ?? "")
        }
    }

    // MARK: - Active Arcade Stage View (Highway + HUD + 61-Key Piano)

    private var stagePlayView: some View {
        GeometryReader { geo in
            let kbHeight = max(106, min(158, geo.size.height * 0.19))
            let horizInset: CGFloat = max(14, min(32, geo.size.width * 0.02))

            VStack(spacing: 0) {
                ZStack {
                    if engine.displayStyle == .sheet {
                        SheetMusicPlayerView(engine: engine)
                    } else {
                        HighwayView(engine: engine, keyboardHorizontalInset: horizInset)
                    }
                    HUDView(
                        engine: engine,
                        bleManager: bleManager,
                        onBackToLibrary: { engine.stopToLibrary() },
                        onOpenBluetooth: { showBluetoothSheet = true },
                        onOpenSettings: { showSettingsSheet = true },
                        onImportFile: { showFileImporter = true }
                    )

                    if engine.isPaused {
                        pauseOverlay
                    }
                }

                PianoKeyboardView(
                    pressedNotes: engine.activePressedKeys.union(bleManager.activePressedNotes).union(engine.demoSustainingKeys),
                    waitingNotes: engine.waitingNotes,
                    litLEDNotes: bleManager.litGuideNotes,
                    stageBoost: engine.isStageBoostActive,
                    horizontalInset: horizInset,
                    fingerGuides: engine.keyboardFingerGuides,
                    showFingerGuides: engine.showFingerGuides,
                    onNoteOn: { midi in engine.handleUserNoteOn(midi: midi, velocity: 100) },
                    onNoteOff: { midi in engine.handleUserNoteOff(midi: midi) }
                )
                .frame(height: kbHeight)
            }
            .background(Color.black)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("PAUSED")
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .tracking(3.0)
                    .foregroundStyle(.white)
                HStack(spacing: 12) {
                    Button("Resume") { engine.togglePause() }
                        .buttonStyle(.borderedProminent)
                    Button("Restart") { engine.restart() }
                        .buttonStyle(.bordered)
                    Button("Songs") { engine.stopToLibrary() }
                        .buttonStyle(.bordered)
                }
            }
            .padding(28)
            .background(Color(red: 0.08, green: 0.06, blue: 0.16), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(0.22), lineWidth: 1.5))
        }
    }

    private var dropOverlay: some View {
        ZStack {
            Color.black.opacity(0.76).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 56, weight: .black))
                    .foregroundStyle(Color.cyan)
                    .shadow(color: .cyan, radius: 14)
                Text("DROP SHEET MUSIC TO PLAY")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .tracking(2.0)
                    .foregroundStyle(.white)
                Text(".MID • .MIDI • .MUSICXML • .XML • .MXL")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 1.0, green: 0.35, blue: 0.78))
            }
            .padding(44)
            .background(Color(red: 0.07, green: 0.05, blue: 0.16).opacity(0.95), in: RoundedRectangle(cornerRadius: 28))
            .overlay(
                RoundedRectangle(cornerRadius: 28)
                    .strokeBorder(Color.cyan, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            )
            .shadow(color: .cyan.opacity(0.55), radius: 24)
        }
    }

    // MARK: - Sheet Music Import & Drop Handling

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let resolvedURL = url else { return }
            Task { @MainActor in
                importSheetMusic(from: resolvedURL)
            }
        }
        return true
    }

    private func importSheetMusic(from url: URL) {
        do {
            let parsed = try SheetMusicParser.parse(url: url)
            songs.insert(parsed, at: 0)
            engine.startSong(parsed, mode: engine.mode)
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Demo Launch Argument for Visual Verification

    private func applyDemoLaunchArgIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--demo-screen"), idx + 1 < args.count {
            let screen = args[idx + 1].lowercased()
            if screen == "career" {
                showCareerMode = true
            } else if screen == "profile" {
                bandProfile.loadDemoPreview()
                showProfileSheet = true
            } else if screen == "credits" {
                showCreditsSheet = true
            } else if screen != "library" {
                engine.loadDemoState(screen: screen)
            }
        }
    }

    // MARK: - macOS Computer Keyboard Playability

    #if os(macOS)
    private func installMacKeyboardMonitors() {
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.isARepeat { return nil }
            // On the Song Library screen, leave keys alone so Search typing and the
            // setlist shortcuts (arrows, Return, P, L) reach SwiftUI.
            if !engine.isPlaying && !engine.isFinished { return event }
            if event.keyCode == 49 { // Spacebar -> Stage Boost
                engine.activateStageBoost()
                return nil
            }
            if event.keyCode == 53 { // Esc -> Pause
                engine.togglePause()
                return nil
            }
            if let chars = event.charactersIgnoringModifiers?.lowercased(),
               let midi = Self.macKeyToMidi[chars] {
                if !heldMacKeys.contains(chars) {
                    heldMacKeys.insert(chars)
                    engine.handleUserNoteOn(midi: midi, velocity: 102)
                }
                return nil
            }
            return event
        }
        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { event in
            if !engine.isPlaying && !engine.isFinished { return event }
            if let chars = event.charactersIgnoringModifiers?.lowercased(),
               let midi = Self.macKeyToMidi[chars] {
                heldMacKeys.remove(chars)
                engine.handleUserNoteOff(midi: midi)
                return nil
            }
            return event
        }
    }

    private func removeMacKeyboardMonitors() {
        if let m = keyDownMonitor { NSEvent.removeMonitor(m) }
        if let m = keyUpMonitor { NSEvent.removeMonitor(m) }
        keyDownMonitor = nil
        keyUpMonitor = nil
    }
    #endif
}
