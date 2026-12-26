import SwiftUI

struct BluetoothSheetView: View {
    @ObservedObject var bleManager: BLEMIDIManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Title
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Bluetooth Smart Piano")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(bleManager.statusMessage)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }

            // Connected Banner or Scan Button
            HStack(spacing: 10) {
                Button {
                    bleManager.isScanning ? bleManager.stopScanning() : bleManager.startScanning()
                } label: {
                    Label(bleManager.isScanning ? "Stop Scan" : "Scan for Pianos", systemImage: bleManager.isScanning ? "stop.circle.fill" : "magnifyingglass")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .buttonStyle(.borderedProminent)

                if bleManager.isConnected {
                    Button("Disconnect", role: .destructive) {
                        bleManager.disconnect()
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                Button {
                    bleManager.testKeyLightsSweep()
                } label: {
                    Label("Test Key Lights (C4–C5)", systemImage: "lightbulb.max.fill")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .buttonStyle(.bordered)
            }

            // Discovered BLE MIDI Peripherals
            VStack(alignment: .leading, spacing: 8) {
                Text("DISCOVERED BLE MIDI PIANOS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(.white.opacity(0.58))

                if bleManager.discoveredPianos.isEmpty {
                    HStack {
                        if bleManager.isScanning {
                            ProgressView().controlSize(.small)
                        }
                        Text(bleManager.isScanning ? "Listening for The ONE Piano COLOR (BLE MIDI 03B80E5A)..." : "Tap Scan to search for nearby Bluetooth MIDI keyboards.")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                } else {
                    ForEach(bleManager.discoveredPianos) { piano in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(piano.name)
                                        .font(.system(size: 14, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                    if piano.isTheOne {
                                        Text("THE ONE")
                                            .font(.system(size: 9, weight: .black, design: .rounded))
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.cyan, in: Capsule())
                                    }
                                }
                                Text("Signal: \(piano.rssi) dBm")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.58))
                            }
                            Spacer()
                            if bleManager.isConnected && bleManager.connectedPeripheralName == piano.name {
                                Text("Connected")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.green)
                            } else {
                                Button("Connect") { bleManager.connect(to: piano) }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }

            // Key Lights Protocol Picker
            VStack(alignment: .leading, spacing: 8) {
                Text("KEY LIGHTS PROTOCOL")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(.white.opacity(0.58))

                Picker("Protocol", selection: $bleManager.keyLightProtocol) {
                    ForEach(KeyLightProtocol.allCases) { proto in
                        Text(proto.displayName).tag(proto)
                    }
                }
                .pickerStyle(.menu)

                Text(bleManager.keyLightProtocol.shortDescription)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                // LED Key Offset Calibration (-24 to +24 semitones)
                VStack(alignment: .leading, spacing: 8) {
                    Text("LED Key Offset: \(bleManager.ledKeyOffset >= 0 ? "+\(bleManager.ledKeyOffset)" : "\(bleManager.ledKeyOffset)") semitones")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("When app targets C4 (60) → sends byte \(bleManager.sentByteForMiddleC)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.cyan)
                    HStack(spacing: 8) {
                        Button {
                            bleManager.nudgeLEDKeyOffset(-1)
                        } label: {
                            Text("−")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .frame(width: 36, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bleManager.ledKeyOffset <= -24)

                        Button {
                            bleManager.nudgeLEDKeyOffset(1)
                        } label: {
                            Text("+")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .frame(width: 36, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bleManager.ledKeyOffset >= 24)

                        Button {
                            bleManager.ledKeyOffset = 0
                        } label: {
                            Text("0")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .frame(width: 32, height: 28)
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            bleManager.testMiddleC()
                        } label: {
                            Label("Light C4 (Middle C)", systemImage: "target")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Stepper("Offset −24…+24", value: $bleManager.ledKeyOffset, in: -24...24)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                }
                .padding(.top, 4)

            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

            if !bleManager.coreMIDISources.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("COREMIDI USB / SYSTEM SOURCES")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.58))
                    Text(bleManager.coreMIDISources.joined(separator: ", "))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .padding(22)
        .frame(minWidth: 460, minHeight: 420)
        .background(Color(red: 0.06, green: 0.05, blue: 0.12))
    }
}

struct SettingsSheetView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var bleManager: BLEMIDIManager
    @ObservedObject var career: CareerManager
    var onOpenCredits: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("PianoHero Settings")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }

            // Key Lights Section
            VStack(alignment: .leading, spacing: 10) {
                Text("KEY LIGHTS PROTOCOL (THE ONE PIANO COLOR)")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(.cyan)

                Picker("Key Lights Protocol", selection: $bleManager.keyLightProtocol) {
                    ForEach(KeyLightProtocol.allCases) { proto in
                        Text(proto.displayName).tag(proto)
                    }
                }
                .pickerStyle(.menu)

                Text(bleManager.keyLightProtocol.shortDescription)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
                // LED Key Offset Calibration (-24 to +24 semitones)
                VStack(alignment: .leading, spacing: 8) {
                    Text("LED Key Offset: \(bleManager.ledKeyOffset >= 0 ? "+\(bleManager.ledKeyOffset)" : "\(bleManager.ledKeyOffset)") semitones")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("When app targets C4 (60) → sends byte \(bleManager.sentByteForMiddleC)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.cyan)
                    HStack(spacing: 8) {
                        Button {
                            bleManager.nudgeLEDKeyOffset(-1)
                        } label: {
                            Text("−")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .frame(width: 36, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bleManager.ledKeyOffset <= -24)

                        Button {
                            bleManager.nudgeLEDKeyOffset(1)
                        } label: {
                            Text("+")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .frame(width: 36, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bleManager.ledKeyOffset >= 24)

                        Button {
                            bleManager.ledKeyOffset = 0
                        } label: {
                            Text("0")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .frame(width: 32, height: 28)
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            bleManager.testMiddleC()
                        } label: {
                            Label("Light C4 (Middle C)", systemImage: "target")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Stepper("Offset −24…+24", value: $bleManager.ledKeyOffset, in: -24...24)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                }
                .padding(.top, 4)


                Button {
                    bleManager.testKeyLightsSweep()
                } label: {
                    Label("Test Key Lights (Sweep C4–C5)", systemImage: "lightbulb.max.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            // Audio & Gameplay Section
            VStack(alignment: .leading, spacing: 12) {
                Text("AUDIO & GAMEPLAY")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(.orange)

                Toggle("Play Backing Hand Audio (when filtering RH/LH)", isOn: $engine.playBackingNotes)
                    .foregroundStyle(.white)

                Toggle("Show Hand & Finger Guides (1=Thumb … 5=Pinky)", isOn: $engine.showFingerGuides)
                    .foregroundStyle(.white)

                Toggle("Play Mode 1-Bar Count-In (1–2–3–4)", isOn: $engine.countInEnabled)
                    .foregroundStyle(.white)

                Toggle("Career Mode: Unlock All Venues", isOn: Binding(
                    get: { career.unlockAllVenues },
                    set: { career.unlockAllVenues = $0 }
                ))
                .foregroundStyle(.white)

                HStack {
                    Text("Default Speed")
                        .foregroundStyle(.white)
                    Spacer()
                    Picker("Speed", selection: $engine.speedMultiplier) {
                        Text("50%").tag(0.5)
                        Text("75%").tag(0.75)
                        Text("100%").tag(1.0)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            // Mac Keyboard Guide
            VStack(alignment: .leading, spacing: 6) {
                Text("COMPUTER KEYBOARD CONTROLS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.6))
                Text("White keys (C4–C5): A S D F G H J K  •  Black keys: W E T Y U O P")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                Text("Lower Octave (C3–B3): Z X C V B N M  •  Spacebar: Stage Boost  •  Esc: Pause")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            // Credits & Open Source
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    onOpenCredits()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.18))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Credits, License & Tip Jar")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Created by Pedrum Golriz & Grok Bot • MIT License")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
        .padding(22)
        .frame(minWidth: 480, minHeight: 420)
        .background(Color(red: 0.06, green: 0.05, blue: 0.12))
    }
}
