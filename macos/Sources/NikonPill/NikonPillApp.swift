import AppKit
import SwiftUI

@main
struct NikonPillApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Nikon Pill") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 820, minHeight: 540)
        }
        .defaultSize(width: 960, height: 640)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button("检查更新…") {
                    state.checkForAppUpdate(silent: false)
                }
            }
        }
    }
}
