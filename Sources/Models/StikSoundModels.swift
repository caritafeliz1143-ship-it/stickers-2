import Foundation
import SwiftUI

enum VisualSourceKind: String, Codable {
    case image
    case video
}

enum AudioMode: String, CaseIterable, Identifiable {
    case original = "Original"
    case replace = "Reemplazar"
    case mute = "Sin audio"

    var id: String { rawValue }
}

enum DurationCap: Double, CaseIterable, Identifiable {
    case five = 5.0
    case ten = 10.0

    var id: Double { rawValue }
    var label: String { "\(Int(rawValue))s" }
}

enum MattePreset: String, CaseIterable, Identifiable {
    case transparent = "Transparente"
    case black = "Negro"
    case white = "Blanco"
    case whatsappGreen = "Verde WA"
    case purple = "Morado"

    var id: String { rawValue }

    var uiColor: UIColor {
        switch self {
        case .transparent: return .black
        case .black: return .black
        case .white: return .white
        case .whatsappGreen: return UIColor(red: 0.07, green: 0.55, blue: 0.49, alpha: 1.0)
        case .purple: return UIColor(red: 0.44, green: 0.26, blue: 0.76, alpha: 1.0)
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .transparent: return .clear
        case .black: return .black
        case .white: return .white
        case .whatsappGreen: return Color(red: 0.07, green: 0.55, blue: 0.49)
        case .purple: return Color(red: 0.44, green: 0.26, blue: 0.76)
        }
    }
}

enum LibraryAssetType: String, Codable, CaseIterable, Identifiable {
    case sticker = "Stickers"
    case audio = "Audios"

    var id: String { rawValue }
}

struct LibraryItem: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let type: LibraryAssetType
    let filename: String
    var isFavorite: Bool
    let createdAt: Date
}
