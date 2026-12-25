import SwiftUI

@main
struct KeylexApp: App {
    @StateObject private var store = KeylexStore()
    @StateObject private var pronunciation = PronunciationService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(pronunciation)
                .preferredColorScheme(store.preferences.appearance.colorScheme)
                .tint(KeylexTheme.accent)
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .inactive || newPhase == .background {
                store.flushAll()
            }
        }
    }
}
