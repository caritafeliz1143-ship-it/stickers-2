import Foundation
import SwiftUI

@MainActor
final class LibraryStore: ObservableObject {
    @Published var hasConsent: Bool {
        didSet { UserDefaults.standard.set(hasConsent, forKey: consentKey) }
    }
    @Published var autoSaveOnImport: Bool {
        didSet { UserDefaults.standard.set(autoSaveOnImport, forKey: autoSaveKey) }
    }
    @Published var items: [LibraryItem] = []

    private let consentKey = "stiksound_library_consent"
    private let autoSaveKey = "stiksound_library_autosave"

    private var libraryDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("StikSoundLibrary", isDirectory: true)
    }

    private var catalogURL: URL {
        libraryDirectory.appendingPathComponent("catalog.json")
    }

    init() {
        self.hasConsent = UserDefaults.standard.bool(forKey: "stiksound_library_consent")
        if UserDefaults.standard.object(forKey: "stiksound_library_autosave") == nil {
            self.autoSaveOnImport = true
        } else {
            self.autoSaveOnImport = UserDefaults.standard.bool(forKey: "stiksound_library_autosave")
        }
        if hasConsent {
            loadCatalog()
        }
    }

    func grantConsent() {
        hasConsent = true
        try? FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        loadCatalog()
    }

    func fileURL(for item: LibraryItem) -> URL {
        libraryDirectory.appendingPathComponent(item.filename)
    }

    func saveAsset(from sourceURL: URL, name: String, type: LibraryAssetType) {
        guard hasConsent else { return }
        try? FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        let ext = sourceURL.pathExtension.isEmpty ? (type == .audio ? "m4a" : "mp4") : sourceURL.pathExtension
        let id = UUID()
        let filename = "\(id.uuidString).\(ext)"
        let dst = libraryDirectory.appendingPathComponent(filename)
        do {
            if FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.removeItem(at: dst)
            }
            try FileManager.default.copyItem(at: sourceURL, to: dst)
            let newItem = LibraryItem(
                id: id,
                name: name.isEmpty ? "Sin título" : name,
                type: type,
                filename: filename,
                isFavorite: false,
                createdAt: Date()
            )
            items.insert(newItem, at: 0)
            persistCatalog()
        } catch {
            // Ignora errores silenciosos de copiado opcional
        }
    }

    func toggleFavorite(_ item: LibraryItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isFavorite.toggle()
            persistCatalog()
        }
    }

    func delete(_ item: LibraryItem) {
        let url = fileURL(for: item)
        try? FileManager.default.removeItem(at: url)
        items.removeAll { $0.id == item.id }
        persistCatalog()
    }

    private func loadCatalog() {
        guard let data = try? Data(contentsOf: catalogURL),
              let decoded = try? JSONDecoder().decode([LibraryItem].self, from: data) else {
            items = []
            return
        }
        // Filtra archivos existentes para mantener resiliencia
        items = decoded.filter { FileManager.default.fileExists(atPath: fileURL(for: $0).path) }
    }

    private func persistCatalog() {
        try? FileManager.default.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: catalogURL)
        }
    }
}
