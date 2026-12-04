import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0
    @State private var importedLibraryAsset: LibraryItem?

    var body: some View {
        TabView(selection: $selectedTab) {
            StudioView(importedLibraryAsset: $importedLibraryAsset)
                .tabItem {
                    Label("Crear", systemImage: "sparkles.rectangle.stack")
                }
                .tag(0)

            LibraryView { item in
                importedLibraryAsset = item
                selectedTab = 0
            }
            .tabItem {
                Label("Biblioteca", systemImage: "folder.fill")
            }
            .tag(1)
        }
        .tint(Color(red: 0.56, green: 0.38, blue: 1.0))
    }
}
