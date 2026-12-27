import SwiftUI

// MARK: - Compact Sound button (Song Select header + Player top bar)

struct PianoSoundButton: View {
    enum Style { case library, player }

    @ObservedObject var tones: PianoToneManager = .shared
    var style: Style = .player
    var compact: Bool = false
    /// Song the picker should describe (library: highlighted song; player: open song).
    var song: Song? = nil

    @State private var showPicker = false

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let violet = Color(red: 0.70, green: 0.52, blue: 1.0)

    private var label: String { tones.selectedTone.displayName }

    var body: some View {
        Button {
            showPicker = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "pianokeys")
                    .font(.system(size: style == .player ? 11 : (compact ? 11 : 12), weight: .bold))
                    .foregroundStyle(violet)
                if !(style == .player && compact) {
                    Text(label)
                        .font(.system(size: style == .player ? 11 : (compact ? 10 : 12), weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: style == .player ? 96 : 130, alignment: .leading)
                        .fixedSize(horizontal: style == .player || (style == .library && !compact), vertical: false)
                }
                if tones.autoPerSong {
                    Text("AUTO")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(gold, in: Capsule())
                }
                if tones.layer1Enabled {
                    Text("+2")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(violet.opacity(0.7), in: Capsule())
                }
            }
            .padding(.horizontal, style == .player ? 9 : (compact ? 9 : 11))
            .padding(.vertical, style == .player ? 6 : (compact ? 6 : 8))
            .background(Color.black.opacity(style == .player ? 0.0 : 0.45), in: Capsule())
            .background(Color.white.opacity(style == .player ? 0.12 : 0.0), in: Capsule())
            .overlay(Capsule().strokeBorder(violet.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .help("Piano sound: \(label)\(tones.autoPerSong ? " (Auto per Song)" : " (Locked)")")
        .sheet(isPresented: $showPicker) {
            PianoSoundPickerView(tones: tones, song: style == .player ? song : (song ?? tones.librarySelectedSong), isInsideSong: style == .player)
        }
    }
}

// MARK: - Sound Picker

struct PianoSoundPickerView: View {
    @ObservedObject var tones: PianoToneManager
    let song: Song?
    let isInsideSong: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var category: String? = nil
    @State private var showDualLayer = false
    @State private var layerTarget: LayerTarget = .main

    enum LayerTarget { case main, layer1 }

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let emerald = Color(red: 0.18, green: 0.92, blue: 0.42)
    private let violet = Color(red: 0.70, green: 0.52, blue: 1.0)

    private static let presetNames = [
        "Acoustic Grand Piano", "Bright Piano", "E.Piano", "Honky-Tonk Piano", "Harpsichord",
        "Church Organ", "Rock Organ", "Strings Ensemble", "Nylon Guitar", "Sawtooth Lead"
    ]
    private static let presetLabels: [String: String] = [
        "Nylon Guitar": "Acoustic Guitar",
        "Sawtooth Lead": "Synth Lead",
        "Strings Ensemble": "Strings"
    ]
    private static let dualLayerNames = [
        "Strings Ensemble", "Slow Strings", "Synth Strings", "New Age Pad", "Choir Aahs",
        "Church Organ", "Warm" // "Warm" filtered out if missing
    ]

    private var presets: [PianoTone] {
        Self.presetNames.compactMap { PianoToneCatalog.tone(named: $0, in: tones.table) }
    }

    private var dualPresets: [PianoTone] {
        Self.dualLayerNames.compactMap { PianoToneCatalog.tone(named: $0, in: tones.table) }
    }

    private var filtered: [PianoTone] {
        let q = PianoToneCatalog.normalize(search)
        return tones.tones.filter { t in
            if let category, t.category != category { return false }
            if q.isEmpty { return true }
            return PianoToneCatalog.normalize(t.displayName).contains(q) || t.category.lowercased().contains(q)
        }
    }

    private var highlightedTone: PianoTone {
        layerTarget == .main ? tones.selectedTone : tones.layer1Tone
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    statusCard
                    autoSection
                    presetStrip
                    dualLayerSection
                    browserSection
                }
                .padding(16)
            }
        }
        .background(
            LinearGradient(colors: [Color(red: 0.08, green: 0.07, blue: 0.14), Color(red: 0.03, green: 0.03, blue: 0.06)],
                           startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 600, minHeight: 560, idealHeight: 700)
        #endif
        .onAppear { showDualLayer = tones.layer1Enabled }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "pianokeys")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(violet)
            VStack(alignment: .leading, spacing: 1) {
                Text("PIANO SOUND")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white)
                Text("The ONE built-in tones")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            tableMenu
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var tableMenu: some View {
        Menu {
            ForEach(PianoToneCatalog.tables, id: \.self) { t in
                Button {
                    tones.selectTable(t)
                } label: {
                    if t == tones.table {
                        Label("\(t) · \(PianoToneCatalog.tableDescription(t))", systemImage: "checkmark")
                    } else {
                        Text("\(t) · \(PianoToneCatalog.tableDescription(t))")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(tones.table)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                Text("\(tones.tones.count)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.12), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Tone table — TOC is The ONE Piano COLOR")
    }

    // MARK: Status

    private var statusCard: some View {
        let connected = tones.isConnected
        let tint = connected ? emerald : Color.orange
        return HStack(spacing: 12) {
            Circle()
                .fill(tint)
                .frame(width: 10, height: 10)
                .shadow(color: tint, radius: 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(connected ? (tones.connectedName ?? "Piano connected") : "Piano not connected")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(connected
                     ? (tones.sessionReady ? "Tone control ready" : "Starting tone session…")
                     : "Your choice is applied as soon as the piano connects")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(connected ? "KEYBOARD PLAYING" : "SELECTED")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.5))
                Text((connected ? tones.keyboardToneName : nil) ?? tones.selectedTone.displayName)
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(gold)
                    .lineLimit(1)
                if tones.layer1Enabled {
                    Text("+ \(tones.layer1Tone.displayName)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(violet)
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    // MARK: Auto

    private var autoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto per Song")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(tones.autoPerSong
                         ? "Each song opens with its matching sound."
                         : "Sound locked — your choice stays across all songs.")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Toggle("", isOn: Binding(get: { tones.autoPerSong }, set: { tones.setAutoPerSong($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(gold)
            }

            if let song {
                let rec = tones.recommendedTone(for: song)
                let override = tones.overrideTone(for: song)
                HStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            badge("RECOMMENDED", rec.displayName, cyan)
                            if let override {
                                badge("SAVED FOR SONG", override.displayName, gold)
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    if isInsideSong {
                        if override != nil {
                            Button("Reset to Auto") { tones.resetOverrideForActiveSong() }
                                .buttonStyle(SoundChipButtonStyle(tint: cyan))
                        } else if tones.autoPerSong && tones.selectedTone != rec {
                            Button("Save for this song") { tones.saveCurrentToneForActiveSong() }
                                .buttonStyle(SoundChipButtonStyle(tint: gold))
                        }
                    }
                }
                if isInsideSong && tones.autoPerSong {
                    Text("Picking a sound while this song is open saves it for this song.")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                } else if !isInsideSong && tones.autoPerSong {
                    Text("Starts the song to save a custom sound just for it.")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    private func badge(_ label: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 8, weight: .black, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(.black)
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(tint, in: Capsule())
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    // MARK: Presets

    private var presetStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("QUICK PRESETS")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets) { tone in
                        let active = layerTarget == .main ? tone == tones.selectedTone : tone == tones.layer1Tone
                        Button {
                            pick(tone)
                        } label: {
                            Text(Self.presetLabels[tone.displayName] ?? tone.displayName)
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(active ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(active ? gold : Color.white.opacity(0.10), in: Capsule())
                                .overlay(Capsule().strokeBorder(active ? Color.white.opacity(0.6) : Color.white.opacity(0.18), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: Dual layer

    private var dualLayerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showDualLayer.toggle() }
                    if !showDualLayer { layerTarget = .main }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showDualLayer ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .black))
                        Text("DUAL LAYER (LAYER 2)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.8)
                        if tones.layer1Enabled {
                            Text("ON")
                                .font(.system(size: 8, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(violet, in: Capsule())
                        }
                    }
                    .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
                Spacer()
                Toggle("", isOn: Binding(get: { tones.layer1Enabled }, set: { on in
                    tones.setLayer1Enabled(on)
                    if on { showDualLayer = true } else { layerTarget = .main }
                }))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(violet)
            }

            if showDualLayer {
                Text("Stack a second sound on top of the main tone.")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(dualPresets) { tone in
                            let active = tones.layer1Enabled && tone == tones.layer1Tone
                            Button {
                                tones.userSelectedLayer1Tone(tone)
                            } label: {
                                Text(tone.displayName)
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundStyle(active ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(active ? violet : Color.white.opacity(0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Picker("", selection: $layerTarget) {
                    Text("List picks: Main sound").tag(LayerTarget.main)
                    Text("List picks: Layer 2").tag(LayerTarget.layer1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Browser

    private var browserSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionTitle("ALL TONES")
                Spacer()
                Text("\(filtered.count) of \(tones.tones.count)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.5))
                TextField("Search tones", text: $search)
                    .textFieldStyle(.plain)
                    .foregroundStyle(.white)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip("All", selected: category == nil) { category = nil }
                    ForEach(tones.categories, id: \.self) { c in
                        categoryChip(c, selected: category == c) { category = (category == c) ? nil : c }
                    }
                }
                .padding(.vertical, 2)
            }

            LazyVStack(spacing: 4) {
                ForEach(filtered) { tone in
                    toneRow(tone)
                }
            }
        }
    }

    private func categoryChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(selected ? .black : .white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? cyan : Color.white.opacity(0.09), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func toneRow(_ tone: PianoTone) -> some View {
        let active = tone == highlightedTone
        return Button {
            pick(tone)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(active ? gold : .white.opacity(0.25))
                Text(tone.displayName)
                    .font(.system(size: 13, weight: active ? .black : .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(tone.category)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(active ? gold.opacity(0.16) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 11, weight: .black, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(.white.opacity(0.7))
    }

    private func pick(_ tone: PianoTone) {
        if layerTarget == .layer1 && showDualLayer {
            tones.userSelectedLayer1Tone(tone)
        } else {
            tones.userSelectedTone(tone)
        }
    }
}

private struct SoundChipButtonStyle: ButtonStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .black, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(tint.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
    }
}
