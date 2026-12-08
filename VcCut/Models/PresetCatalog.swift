import Foundation
import SwiftUI

struct FilterRecipe: Identifiable, Codable, Hashable {
    var id: String { name }
    let name: String
    let category: String
    let ciFilter: String?
    let brightness: Double
    let contrast: Double
    let saturation: Double
    let temperature: Double
    let vignette: Double
}

struct TextTemplatePreset: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let sampleText: String
    let fontStyle: TextFontStyle
    let colorHex: String
    let backgroundHex: String?
}

enum PresetCatalog {
    // 100 Real CoreImage Filter Recipes
    static let filters: [FilterRecipe] = {
        let baseConfigs: [(String, String?, Double, Double, Double, Double, Double)] = [
            ("Original", nil, 0, 1.0, 1.0, 6500, 0),
            ("Vivid", "CIVibrance", 0.02, 1.1, 1.3, 6500, 0),
            ("Cinematic", "CIColorPosterize", -0.02, 1.2, 0.9, 6000, 0.4),
            ("B&W Noir", "CIPhotoEffectNoir", 0, 1.25, 0, 6500, 0.3),
            ("Warm Sunset", "CIPhotoEffectTransfer", 0.03, 1.05, 1.15, 7800, 0.2),
            ("Cool Ice", "CIPhotoEffectProcess", 0, 1.1, 0.95, 5000, 0.1),
            ("Vintage 90s", "CISepiaTone", 0, 0.95, 0.85, 7200, 0.5),
            ("Chrome Pro", "CIPhotoEffectChrome", 0.02, 1.15, 1.1, 6500, 0),
            ("Soft Fade", "CIPhotoEffectFade", 0.04, 0.85, 0.8, 6500, 0),
            ("Instant Cam", "CIPhotoEffectInstant", 0.02, 1.05, 0.9, 7000, 0.25)
        ]
        let modifiers: [(String, Double, Double, Double, Double)] = [
            ("Lite", 0.02, 0.95, 0.95, 0),
            ("Max", -0.02, 1.2, 1.25, 0.2),
            ("Glow", 0.06, 1.05, 1.15, 0.1),
            ("Moody", -0.08, 1.25, 0.8, 0.6),
            ("Pastel", 0.08, 0.88, 0.85, 0),
            ("Deep", -0.05, 1.3, 1.1, 0.4),
            ("Crisp", 0.0, 1.22, 1.18, 0),
            ("Warm+", 0.02, 1.08, 1.1, 0.15),
            ("Cool+", 0.0, 1.08, 0.92, 0.15),
            ("Film", -0.02, 1.12, 0.9, 0.35)
        ]
        var list: [FilterRecipe] = []
        for (idx, b) in baseConfigs.enumerated() {
            list.append(FilterRecipe(name: b.0, category: "Featured", ciFilter: b.1, brightness: b.2, contrast: b.3, saturation: b.4, temperature: b.5, vignette: b.6))
            for m in modifiers {
                if list.count >= 100 { break }
                let tempOffset = m.0 == "Warm+" ? 1000.0 : (m.0 == "Cool+" ? -1000.0 : 0.0)
                list.append(FilterRecipe(
                    name: "\(b.0) \(m.0)",
                    category: idx < 5 ? "Style" : "Film",
                    ciFilter: b.1,
                    brightness: max(-0.35, min(0.35, b.2 + m.1)),
                    contrast: max(0.6, min(1.5, b.3 * m.2)),
                    saturation: max(0.0, min(1.8, b.4 * m.3)),
                    temperature: b.5 + tempOffset,
                    vignette: min(1.5, b.6 + m.4)
                ))
            }
        }
        return Array(list.prefix(100))
    }()

    // 100 Stickers
    static let stickers: [String] = [
        "🔥", "✨", "🎬", "❤️", "🚀", "💥", "🎵", "⭐️", "😂", "👑",
        "💯", "⚡️", "🌈", "🦋", "💎", "🎯", "🏆", "🎉", "👀", "💬",
        "🎶", "📸", "🎞️", "🌟", "💖", "😎", "🥳", "🤩", "🫶", "🙌",
        "👏", "✌️", "🤟", "🤙", "💪", "🧠", "🎨", "🎭", "🎤", "🎧",
        "🎸", "🎹", "🥁", "🎺", "🎮", "🕹️", "🛸", "🪐", "🌙", "☀️",
        "🌊", "🌸", "🌺", "🌹", "🍀", "🍁", "❄️", "💧", "💨", "💫",
        "💥", "💢", "💦", "💤", "🔔", "📢", "📣", "📍", "📌", "🏷️",
        "💡", "🔋", "📱", "💻", "⌚️", "📷", "🎥", "📺", "📻", "⏰",
        "⏳", "💰", "💵", "💳", "🎁", "🎈", "🎀", "🎊", "🏅", "🥇",
        "🚗", "🏎️", "✈️", "🚁", "⛵️", "🗽", "🗼", "🏰", "🎡", "🎢"
    ]

    // 50 Text Templates
    static let textTemplates: [TextTemplatePreset] = {
        let base: [(String, String, TextFontStyle, String, String?)] = [
            ("Cyberpunk", "CYBERPUNK", .mono, "#00F0FF", "#000000"),
            ("Breaking", "BREAKING NEWS", .modern, "#FFFFFF", "#FF3B30"),
            ("Vlog Gold", "Daily Vlog", .rounded, "#FFEAA7", nil),
            ("Cinema Sub", "Cinematic", .classic, "#FFFFFF", nil),
            ("Neon Pink", "NIGHT LIFE", .rounded, "#FD79A8", "#1A1A2E"),
            ("Minimal", "less is more", .modern, "#FFFFFF", nil),
            ("Mint Pop", "FRESH", .rounded, "#000000", "#55EFC4"),
            ("Warning", "WATCH OUT!", .mono, "#FFEAA7", "#D63031"),
            ("Royal", "Luxury", .classic, "#FFEAA7", "#2D3436"),
            ("Retro", "1998", .mono, "#FF7675", "#000000")
        ]
        let tags = ["Pro", "Lite", "Bold", "Clean", "Dark"]
        var out: [TextTemplatePreset] = []
        for b in base {
            out.append(TextTemplatePreset(title: b.0, sampleText: b.1, fontStyle: b.2, colorHex: b.3, backgroundHex: b.4))
            for t in tags {
                if out.count >= 50 { break }
                out.append(TextTemplatePreset(
                    title: "\(b.0) \(t)",
                    sampleText: b.1,
                    fontStyle: b.2,
                    colorHex: t == "Dark" ? "#000000" : b.3,
                    backgroundHex: t == "Clean" ? nil : (t == "Dark" ? "#FFFFFF" : b.4)
                ))
            }
        }
        return Array(out.prefix(50))
    }()
}
