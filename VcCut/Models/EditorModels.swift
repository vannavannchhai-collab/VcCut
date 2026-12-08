import Foundation
import SwiftUI
import CoreMedia

enum AspectRatioPreset: String, CaseIterable, Codable, Identifiable, Hashable {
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

enum CanvasBackgroundStyle: String, CaseIterable, Codable, Identifiable, Hashable {
    case black = "Black"
    case blur = "Blur"
    case white = "White"

    var id: String { rawValue }
}

enum CanvasFrameStyle: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "None"
    case cinema = "Cinema"
    case polaroid = "Border"

    var id: String { rawValue }
}

enum FilterPreset: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "Original"
    case vivid = "Vivid"
    case cinematic = "Cinematic"
    case noir = "B&W"
    case warm = "Warm"
    case cool = "Cool"
    case vintage = "Vintage"
    case chrome = "Chrome"
    case fade = "Fade"
    case instant = "Instant"
    case mono = "Mono"
    case tonal = "Tonal"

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
        case .chrome: return "CIPhotoEffectChrome"
        case .fade: return "CIPhotoEffectFade"
        case .instant: return "CIPhotoEffectInstant"
        case .mono: return "CIPhotoEffectMono"
        case .tonal: return "CIPhotoEffectTonal"
        }
    }
}

enum VideoEffectPreset: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "None"
    case bloom = "Dreamy"
    case zoomBlur = "Zoom Blur"
    case pixelate = "Pixel"
    case comic = "Comic"
    case halftone = "Halftone"
    case crystal = "Crystal"
    case edges = "Neon"
    case thermal = "Thermal"
    case kaleidoscope = "Kaleido"
    case motionBlur = "Motion"
    case twirl = "Twirl"
    case vhs = "VHS"
    case invert = "Invert"
    case pointillize = "Dots"
    case spotlight = "Spot"
    case glowVignette = "Glow"
    case sepia = "Sepia"
    case xray = "X-Ray"
    case bump = "Fisheye"
    case kaleido12 = "Kaleido12"
    case rgbSplit = "RGB Split"

    var id: String { rawValue }
}

enum MotionFXPreset: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "None"
    case pulseBeat = "Beat Zoom"
    case shake = "Shake"
    case flashBeat = "Strobe"

    var id: String { rawValue }
}

enum TransitionType: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "None"
    case dissolve = "Dissolve"
    case flash = "Flash"
    case zoom = "Zoom"
    case slideLeft = "Slide"
    case blurFade = "Blur"

    var id: String { rawValue }
}

enum TextFontStyle: String, CaseIterable, Codable, Identifiable, Hashable {
    case modern = "Modern"
    case classic = "Classic"
    case mono = "Typewriter"
    case rounded = "Rounded"

    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .modern: return .default
        case .classic: return .serif
        case .mono: return .monospaced
        case .rounded: return .rounded
        }
    }
}

enum EditorToolTab: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case audio = "Audio"
    case text = "Text"
    case effects = "Effects"
    case filters = "Filters"
    case adjust = "Adjust"
    case canvas = "Canvas"
    case draw = "Draw"
    case stickers = "Stickers"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .edit: return "scissors"
        case .audio: return "music.note"
        case .text: return "textformat"
        case .effects: return "sparkles"
        case .filters: return "camera.filters"
        case .adjust: return "slider.horizontal.3"
        case .canvas: return "aspectratio"
        case .draw: return "pencil.tip.crop.circle"
        case .stickers: return "face.smiling"
        }
    }
}

struct ColorAdjustment: Codable, Hashable {
    var brightness: Double = 0.0
    var contrast: Double = 1.0
    var saturation: Double = 1.0
    var exposure: Double = 0.0
    var sharpen: Double = 0.0
    var temperature: Double = 6500.0
    var vignette: Double = 0.0
}

struct TrackClip: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var mediaFileName: String
    var isPhoto: Bool = false
    var sourceDuration: Double
    var trimStart: Double = 0.0
    var trimEnd: Double
    var speed: Double = 1.0
    var volume: Float = 1.0
    var isMuted: Bool = false
    var fadeInDuration: Double = 0.0
    var fadeOutDuration: Double = 0.0
    var rotationDegrees: Int = 0
    var isFlippedHorizontal: Bool = false
    var opacity: Double = 1.0
    var removeBackground: Bool = false
    var chromaKeyGreen: Bool = false
    var filter: FilterPreset = .none
    var customFilterRecipe: FilterRecipe? = nil
    var effect: VideoEffectPreset = .none
    var motionFX: MotionFXPreset = .none
    var adjustment: ColorAdjustment = ColorAdjustment()
    var transitionOut: TransitionType = .none
    var transitionDuration: Double = 0.5

    var effectiveDuration: Double {
        max(0.2, (trimEnd - trimStart) / max(0.1, speed))
    }
}

struct AudioClip: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var fileName: String
    var startTime: Double
    var duration: Double
    var volume: Float = 0.85
    var isVoiceover: Bool = false
}

struct TextOverlay: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var text: String
    var startTime: Double
    var duration: Double = 3.0
    var positionX: Double = 0.5
    var positionY: Double = 0.5
    var fontSize: Double = 34.0
    var fontStyle: TextFontStyle = .modern
    var colorHex: String = "#FFFFFF"
    var backgroundHex: String? = "#000000"
}

struct StickerOverlay: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var symbol: String
    var startTime: Double
    var duration: Double = 3.0
    var positionX: Double = 0.5
    var positionY: Double = 0.35
    var scale: Double = 1.0
}

struct VideoProject: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var aspectRatio: AspectRatioPreset = .portrait9x16
    var backgroundStyle: CanvasBackgroundStyle = .black
    var frameStyle: CanvasFrameStyle = .none
    var clips: [TrackClip] = []
    var audioClips: [AudioClip] = []
    var textOverlays: [TextOverlay] = []
    var stickers: [StickerOverlay] = []
    var drawings: [DrawingStroke] = []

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

struct NormalizedPoint: Codable, Hashable {
    var x: Double
    var y: Double
}

struct DrawingStroke: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var points: [NormalizedPoint]
    var colorHex: String = "#00F0FF"
    var lineWidth: Double = 6.0
    var startTime: Double
    var duration: Double = 4.0
}
