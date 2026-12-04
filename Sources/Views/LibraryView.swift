import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var libraryStore: LibraryStore
    @State private var searchText = ""
    @State private var onlyFavorites = false
    @State private var filterType: LibraryAssetType? = nil

    let onSelect: (LibraryItem) -> Void

    private var filteredItems: [LibraryItem] {
        libraryStore.items.filter { item in
            if onlyFavorites && !item.isFavorite { return false }
            if let filterType, item.type != filterType { return false }
            if !searchText.isEmpty && !item.name.localizedCaseInsensitiveContains(searchText) {
                return false
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !libraryStore.hasConsent {
                    consentView
                } else if filteredItems.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text("Tu biblioteca está vacía")
                            .font(.headline)
                        Text("Todo lo que importes en Crear se guardará localmente aquí para reutilizarlo rápido.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List {
                        Section {
                            Toggle("Autoguardar al importar", isOn: $libraryStore.autoSaveOnImport)
                            Toggle("Solo favoritos ★", isOn: $onlyFavorites)
                        }

                        Section("Elementos guardados (\(filteredItems.count))") {
                            ForEach(filteredItems) { item in
                                HStack {
                                    Image(systemName: item.type == .audio ? "waveform" : "photo")
                                        .foregroundColor(.purple)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text(item.type.rawValue)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }

                                    Spacer()

                                    Button {
                                        libraryStore.toggleFavorite(item)
                                    } label: {
                                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                                            .foregroundColor(item.isFavorite ? .yellow : .secondary)
                                    }
                                    .buttonStyle(.plain)

                                    Button("Usar") {
                                        onSelect(item)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    libraryStore.delete(filteredItems[idx])
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Biblioteca")
            .searchable(text: $searchText, prompt: "Buscar sticker o audio")
        }
    }

    private var consentView: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.checkmark")
                .font(.system(size: 48))
                .foregroundColor(.purple)
            Text("Biblioteca 100% local")
                .font(.title3.bold())
            Text("Guarda tus stickers, videos y audios dentro del contenedor de tu teléfono para reutilizarlos sin volver a buscarlos. Nada se sube a internet.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                libraryStore.grantConsent()
            } label: {
                Text("Activar biblioteca local")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.purple, in: Capsule())
                    .foregroundColor(.white)
            }
        }
        .padding()
    }
}
