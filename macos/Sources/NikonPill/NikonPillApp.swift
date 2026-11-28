import AppKit
import SwiftUI

@main
struct NikonPillApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Nikon Pill — Nikon Z8 固件补丁构建器") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 780, minHeight: 620)
        }
        .defaultSize(width: 940, height: 860)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
