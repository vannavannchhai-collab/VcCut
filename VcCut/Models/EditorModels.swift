import Foundation
import SwiftUI
import CoreMedia

enum AspectRatioPreset: String, CaseIterable, Codable, Identifiable {
    case portrait9x16 = "9:16"
    case landscape16x9 = "16:9"
    case square1x1 = "1:1"
    case vertical4x5 = "4:5"

    var id: String { rawValue }

    var ratio: CGFloat {
        switch self {
        case .portrait9x16: return 9.0 / 16.0
        case .landscape16x9: return 16.0 / 9.0
        case .square1x1: return 1.0
        case .vertical4x5: return 4.0 / 5.0
        }
    }

    var renderSize: CGSize {
        switch self {
        case .portrait9x16: return CGSize(width: 1080, height: 1920)
        case .landscape16x9: return CGSize(width: 1920, height: 1080)
        case .square1x1: return CGSize(width: 1080, height: 1080)
        case .vertical4x5: return CGSize(width: 1080, height: 1350)
        }
    }
}

enum FilterPreset: String, CaseIterable, Codable, Identifiable {
    case none = "Original"
    case vivid = "Vivid"
    case cinematic = "Cinematic"
    case noir = "B&W"
    case warm = "Warm"
    case cool = "Cool"
    case vintage = "Vintage"

    var id: String { rawValue }

    var ciFilterName: String? {
        switch self {
        case .none: return nil
        case .vivid: return "CIVibrance"
        case .cinematic: return "CIColorPosterize"
        case .noir: return "CIPhotoEffectNoir"
        case .warm: return "CIPhotoEffectTransfer"
        case .cool: return "CIPhotoEffectProcess"
        case .vintage: return "CISepiaTone"
        }
    }
}

enum EditorToolTab: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case audio = "Audio"
    case text = "Text"
    case filters = "Filters"
    case ratio = "Ratio"
    case stickers = "Stickers"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .edit: return "scissors"
        case .audio: return "music.note"
        case .text: return "textformat"
        case .filters: return "camera.filters"
        case .ratio: return "aspectratio"
        case .stickers: return "face.smiling"
        }
    }
}

struct ColorAdjustment: Codable, Equatable {
    var brightness: Double = 0.0   // -0.5 to 0.5
    var contrast: Double = 1.0     // 0.5 to 1.5
    var saturation: Double = 1.0   // 0.0 to 2.0
}

struct TrackClip: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var mediaFileName: String
    var isPhoto: Bool = false
    var sourceDuration: Double
    var trimStart: Double = 0.0
    var trimEnd: Double
    var speed: Double = 1.0
    var volume: Float = 1.0
    var isMuted: Bool = false
    var filter: FilterPreset = .none
    var adjustment: ColorAdjustment = ColorAdjustment()

    var effectiveDuration: Double {
        max(0.2, (trimEnd - trimStart) / max(0.1, speed))
    }
}

struct AudioClip: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var fileName: String
    var startTime: Double
    var duration: Double
    var volume: Float = 0.8
}

struct TextOverlay: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var text: String
    var startTime: Double
    var duration: Double = 3.0
    var positionX: Double = 0.5   // normalized 0..1
    var positionY: Double = 0.5   // normalized 0..1
    var fontSize: Double = 34.0
    var colorHex: String = "#FFFFFF"
    var backgroundHex: String? = "#000000"
}

struct StickerOverlay: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var symbol: String
    var startTime: Double
    var duration: Double = 3.0
    var positionX: Double = 0.5
    var positionY: Double = 0.35
    var scale: Double = 1.0
}

struct VideoProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var aspectRatio: AspectRatioPreset = .portrait9x16
    var clips: [TrackClip] = []
    var audioClips: [AudioClip] = []
    var textOverlays: [TextOverlay] = []
    var stickers: [StickerOverlay] = []

    var totalDuration: Double {
        clips.reduce(0) { $0 + $1.effectiveDuration }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
