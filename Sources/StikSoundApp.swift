import SwiftUI

@main
struct StikSoundApp: App {
    @StateObject private var libraryStore = LibraryStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(libraryStore)
                .preferredColorScheme(.dark)
        }
    }
}
