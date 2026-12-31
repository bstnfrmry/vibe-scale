import SwiftUI

@main
struct VibeScaleApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase
    @State private var away = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !store.loaded { Aurora() } else if store.weighing { CameraView().transition(.opacity) } else { MainView().transition(.opacity) }
            }
            .animation(.smooth(duration: 0.3), value: store.weighing)
            .environmentObject(store).preferredColorScheme(.dark).tint(.vibe).fontDesign(.rounded)
            .onChange(of: phase, initial: true) {
                // Not after a glance at the notifications, only when it comes back from elsewhere.
                if phase == .background { away = true }
                if phase == .active, away { away = false; Task { await store.opened() } }
            }
        }
    }
}
