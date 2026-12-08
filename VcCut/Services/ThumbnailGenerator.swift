import Foundation
import AVFoundation
import UIKit

actor ThumbnailGenerator {
    static let shared = ThumbnailGenerator()
    private var cache: [String: UIImage] = [:]

    func thumbnail(for url: URL, at seconds: Double = 0.0, maxSize: CGSize = CGSize(width: 160, height: 160)) async -> UIImage? {
        let key = "\(url.lastPathComponent)_\(Int(seconds * 10))"
        if let cached = cache[key] {
            return cached
        }

        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maxSize

        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        do {
            let (cgImage, _) = try await generator.image(at: time)
            let uiImage = UIImage(cgImage: cgImage)
            cache[key] = uiImage
            return uiImage
        } catch {
            return nil
        }
    }

    func filmstrip(for url: URL, count: Int, duration: Double) async -> [UIImage] {
        guard count > 0, duration > 0 else { return [] }
        var images: [UIImage] = []
        let step = duration / Double(count)
        for i in 0..<count {
            let t = Double(i) * step
            if let img = await thumbnail(for: url, at: t, maxSize: CGSize(width: 120, height: 120)) {
                images.append(img)
            }
        }
        return images
    }
}
