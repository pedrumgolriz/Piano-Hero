import Foundation
@preconcurrency import CoreBluetooth
import CoreMIDI
import Combine

struct DiscoveredPiano: Identifiable, Equatable {
    let id: UUID
    let name: String
    var rssi: Int
    let isTheOne: Bool
    let peripheral: CBPeripheral

    static func == (lhs: DiscoveredPiano, rhs: DiscoveredPiano) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.rssi == rhs.rssi
    }
}

/// Native CoreBluetooth BLE MIDI 1.0 + CoreMIDI manager for The ONE Piano COLOR
/// and any standard BLE / USB MIDI smart keyboard. Works identically on iOS and macOS.
@MainActor
final class BLEMIDIManager: NSObject, ObservableObject {
    static let midiServiceUUID = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    static let midiCharacteristicUUID = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")
    static let theOneVendorServiceUUID = CBUUID(string: "02F00000-0000-0000-0000-00000000FE00")

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var discoveredPianos: [DiscoveredPiano] = []
    @Published var connectedPeripheralName: String? = nil
    @Published var isConnected: Bool = false
    @Published var statusMessage: String = "Ready to scan for The ONE Piano COLOR"
    @Published var activePressedNotes: Set<Int> = []
    @Published var litGuideNotes: Set<Int> = []
    @Published var coreMIDISources: [String] = []

    @Published var keyLightProtocol: KeyLightProtocol {
        didSet {
            UserDefaults.standard.set(keyLightProtocol.rawValue, forKey: "PianoHero.KeyLightProtocol")
            resetAllKeyLights()
        }
    }

    @Published var ledKeyOffset: Int {
        didSet {
            let clamped = max(-24, min(24, ledKeyOffset))
            if clamped != ledKeyOffset { ledKeyOffset = clamped; return }
            UserDefaults.standard.set(ledKeyOffset, forKey: "PianoHero.LEDKeyOffset")
            // Turn off the previously lit raw bytes, then re-light the current targets with the new offset.
            resetAllKeyLights(relightCurrent: true)
        }
    }

    /// Byte sent for Middle C (MIDI 60) with the current offset.
    var sentByteForMiddleC: Int {
        max(0, min(127, 60 + ledKeyOffset))
    }

    /// Protocol label for banners. The ONE offset is shown only when it is not 0.
    var keyLightProtocolLabel: String {
        guard keyLightProtocol == .theOne else { return keyLightProtocol.displayName }
        if ledKeyOffset == 0 { return "The ONE (Poly Aftertouch Ch 3)" }
        let signed = ledKeyOffset > 0 ? "+\(ledKeyOffset)" : "\(ledKeyOffset)"
        return "The ONE (Poly Aftertouch Ch 3, \(signed))"
    }

    var onNoteOn: ((Int, Int) -> Void)?
    var onNoteOff: ((Int) -> Void)?

    // MARK: Tone (voice) control hooks — used by PianoToneManager
    /// Called with a complete The ONE SysEx body (bytes after F0, excluding F7), reassembled across BLE packets.
    var onToneSysEx: (([UInt8]) -> Void)?
    /// Called after the session-start (hello) SysEx has been queued on a new connection.
    var onToneSessionReady: (() -> Void)?
    /// Called when the piano disconnects.
    var onToneDisconnected: (() -> Void)?
    private var toneSessionStarted = false
    /// Reassembly buffer for an incoming SysEx that spans several BLE MIDI notifications.
    private var incomingSysEx: [UInt8]? = nil

    private var centralManager: CBCentralManager?
    private var connectedPeripheral: CBPeripheral?
    private var midiCharacteristic: CBCharacteristic?
    private var lastConnectedUUIDString: String? {
        get { UserDefaults.standard.string(forKey: "PianoHero.LastPianoUUID") }
        set { UserDefaults.standard.set(newValue, forKey: "PianoHero.LastPianoUUID") }
    }

    // Track currently lit MIDI messages so we send clean diff-only LED updates
    private var activeLitMessages: [Int: (status: UInt8, data1: UInt8)] = [:]
    private var isTestingLights = false
    private var lightTestGeneration = 0
    private struct PendingBLEPacket {
        let data: Data
        let isLED: Bool
    }
    private var pendingBLEPackets: [PendingBLEPacket] = []
    /// Congestion threshold: above this many queued packets, intermediate LED diffs are coalesced.
    private static let bleCongestionThreshold = 12
    /// Minimum spacing between LED diff transmissions while congested (~25 Hz).
    private static let ledThrottleInterval: Double = 0.04
    private var lastLEDSendTime: Double = 0
    /// Latest desired guide lights while LED updates are deferred (coalesced to the newest state).
    private var deferredLEDNotes: [(pitch: Int, hand: PianoHand)]? = nil
    private var ledFlushScheduled = false
    private var lastGuideNotes: [(pitch: Int, hand: PianoHand)] = []
    private var calibrationHoldPitch: Int? = nil

    /// Latest live manager, used by app lifecycle hooks to turn LEDs off.
    static weak var active: BLEMIDIManager?

    // Secondary CoreMIDI support (USB / Audio MIDI Setup)
    private var midiClient: MIDIClientRef = 0
    private var midiInputPort: MIDIPortRef = 0
    private var midiOutputPort: MIDIPortRef = 0

    override init() {
        let saved = UserDefaults.standard.string(forKey: "PianoHero.KeyLightProtocol")
        self.keyLightProtocol = saved.flatMap(KeyLightProtocol.init(rawValue:)) ?? .theOne
        // Default to -21 semitones (88-key A0=21 indexing) verified for The ONE Piano COLOR.
        let savedOffset = (UserDefaults.standard.object(forKey: "PianoHero.LEDKeyOffset") as? Int) ?? -21
        self.ledKeyOffset = max(-24, min(24, savedOffset))
        super.init()
        Self.active = self
        setupCoreMIDI()
        // Initialize CoreBluetooth central manager
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - BLE Scanning & Connection

    func startScanning() {
        guard let cm = centralManager else { return }
        guard cm.state == .poweredOn else {
            statusMessage = "Turn on Bluetooth to find your piano"
            return
        }
        discoveredPianos.removeAll()
        isScanning = true
        statusMessage = "Scanning for The ONE Piano COLOR & BLE MIDI..."
        cm.scanForPeripherals(
            withServices: [Self.midiServiceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        // Also check already-connected BLE MIDI peripherals
        let alreadyConnected = cm.retrieveConnectedPeripherals(withServices: [Self.midiServiceUUID])
        for p in alreadyConnected {
            addOrUpdatePeripheral(p, rssi: -45)
        }
    }

    func stopScanning() {
        centralManager?.stopScan()
        isScanning = false
    }

    func connect(to piano: DiscoveredPiano) {
        stopScanning()
        statusMessage = "Connecting to \(piano.name)..."
        connectedPeripheral = piano.peripheral
        connectedPeripheral?.delegate = self
        centralManager?.connect(piano.peripheral, options: nil)
    }

    func disconnect() {
        resetAllKeyLights()
        let peripheral = connectedPeripheral
        connectedPeripheralName = nil
        statusMessage = "Disconnected"
        isConnected = false
        // Keep the link alive briefly so the LED-off sweep actually leaves the device.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            if let peripheral {
                self.centralManager?.cancelPeripheralConnection(peripheral)
            }
            if self.connectedPeripheral === peripheral {
                self.connectedPeripheral = nil
                self.midiCharacteristic = nil
            }
            self.endToneSession()
            self.pendingBLEPackets.removeAll()
            self.deferredLEDNotes = nil
        }
    }

    private func addOrUpdatePeripheral(_ peripheral: CBPeripheral, rssi: Int) {
        let rawName = peripheral.name ?? "BLE MIDI Keyboard"
        let isTheOne = rawName.localizedCaseInsensitiveContains("the one") || rawName.localizedCaseInsensitiveContains("piano color")
        let entry = DiscoveredPiano(
            id: peripheral.identifier,
            name: rawName,
            rssi: rssi == 127 ? -60 : rssi,
            isTheOne: isTheOne,
            peripheral: peripheral
        )
        if let idx = discoveredPianos.firstIndex(where: { $0.id == entry.id }) {
            discoveredPianos[idx] = entry
        } else {
            discoveredPianos.append(entry)
        }
        // Prioritize The ONE Piano COLOR at the top, then strongest RSSI
        discoveredPianos.sort { a, b in
            if a.isTheOne != b.isTheOne { return a.isTheOne }
            return a.rssi > b.rssi
        }
    }

    // MARK: - BLE MIDI 1.0 Packet Encoding & Sending

    /// Encodes one or more raw 3-byte MIDI messages into a spec-compliant BLE MIDI 1.0 packet.
    static func encodeBLEMIDIPacket(messages: [[UInt8]]) -> Data {
        let ms = Int(Date().timeIntervalSince1970 * 1000.0) & 0x1FFF
        let header: UInt8 = 0x80 | UInt8((ms >> 7) & 0x3F)
        let timestamp: UInt8 = 0x80 | UInt8(ms & 0x7F)
        var bytes: [UInt8] = [header]
        for msg in messages where !msg.isEmpty {
            bytes.append(timestamp)
            bytes.append(contentsOf: msg)
        }
        return Data(bytes)
    }

    /// Sends All Notes Off (plus explicit Note Offs for tracked pitches) to the connected piano's sound engine.
    func sendPianoAllNotesOff(pitches: [Int] = []) {
        guard isConnected else { return }
        var msgs: [[UInt8]] = pitches.map { [0x80, UInt8(max(0, min(127, $0))), 0x00] }
        msgs.append([0xB0, 0x7B, 0x00]) // CC 123: All Notes Off on Channel 1
        sendRawMIDI(messages: msgs)
    }

    /// Sends one The ONE SysEx command. `body` is everything between the
    /// `F0 00 20 2B 69` header and `F7`. Framed exactly as open-one-piano does:
    /// `80 80 F0 00 20 2B 69 <body...> F7`.
    func sendToneSysEx(body: [UInt8]) {
        sendRawMIDI(messages: [[0xF0, 0x00, 0x20, 0x2B, 0x69] + body + [0xF7]])
    }

    /// Single-packet All-LEDs-Off: SysEx `16 02 00`.
    static let theOneAllLightsOffSysEx: [UInt8] = [0xF0, 0x00, 0x20, 0x2B, 0x69, 0x16, 0x02, 0x00, 0xF7]

    /// Starts the tone-control session right after subscribing to the BLE MIDI characteristic:
    /// hello `00 00 55` (the keyboard ignores tone commands until it has seen this), then `1D 01`
    /// to read back the active tone settings.
    private func beginToneSession() {
        guard !toneSessionStarted else { return }
        toneSessionStarted = true
        incomingSysEx = nil
        // Give the notification subscription a moment to be active so the keyboard's replies aren't missed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.toneSessionStarted, self.midiCharacteristic != nil else { return }
            self.sendToneSysEx(body: [0x00, 0x00, 0x55])
            self.sendToneSysEx(body: [0x1D, 0x01])
            self.onToneSessionReady?()
        }
    }

    private func endToneSession() {
        let wasStarted = toneSessionStarted
        toneSessionStarted = false
        incomingSysEx = nil
        if wasStarted { onToneDisconnected?() }
    }

    func sendRawMIDI(messages: [[UInt8]], isLED: Bool = false) {
        guard !messages.isEmpty else { return }

        // 1. Send over BLE MIDI while the peripheral is connected, split to the negotiated write length.
        if let peripheral = connectedPeripheral, let char = midiCharacteristic, peripheral.state == .connected {
            let writeType: CBCharacteristicWriteType = char.properties.contains(.writeWithoutResponse)
                ? .withoutResponse : .withResponse
            let maxLen = max(20, peripheral.maximumWriteValueLength(for: writeType))
            let encoded = Self.encodeBLEMIDIPackets(messages: messages, maxPacketBytes: maxLen).map { PendingBLEPacket(data: $0, isLED: isLED) }
            if isLED {
                pendingBLEPackets.append(contentsOf: encoded)
            } else {
                // Note On/Off audio packets are prioritized ahead of any queued LED-only packets.
                if let firstLED = pendingBLEPackets.firstIndex(where: { $0.isLED }) {
                    pendingBLEPackets.insert(contentsOf: encoded, at: firstLED)
                } else {
                    pendingBLEPackets.append(contentsOf: encoded)
                }
            }
            flushBLEPackets()
        }

        // 2. Also send to CoreMIDI destinations (USB / Audio MIDI Setup) if present
        sendCoreMIDI(messages: messages)
    }

    /// Splits MIDI messages into BLE MIDI 1.0 packets that fit maxPacketBytes.
    static func encodeBLEMIDIPackets(messages: [[UInt8]], maxPacketBytes: Int) -> [Data] {
        let ms = Int(Date().timeIntervalSince1970 * 1000.0) & 0x1FFF
        let header: UInt8 = 0x80 | UInt8((ms >> 7) & 0x3F)
        let timestamp: UInt8 = 0x80 | UInt8(ms & 0x7F)
        let limit = max(6, maxPacketBytes)
        var packets: [Data] = []
        var current: [UInt8] = [header]
        for msg in messages where !msg.isEmpty {
            let addition = 1 + msg.count
            if current.count > 1 && current.count + addition > limit {
                packets.append(Data(current))
                current = [header]
            }
            current.append(timestamp)
            current.append(contentsOf: msg)
        }
        if current.count > 1 {
            packets.append(Data(current))
        }
        return packets
    }

    private func flushBLEPackets() {
        guard let peripheral = connectedPeripheral, let char = midiCharacteristic, peripheral.state == .connected else {
            pendingBLEPackets.removeAll()
            return
        }
        let writeType: CBCharacteristicWriteType = char.properties.contains(.writeWithoutResponse)
            ? .withoutResponse : .withResponse
        while !pendingBLEPackets.isEmpty {
            if writeType == .withoutResponse && !peripheral.canSendWriteWithoutResponse {
                break
            }
            let packet = pendingBLEPackets.removeFirst()
            peripheral.writeValue(packet.data, for: char, type: writeType)
        }
        // Queue drained enough: push out the newest coalesced LED state, if one was deferred.
        if deferredLEDNotes != nil && pendingBLEPackets.count <= Self.bleCongestionThreshold {
            scheduleDeferredLEDFlush()
        }
    }

    private func scheduleDeferredLEDFlush() {
        guard !ledFlushScheduled else { return }
        ledFlushScheduled = true
        let elapsed = Date().timeIntervalSinceReferenceDate - lastLEDSendTime
        let delay = max(0.005, Self.ledThrottleInterval - elapsed)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.ledFlushScheduled = false
            self.flushDeferredLEDUpdate()
        }
    }

    /// Sends the newest deferred LED state (diffed against what was actually last transmitted).
    private func flushDeferredLEDUpdate() {
        guard let notes = deferredLEDNotes else { return }
        if pendingBLEPackets.count > Self.bleCongestionThreshold {
            return // still congested; peripheralIsReady / next update will retry
        }
        deferredLEDNotes = nil
        applyKeyLightDiff(notes: notes)
    }

    // MARK: - Smart Piano Key Lights Controller

    private func buildLightOnMessage(pitch: Int, hand: PianoHand, velocity: Int = 100) -> (status: UInt8, data1: UInt8, data2: UInt8)? {
        let adjusted = pitch + ledKeyOffset
        guard adjusted >= 0 && adjusted <= 127 else { return nil }
        let vel = UInt8(max(1, min(127, velocity)))
        switch keyLightProtocol {
        case .off:
            return nil
        case .theOne:
            // The ONE Piano COLOR: Polyphonic Aftertouch on Channel 3 (0xA2), exact MIDI pitch (+ configurable offset, default 0)
            return (0xA2, UInt8(adjusted), vel)
        case .noteOnCh1:
            return (0x90, UInt8(adjusted), vel)
        case .noteOnCh16:
            return (0x9F, UInt8(adjusted), vel)
        case .velocity1Guide:
            return (0x90, UInt8(adjusted), 1)
        case .splitHandsCh12:
            let ch: UInt8 = hand == .left ? 0x91 : 0x90
            return (ch, UInt8(adjusted), vel)
        case .channel4:
            let ch: UInt8 = hand == .left ? 0x92 : 0x93
            return (ch, UInt8(adjusted), vel)
        }
    }

    private func buildLightOffMessage(status: UInt8, data1: UInt8) -> [UInt8] {
        let typeNibble = status & 0xF0
        let chNibble = status & 0x0F
        if typeNibble == 0xA0 {
            return [status, data1, 0]
        } else {
            return [0x80 | chNibble, data1, 0]
        }
    }

    func updateKeyLights(notes: [(pitch: Int, hand: PianoHand)]) {
        guard !isTestingLights else { return }
        if calibrationHoldPitch != nil && notes.isEmpty {
            // Keep the held Middle C calibration light while no song notes are requesting LEDs.
            return
        }
        if !notes.isEmpty {
            calibrationHoldPitch = nil
        }
        lastGuideNotes = notes
        let desiredSet = Set(notes.map(\.pitch))
        if litGuideNotes != desiredSet {
            litGuideNotes = desiredSet
        }
        guard keyLightProtocol != .off else {
            if !activeLitMessages.isEmpty { clearAllKeyLights() }
            return
        }

        // Under BLE congestion (dense Listen passages), coalesce intermediate LED states:
        // keep only the newest desired set and transmit it once the queue drains / throttle allows.
        // Note On/Off audio is never deferred.
        if deferredLEDNotes != nil || pendingBLEPackets.count > Self.bleCongestionThreshold {
            let now = Date().timeIntervalSinceReferenceDate
            if pendingBLEPackets.count > Self.bleCongestionThreshold || now - lastLEDSendTime < Self.ledThrottleInterval {
                deferredLEDNotes = notes
                scheduleDeferredLEDFlush()
                return
            }
            deferredLEDNotes = nil
        }
        applyKeyLightDiff(notes: notes)
    }

    private func applyKeyLightDiff(notes: [(pitch: Int, hand: PianoHand)]) {
        guard keyLightProtocol != .off else { return }
        let desiredSet = Set(notes.map(\.pitch))
        var outgoing: [[UInt8]] = []

        // Turn off keys no longer in desired set
        for (pitch, prev) in activeLitMessages where !desiredSet.contains(pitch) {
            outgoing.append(buildLightOffMessage(status: prev.status, data1: prev.data1))
            activeLitMessages.removeValue(forKey: pitch)
        }

        // Turn on newly required keys
        for item in notes where activeLitMessages[item.pitch] == nil {
            if let msg = buildLightOnMessage(pitch: item.pitch, hand: item.hand) {
                outgoing.append([msg.status, msg.data1, msg.data2])
                activeLitMessages[item.pitch] = (msg.status, msg.data1)
            }
        }

        if !outgoing.isEmpty {
            lastLEDSendTime = Date().timeIntervalSinceReferenceDate
            sendRawMIDI(messages: outgoing, isLED: true)
        }
    }

    func clearAllKeyLights() {
        deferredLEDNotes = nil
        litGuideNotes.removeAll()
        guard !activeLitMessages.isEmpty else { return }
        var outgoing: [[UInt8]] = []
        if keyLightProtocol == .theOne {
            outgoing.append(Self.theOneAllLightsOffSysEx)
        }
        for (_, prev) in activeLitMessages {
            outgoing.append(buildLightOffMessage(status: prev.status, data1: prev.data1))
        }
        activeLitMessages.removeAll()
        sendRawMIDI(messages: outgoing, isLED: true)
    }

    /// Full LED reset: turns off every tracked guide light, then sweeps LED-off
    /// across all 61 keys (MIDI 36...96, shifted by the active LED offset) so no
    /// stale light can stay stuck on The ONE Piano COLOR.
    func resetAllKeyLights(relightCurrent: Bool = false) {
        deferredLEDNotes = nil
        let restoreGuides = lastGuideNotes
        let restoreCalibration = calibrationHoldPitch
        lightTestGeneration += 1
        isTestingLights = false
        litGuideNotes.removeAll()
        if !relightCurrent {
            lastGuideNotes = []
            calibrationHoldPitch = nil
        }

        var outgoing: [[UInt8]] = []
        if keyLightProtocol == .theOne {
            // Instant all-off before the per-key sweep.
            outgoing.append(Self.theOneAllLightsOffSysEx)
        }
        var seen = Set<String>()
        func appendOff(_ msg: [UInt8]) {
            let key = msg.map { String($0) }.joined(separator: ",")
            if seen.insert(key).inserted {
                outgoing.append(msg)
            }
        }

        for (_, prev) in activeLitMessages {
            appendOff(buildLightOffMessage(status: prev.status, data1: prev.data1))
        }
        activeLitMessages.removeAll()

        for msg in sweepOffMessages() {
            appendOff(msg)
        }
        sendRawMIDI(messages: outgoing, isLED: true)

        if relightCurrent {
            if let held = restoreCalibration {
                lightCalibrationPitch(held)
            } else if !restoreGuides.isEmpty {
                lastGuideNotes = []
                updateKeyLights(notes: restoreGuides)
            }
        }
    }

    private func sweepOffMessages() -> [[UInt8]] {
        var statuses: [UInt8] = []
        switch keyLightProtocol {
        case .theOne:
            statuses = [0xA2]
        case .noteOnCh1, .velocity1Guide:
            statuses = [0x80, 0xA2]
        case .noteOnCh16:
            statuses = [0x8F, 0xA2]
        case .splitHandsCh12:
            statuses = [0x80, 0x81, 0xA2]
        case .channel4:
            statuses = [0x82, 0x83, 0xA2]
        case .off:
            statuses = [0xA2, 0x80]
        }

        // Sweep the full MIDI range so a shifted LED (old offset, or a stale key) cannot stay stuck.
        var messages: [[UInt8]] = []
        for raw in 0...127 {
            for status in statuses {
                messages.append(buildLightOffMessage(status: status, data1: UInt8(raw)))
            }
        }
        return messages
    }

    /// Sweeps C4–C5 (C4, D4, E4, F4, G4, A4, B4, C5) so the user can verify LEDs immediately on The ONE Piano COLOR.
    func testKeyLightsSweep() {
        guard !isTestingLights else { return }
        isTestingLights = true
        lightTestGeneration += 1
        let generation = lightTestGeneration
        let sweepNotes = [60, 62, 64, 65, 67, 69, 71, 72]
        Task { @MainActor in
            clearAllKeyLights()
            for pitch in sweepNotes {
                guard generation == self.lightTestGeneration else { return }
                litGuideNotes = [pitch]
                if let msg = buildLightOnMessage(pitch: pitch, hand: .right, velocity: 110) {
                    sendRawMIDI(messages: [[msg.status, msg.data1, msg.data2]])
                    PianoAudioEngine.shared.noteOn(midi: pitch, velocity: 82)
                    try? await Task.sleep(for: .milliseconds(160))
                    sendRawMIDI(messages: [buildLightOffMessage(status: msg.status, data1: msg.data1)])
                    PianoAudioEngine.shared.noteOff(midi: pitch)
                } else {
                    PianoAudioEngine.shared.noteOn(midi: pitch, velocity: 82)
                    try? await Task.sleep(for: .milliseconds(160))
                    PianoAudioEngine.shared.noteOff(midi: pitch)
                }
            }
            litGuideNotes.removeAll()
            isTestingLights = false
        }
    }

    /// Lights Middle C (C4, MIDI 60) and holds it so the offset can be nudged while watching the key.
    func testMiddleC() {
        calibrationHoldPitch = 60
        lastGuideNotes = [(pitch: 60, hand: .right)]
        lightCalibrationPitch(60)
        PianoAudioEngine.shared.noteOn(midi: 60, velocity: 90)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            PianoAudioEngine.shared.noteOff(midi: 60)
        }
    }

    private func lightCalibrationPitch(_ pitch: Int) {
        calibrationHoldPitch = pitch
        litGuideNotes = [pitch]
        guard let msg = buildLightOnMessage(pitch: pitch, hand: .right, velocity: 120) else { return }
        activeLitMessages[pitch] = (msg.status, msg.data1)
        sendRawMIDI(messages: [[msg.status, msg.data1, msg.data2]])
    }

    func nudgeLEDKeyOffset(_ delta: Int) {
        ledKeyOffset = max(-24, min(24, ledKeyOffset + delta))
    }

    // MARK: - BLE MIDI 1.0 Packet Decoding

    func parseBLEMIDIPacket(_ data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count >= 2 else { return }
        // Continuation of a SysEx begun in an earlier notification (no F0 at the start).
        if incomingSysEx != nil {
            let next = collectSysExBytes(bytes, from: 1)
            // If the SysEx ended mid-packet and more messages follow, parse the rest normally.
            guard incomingSysEx == nil, next < bytes.count else { return }
            parseBLEMIDIPacket(Data([bytes[0]] + Array(bytes[next...])))
            return
        }
        guard bytes.count >= 3 else { return }
        // Byte 0 is BLE MIDI header (0x80 | high 6 bits of timestamp)
        var i = 1
        var runningStatus: UInt8 = 0

        while i < bytes.count {
            // Skip timestamp byte(s) (bit 7 set)
            if (bytes[i] & 0x80) != 0 {
                // Timestamp byte
                i += 1
                if i >= bytes.count { break }
            }

            // Status byte vs running status
            var status = runningStatus
            if (bytes[i] & 0x80) != 0 {
                status = bytes[i]
                // System realtime (0xF8..0xFF) are 1 byte and don't affect running status
                if status >= 0xF8 {
                    i += 1
                    continue
                }
                if status == 0xF0 {
                    // SysEx: collect until 0xF7 (possibly in a later notification)
                    i += 1
                    incomingSysEx = []
                    i = collectSysExBytes(bytes, from: i)
                    continue
                }
                runningStatus = status
                i += 1
            }

            let command = status & 0xF0
            switch command {
            case 0x80, 0x90, 0xA0, 0xB0, 0xE0:
                guard i + 1 < bytes.count else { i = bytes.count; break }
                let d1 = bytes[i]
                let d2 = bytes[i + 1]
                i += 2
                handleMIDIEvent(command: command, data1: d1, data2: d2)
            case 0xC0, 0xD0:
                guard i < bytes.count else { i = bytes.count; break }
                i += 1
            default:
                i += 1
            }
        }
    }

    /// Appends SysEx payload bytes starting at `start`. Returns the index to resume normal parsing at.
    /// Data bytes (< 0x80) are payload; 0xF7 ends the message; a timestamp byte may precede 0xF7.
    private func collectSysExBytes(_ bytes: [UInt8], from start: Int) -> Int {
        var i = start
        while i < bytes.count {
            let b = bytes[i]
            if b < 0x80 {
                incomingSysEx?.append(b)
                i += 1
            } else if b == 0xF7 {
                finishSysEx()
                return i + 1
            } else if b >= 0xF8 {
                i += 1 // real-time inside SysEx
            } else {
                // Timestamp byte
                if i + 1 < bytes.count && bytes[i + 1] == 0xF7 {
                    finishSysEx()
                    return i + 2
                }
                if i + 1 >= bytes.count {
                    return i + 1 // trailing timestamp; F7 arrives in the next packet
                }
                // Timestamp followed by a new status cancels the SysEx.
                if bytes[i + 1] != 0xF7 && (bytes[i + 1] & 0x80) != 0 && bytes[i + 1] < 0xF8 {
                    incomingSysEx = nil
                    return i
                }
                i += 1
            }
        }
        return i // still open: continued in the next notification
    }

    private func consumeSysExContinuation(_ bytes: [UInt8]) {
        _ = collectSysExBytes(bytes, from: 1)
    }

    private func finishSysEx() {
        let body = incomingSysEx ?? []
        incomingSysEx = nil
        if body.count >= 4, Array(body.prefix(4)) == [0x00, 0x20, 0x2B, 0x69] {
            onToneSysEx?(body)
        }
    }

    private func handleMIDIEvent(command: UInt8, data1: UInt8, data2: UInt8) {
        let note = Int(data1)
        let vel = Int(data2)
        if command == 0x90 && vel > 0 {
            activePressedNotes.insert(note)
            onNoteOn?(note, vel)
        } else if command == 0x80 || (command == 0x90 && vel == 0) {
            activePressedNotes.remove(note)
            onNoteOff?(note)
        }
    }

    // MARK: - Secondary CoreMIDI Support (USB / Audio MIDI Setup)

    private func setupCoreMIDI() {
        MIDIClientCreateWithBlock("PianoHero.CoreMIDI" as CFString, &midiClient) { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.refreshCoreMIDISources()
            }
        }
        MIDIInputPortCreateWithProtocol(
            midiClient,
            "PianoHero.Input" as CFString,
            ._1_0,
            &midiInputPort
        ) { @Sendable [weak self] eventList, _ in
            let packets = eventList.pointee
            var packet = packets.packet
            for _ in 0..<packets.numPackets {
                let word = packet.words.0
                let status = UInt8((word >> 16) & 0xFF)
                let d1 = UInt8((word >> 8) & 0xFF)
                let d2 = UInt8(word & 0xFF)
                let cmd = status & 0xF0
                if cmd == 0x90 || cmd == 0x80 {
                    Task { @MainActor in
                        self?.handleMIDIEvent(command: cmd, data1: d1, data2: d2)
                    }
                }
                packet = MIDIEventPacketNext(&packet).pointee
            }
        }
        MIDIOutputPortCreate(midiClient, "PianoHero.Output" as CFString, &midiOutputPort)
        refreshCoreMIDISources()
    }

    func refreshCoreMIDISources() {
        let count = MIDIGetNumberOfSources()
        var names: [String] = []
        for i in 0..<count {
            let src = MIDIGetSource(i)
            MIDIPortConnectSource(midiInputPort, src, nil)
            var name: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &name) == noErr,
               let cfStr = name?.takeRetainedValue() {
                names.append(cfStr as String)
            }
        }
        coreMIDISources = names
    }

    private func sendCoreMIDI(messages: [[UInt8]]) {
        guard midiOutputPort != 0 else { return }
        let destCount = MIDIGetNumberOfDestinations()
        guard destCount > 0 else { return }
        for msg in messages where msg.count == 3 {
            var eventList = MIDIEventList()
            var packet = MIDIEventListInit(&eventList, ._1_0)
            let word: UInt32 = (0x2 << 28)
                | (UInt32(msg[0]) << 16)
                | (UInt32(msg[1]) << 8)
                | UInt32(msg[2])
            var words: [UInt32] = [word]
            packet = MIDIEventListAdd(&eventList, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &words)
            for i in 0..<destCount {
                let dest = MIDIGetDestination(i)
                MIDISendEventList(midiOutputPort, dest, &eventList)
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate & CBPeripheralDelegate
// Note: CBCentralManager(delegate: self, queue: nil) dispatches all delegate callbacks on the main queue.

extension BLEMIDIManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            self.bluetoothState = central.state
            switch central.state {
            case .poweredOn:
                self.statusMessage = "Bluetooth ready — scanning..."
                self.startScanning()
            case .poweredOff:
                self.statusMessage = "Bluetooth is turned off"
                self.isScanning = false
            case .unauthorized:
                self.statusMessage = "Bluetooth permission needed in System Settings"
            default:
                self.statusMessage = "Bluetooth unavailable"
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        MainActor.assumeIsolated {
            self.addOrUpdatePeripheral(peripheral, rssi: RSSI.intValue)
            if !self.isConnected {
                let isLast = peripheral.identifier.uuidString == self.lastConnectedUUIDString
                let isTheOne = (peripheral.name ?? "").localizedCaseInsensitiveContains("the one")
                if isLast || isTheOne {
                    if let match = self.discoveredPianos.first(where: { $0.id == peripheral.identifier }) {
                        self.connect(to: match)
                    }
                }
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            self.connectedPeripheral = peripheral
            self.connectedPeripheralName = peripheral.name ?? "BLE MIDI Piano"
            self.lastConnectedUUIDString = peripheral.identifier.uuidString
            self.statusMessage = "Discovering MIDI services on \(self.connectedPeripheralName ?? "Piano")..."
            peripheral.delegate = self
            peripheral.discoverServices([Self.midiServiceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            self.isConnected = false
            self.statusMessage = "Connection failed: \(error?.localizedDescription ?? "Unknown error")"
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            self.isConnected = false
            self.midiCharacteristic = nil
            self.activeLitMessages.removeAll()
            self.litGuideNotes.removeAll()
            self.endToneSession()
            self.statusMessage = "Disconnected — scanning to reconnect..."
            self.startScanning()
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard error == nil, let services = peripheral.services else { return }
            for service in services where service.uuid == Self.midiServiceUUID {
                peripheral.discoverCharacteristics([Self.midiCharacteristicUUID], for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            guard error == nil, let chars = service.characteristics else { return }
            for ch in chars where ch.uuid == Self.midiCharacteristicUUID {
                self.midiCharacteristic = ch
                peripheral.setNotifyValue(true, for: ch)
                self.isConnected = true
                self.beginToneSession()
                self.statusMessage = "Connected to \(peripheral.name ?? "BLE MIDI Piano")"
            }
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            self.flushBLEPackets()
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            guard error == nil, let data = characteristic.value else { return }
            self.parseBLEMIDIPacket(data)
        }
    }
}
