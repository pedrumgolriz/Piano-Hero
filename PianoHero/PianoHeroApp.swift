import SwiftUI
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import UIKit
#endif

@main
struct PianoHeroApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(PianoHeroAppDelegate.self) private var appDelegate
    #endif

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                #if os(macOS)
                .frame(minWidth: 1080, minHeight: 680)
                #endif
                #if os(iOS)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background || phase == .inactive {
                        BLEMIDIManager.active?.resetAllKeyLights()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    BLEMIDIManager.active?.resetAllKeyLights()
                }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1400, height: 860)
        .windowStyle(.hiddenTitleBar)
        #endif
    }
}

#if os(macOS)
final class PianoHeroAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        BLEMIDIManager.active?.resetAllKeyLights()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        BLEMIDIManager.active?.resetAllKeyLights()
    }
}
#endif
