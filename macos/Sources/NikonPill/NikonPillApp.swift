import AppKit
import SwiftUI

@main
struct NikonPillApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Nikon Pill") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 900, minHeight: 620)
        }
        .defaultSize(width: 1060, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
