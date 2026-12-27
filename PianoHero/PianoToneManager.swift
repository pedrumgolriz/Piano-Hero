import Foundation
import Combine

/// Controls The ONE keyboard's built-in tones (voices) over BLE MIDI SysEx, with
/// manual selection, automatic per-song matching, per-song overrides, and an optional dual layer.
@MainActor
final class PianoToneManager: ObservableObject {
    static let shared = PianoToneManager()

    private enum Keys {
        static let auto = "PianoHero.Tone.AutoPerSong"
        static let table = "PianoHero.Tone.Table"
        static let tableLocked = "PianoHero.Tone.TableManuallyChosen"
        static let manual = "PianoHero.Tone.ManualTone"
        static let overrides = "PianoHero.Tone.SongOverrides"
        static let layer1On = "PianoHero.Tone.Layer2Enabled"
        static let layer1Tone = "PianoHero.Tone.Layer2Tone"
    }

    // MARK: Published state

    /// Auto-Sound per Song (default ON). When OFF, the manually chosen sound is locked across songs.
    @Published var autoPerSong: Bool {
        didSet {
            UserDefaults.standard.set(autoPerSong, forKey: Keys.auto)
            applyDesiredTone(force: true)
        }
    }

    /// Active tone table (TOC = The ONE Piano COLOR).
    @Published private(set) var table: String
    @Published private(set) var tableWasAutoDetected = false

    /// The tone the app wants on Layer 0 (main).
    @Published private(set) var selectedTone: PianoTone
    /// Layer 1 (stacked "Dual Layer") state.
    @Published private(set) var layer1Enabled: Bool
    @Published private(set) var layer1Tone: PianoTone

    /// song.id -> tone address key ("msb:lsb:program") chosen by the user for that song.
    @Published private(set) var songOverrides: [String: String]

    /// Song currently open in the player (nil in the library / menus).
    @Published private(set) var activeSong: Song? = nil
    /// Song highlighted in the library (used for the recommendation badge there).
    @Published var librarySelectedSong: Song? = nil

    // Read back from the keyboard (5D 01 settings reply)
    @Published private(set) var keyboardMainTone: PianoTone? = nil
    @Published private(set) var keyboardMainAddress: String? = nil
    @Published private(set) var keyboardLayer1Tone: PianoTone? = nil
    @Published private(set) var keyboardLayer1Enabled: Bool? = nil
    @Published private(set) var sessionReady = false

    @Published private(set) var isConnected = false
    @Published private(set) var connectedName: String? = nil

    private weak var ble: BLEMIDIManager?
    private var cancellables: Set<AnyCancellable> = []
    private var lastSentMain: String? = nil
    private var lastSentLayer1: String? = nil

    private init() {
        let d = UserDefaults.standard
        autoPerSong = (d.object(forKey: Keys.auto) as? Bool) ?? true
        let savedTable = d.string(forKey: Keys.table) ?? PianoToneCatalog.defaultTable
        table = PianoToneCatalog.tables.contains(savedTable) ? savedTable : PianoToneCatalog.defaultTable
        songOverrides = (d.dictionary(forKey: Keys.overrides) as? [String: String]) ?? [:]
        layer1Enabled = d.bool(forKey: Keys.layer1On)
        let t = PianoToneCatalog.tables.contains(savedTable) ? savedTable : PianoToneCatalog.defaultTable
        if let key = d.string(forKey: Keys.manual), let tone = Self.tone(forKey: key, table: t) {
            selectedTone = tone
        } else {
            selectedTone = PianoToneCatalog.tone(named: "Acoustic Grand Piano", in: t) ?? PianoToneCatalog.acousticGrand
        }
        if let key = d.string(forKey: Keys.layer1Tone), let tone = Self.tone(forKey: key, table: t) {
            layer1Tone = tone
        } else {
            layer1Tone = PianoToneCatalog.tone(named: "Strings Ensemble", in: t)
                ?? PianoToneCatalog.tones(for: t).first
                ?? PianoToneCatalog.acousticGrand
        }
    }

    // MARK: - Wiring

    func attach(to ble: BLEMIDIManager) {
        guard self.ble !== ble else { return }
        self.ble = ble
        ble.onToneSysEx = { [weak self] body in self?.handleSysEx(body) }
        ble.onToneSessionReady = { [weak self] in self?.sessionDidStart() }
        ble.onToneDisconnected = { [weak self] in self?.pianoDisconnected() }
        ble.$isConnected
            .receive(on: RunLoop.main)
            .sink { [weak self] connected in
                guard let self else { return }
                self.isConnected = connected
                self.connectedName = connected ? self.ble?.connectedPeripheralName : nil
            }
            .store(in: &cancellables)
    }

    // MARK: - Derived state

    var tones: [PianoTone] { PianoToneCatalog.tones(for: table) }
    var categories: [String] { PianoToneCatalog.categories(for: table) }

    /// Song the picker is describing: the open song, otherwise the highlighted library song.
    var contextSong: Song? { activeSong ?? librarySelectedSong }

    var isInsideSong: Bool { activeSong != nil }

    func recommendedTone(for song: Song) -> PianoTone {
        PianoSongToneMatcher.recommendedTone(for: song, table: table)
    }

    func overrideTone(for song: Song) -> PianoTone? {
        guard let key = songOverrides[song.id] else { return nil }
        return Self.tone(forKey: key, table: table)
    }

    func hasOverride(for song: Song) -> Bool { overrideTone(for: song) != nil }

    /// Tone that Auto mode would use for the song (override if saved, else recommendation).
    func autoTone(for song: Song) -> PianoTone {
        overrideTone(for: song) ?? recommendedTone(for: song)
    }

    /// Tone reported by the keyboard, if known.
    var keyboardToneName: String? {
        if let t = keyboardMainTone { return t.displayName }
        if let a = keyboardMainAddress { return "Bank \(a)" }
        return nil
    }

    private static func tone(forKey key: String, table: String) -> PianoTone? {
        PianoToneCatalog.tones(for: table).first { $0.addressKey == key }
    }

    private func toneForAddress(msb: UInt8, lsb: UInt8, program: UInt8) -> PianoTone? {
        PianoToneCatalog.tone(msb: msb, lsb: lsb, program: program, in: table)
    }

    // MARK: - Song lifecycle

    func songDidStart(_ song: Song) {
        activeSong = song
        applyDesiredTone(force: false)
    }

    func songDidEnd() {
        activeSong = nil
        // Keep whatever is sounding; the next song (or manual choice) decides the next change.
    }

    // MARK: - User actions

    /// User picked a main tone from the picker / presets.
    func userSelectedTone(_ tone: PianoTone) {
        if autoPerSong, let song = activeSong {
            songOverrides[song.id] = tone.addressKey
            saveOverrides()
        } else if !autoPerSong || activeSong == nil {
            UserDefaults.standard.set(tone.addressKey, forKey: Keys.manual)
        }
        selectedTone = tone
        sendMainTone(tone, force: true)
    }

    /// "Save for this song" — stores the current tone as this song's override.
    func saveCurrentToneForActiveSong() {
        guard let song = activeSong else { return }
        songOverrides[song.id] = selectedTone.addressKey
        saveOverrides()
    }

    /// "Reset to Auto" — forgets this song's override and re-applies the recommendation.
    func resetOverrideForActiveSong() {
        guard let song = activeSong else { return }
        songOverrides.removeValue(forKey: song.id)
        saveOverrides()
        applyDesiredTone(force: true)
    }

    func setAutoPerSong(_ on: Bool) {
        guard autoPerSong != on else { return }
        if !on {
            // Locking: remember what's playing now as the manual sound.
            UserDefaults.standard.set(selectedTone.addressKey, forKey: Keys.manual)
        }
        autoPerSong = on
    }

    func selectTable(_ newTable: String, manual: Bool = true) {
        guard PianoToneCatalog.tables.contains(newTable) else { return }
        if manual { UserDefaults.standard.set(true, forKey: Keys.tableLocked) }
        guard newTable != table else { return }
        table = newTable
        tableWasAutoDetected = !manual
        UserDefaults.standard.set(newTable, forKey: Keys.table)
        remapTonesToTable()
    }

    private func remapTonesToTable() {
        let d = UserDefaults.standard
        if let key = d.string(forKey: Keys.manual), let t = Self.tone(forKey: key, table: table) {
            selectedTone = t
        } else if let t = PianoToneCatalog.tones(for: table).first(where: { $0.program == selectedTone.program && $0.bankMSB == 0 }) {
            selectedTone = t
        } else {
            selectedTone = PianoToneCatalog.tones(for: table).first ?? selectedTone
        }
        if let key = d.string(forKey: Keys.layer1Tone), let t = Self.tone(forKey: key, table: table) {
            layer1Tone = t
        } else if let t = PianoToneCatalog.tone(named: "Strings Ensemble", in: table) {
            layer1Tone = t
        }
        if let a = keyboardMainAddress { refreshKeyboardToneNames(address: a) }
        applyDesiredTone(force: true)
    }

    // MARK: Dual layer

    func setLayer1Enabled(_ on: Bool) {
        layer1Enabled = on
        UserDefaults.standard.set(on, forKey: Keys.layer1On)
        sendLayer1(force: true)
    }

    func userSelectedLayer1Tone(_ tone: PianoTone) {
        layer1Tone = tone
        UserDefaults.standard.set(tone.addressKey, forKey: Keys.layer1Tone)
        if !layer1Enabled {
            layer1Enabled = true
            UserDefaults.standard.set(true, forKey: Keys.layer1On)
        }
        sendLayer1(force: true)
    }

    // MARK: - Applying

    private func desiredMainTone() -> PianoTone {
        if autoPerSong, let song = activeSong {
            return autoTone(for: song)
        }
        if autoPerSong, activeSong == nil {
            return selectedTone
        }
        // Manual lock
        if let key = UserDefaults.standard.string(forKey: Keys.manual), let t = Self.tone(forKey: key, table: table) {
            return t
        }
        return selectedTone
    }

    private func applyDesiredTone(force: Bool) {
        let tone = desiredMainTone()
        selectedTone = tone
        sendMainTone(tone, force: force)
        sendLayer1(force: force)
    }

    private var canSend: Bool { ble?.isConnected == true && sessionReady }

    private func sendMainTone(_ tone: PianoTone, force: Bool) {
        guard canSend, let ble else { return }
        if !force && lastSentMain == tone.addressKey { return }
        lastSentMain = tone.addressKey
        ble.sendToneSysEx(body: [0x06, 0x00, 0x00, 0x01]) // enable Layer 0
        ble.sendToneSysEx(body: [0x06, 0x01, 0x00, tone.bankMSB & 0x7F, tone.bankLSB & 0x7F, tone.program & 0x7F])
        ble.sendToneSysEx(body: [0x1D, 0x01]) // read back
    }

    private func sendLayer1(force: Bool) {
        guard canSend, let ble else { return }
        let key = layer1Enabled ? "on|" + layer1Tone.addressKey : "off"
        if !force && lastSentLayer1 == key { return }
        lastSentLayer1 = key
        if layer1Enabled {
            ble.sendToneSysEx(body: [0x06, 0x01, 0x01, layer1Tone.bankMSB & 0x7F, layer1Tone.bankLSB & 0x7F, layer1Tone.program & 0x7F])
            ble.sendToneSysEx(body: [0x06, 0x00, 0x01, 0x01])
        } else {
            ble.sendToneSysEx(body: [0x06, 0x00, 0x01, 0x00])
        }
    }

    private func saveOverrides() {
        UserDefaults.standard.set(songOverrides, forKey: Keys.overrides)
    }

    // MARK: - Connection events

    private func sessionDidStart() {
        sessionReady = true
        isConnected = true
        connectedName = ble?.connectedPeripheralName
        lastSentMain = nil
        lastSentLayer1 = nil
        // Guess the table from the Bluetooth name before any tone is known.
        if !UserDefaults.standard.bool(forKey: Keys.tableLocked),
           let name = connectedName?.lowercased(), name.contains("color"), table != "TOC" {
            selectTable("TOC", manual: false)
        }
        applyDesiredTone(force: true)
    }

    private func pianoDisconnected() {
        sessionReady = false
        isConnected = false
        connectedName = nil
        keyboardMainTone = nil
        keyboardMainAddress = nil
        keyboardLayer1Tone = nil
        keyboardLayer1Enabled = nil
        lastSentMain = nil
        lastSentLayer1 = nil
    }

    /// `body` is the SysEx content after F0, without F7.
    private func handleSysEx(_ body: [UInt8]) {
        let header: [UInt8] = [0x00, 0x20, 0x2B, 0x69]
        guard body.count >= header.count + 2, Array(body.prefix(4)) == header else { return }
        let rest = Array(body.dropFirst(4))
        if rest[0] == 0x40, rest[1] == 0x00 {
            return // hello reply
        }
        guard rest[0] == 0x5D, rest[1] == 0x01 else { return }
        let data = Array(rest.dropFirst(2))
        guard data.count >= 9 else { return }

        // Reply lists LSB before MSB (reverse of the 06 01 command).
        let mainLSB = data[6], mainMSB = data[7], mainProg = data[8]
        keyboardMainAddress = "\(mainMSB):\(mainLSB):\(mainProg)"

        if !UserDefaults.standard.bool(forKey: Keys.tableLocked),
           let detected = PianoToneCatalog.detectTable(current: table, msb: mainMSB, lsb: mainLSB, program: mainProg) {
            selectTable(detected, manual: false)
        }
        keyboardMainTone = toneForAddress(msb: mainMSB, lsb: mainLSB, program: mainProg)

        if data.count >= 12 {
            keyboardLayer1Enabled = data[1] != 0
            keyboardLayer1Tone = toneForAddress(msb: data[10], lsb: data[9], program: data[11])
        }
    }

    private func refreshKeyboardToneNames(address: String) {
        let parts = address.split(separator: ":").compactMap { UInt8($0) }
        guard parts.count == 3 else { return }
        keyboardMainTone = toneForAddress(msb: parts[0], lsb: parts[1], program: parts[2])
    }
}
