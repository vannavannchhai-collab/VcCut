import Foundation
import AVFoundation
import CoreImage
import UIKit
import SwiftUI
import Vision

enum ExportResolution: String, CaseIterable, Identifiable {
    case p720 = "720p"
    case p1080 = "1080p"
    case p4K = "4K"

    var id: String { rawValue }

    var scaleFactor: CGFloat {
        switch self {
        case .p720: return 720.0 / 1080.0
        case .p1080: return 1.0
        case .p4K: return 2.0
        }
    }
}

enum ExportFPS: Int, CaseIterable, Identifiable {
    case fps24 = 24
    case fps30 = 30
    case fps60 = 60

    var id: Int { rawValue }
    var label: String { "\(rawValue) fps" }
}

final class VideoCompositionEngine: @unchecked Sendable {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    func buildComposition(
        for project: VideoProject,
        mediaURLProvider: (String) -> URL,
        includeOverlaysForExport: Bool = false,
        exportResolution: ExportResolution = .p1080,
        exportFPS: ExportFPS = .fps30,
        includeWatermark: Bool = false
    ) async throws -> (AVComposition, AVVideoComposition?, AVAudioMix?) {
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw NSError(domain: "VcCut", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unable to create video track"])
        }

        let audioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        )

        var currentCursor = CMTime.zero
        var audioInputParams: [AVMutableAudioMixInputParameters] = []
        var clipMetadataRanges: [(CMTimeRange, TrackClip)] = []

        for clip in project.clips {
            let url = mediaURLProvider(clip.mediaFileName)
            let asset = AVURLAsset(url: url)
            let start = CMTime(seconds: clip.trimStart, preferredTimescale: 600)
            let sourceLength = CMTime(seconds: max(0.1, clip.trimEnd - clip.trimStart), preferredTimescale: 600)
            let sourceRange = CMTimeRange(start: start, duration: sourceLength)

            if let sourceVideo = try await asset.loadTracks(withMediaType: .video).first {
                try videoTrack.insertTimeRange(sourceRange, of: sourceVideo, at: currentCursor)
                let scaledDuration = CMTime(seconds: clip.effectiveDuration, preferredTimescale: 600)
                let insertedRange = CMTimeRange(start: currentCursor, duration: sourceLength)
                if abs(clip.speed - 1.0) > 0.01 {
                    videoTrack.scaleTimeRange(insertedRange, toDuration: scaledDuration)
                }

                if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first,
                   let audioTrack = audioTrack {
                    try audioTrack.insertTimeRange(sourceRange, of: sourceAudio, at: currentCursor)
                    if abs(clip.speed - 1.0) > 0.01 {
                        audioTrack.scaleTimeRange(insertedRange, toDuration: scaledDuration)
                    }
                    let params = AVMutableAudioMixInputParameters(track: audioTrack)
                    let vol: Float = clip.isMuted ? 0.0 : clip.volume
                    params.setVolume(vol, at: currentCursor)

                    if !clip.isMuted && clip.fadeInDuration > 0.05 {
                        let fadeInEnd = CMTimeAdd(currentCursor, CMTime(seconds: min(clip.fadeInDuration, clip.effectiveDuration / 2), preferredTimescale: 600))
                        params.setVolumeRamp(fromStartVolume: 0, toEndVolume: vol, timeRange: CMTimeRange(start: currentCursor, end: fadeInEnd))
                    }
                    if !clip.isMuted && clip.fadeOutDuration > 0.05 {
                        let clipEnd = CMTimeAdd(currentCursor, scaledDuration)
                        let fadeOutStart = CMTimeSubtract(clipEnd, CMTime(seconds: min(clip.fadeOutDuration, clip.effectiveDuration / 2), preferredTimescale: 600))
                        params.setVolumeRamp(fromStartVolume: vol, toEndVolume: 0, timeRange: CMTimeRange(start: fadeOutStart, end: clipEnd))
                    }
                    audioInputParams.append(params)
                }

                let finalRange = CMTimeRange(start: currentCursor, duration: scaledDuration)
                clipMetadataRanges.append((finalRange, clip))
                currentCursor = CMTimeAdd(currentCursor, scaledDuration)
            }
        }

        for extraAudio in project.audioClips {
            let url = mediaURLProvider(extraAudio.fileName)
            let asset = AVURLAsset(url: url)
            if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first,
               let bgTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let available = max(0.1, project.totalDuration - extraAudio.startTime)
                let dur = CMTime(seconds: min(extraAudio.duration, available), preferredTimescale: 600)
                let range = CMTimeRange(start: .zero, duration: dur)
                let insertAt = CMTime(seconds: extraAudio.startTime, preferredTimescale: 600)
                try? bgTrack.insertTimeRange(range, of: sourceAudio, at: insertAt)
                let params = AVMutableAudioMixInputParameters(track: bgTrack)
                params.setVolume(extraAudio.volume, at: insertAt)
                audioInputParams.append(params)
            }
        }

        let baseSize = project.aspectRatio.renderSize
        let renderSize = CGSize(
            width: baseSize.width * exportResolution.scaleFactor,
            height: baseSize.height * exportResolution.scaleFactor
        )
        let bgStyle = project.backgroundStyle
        let frameStyle = project.frameStyle

        let videoComposition = AVMutableVideoComposition(asset: composition) { request in
            var outputImage = request.sourceImage.clampedToExtent()
            let requestTime = request.compositionTime

            let matchedEntry = clipMetadataRanges.first(where: { $0.0.containsTime(requestTime) })
            if let matched = matchedEntry?.1 {
                if matched.removeBackground {
                    outputImage = self.applyPersonCutout(to: request.sourceImage)
                }
                if matched.chromaKeyGreen {
                    outputImage = self.applyGreenScreenKey(to: outputImage)
                }
                outputImage = self.applyFiltersAndEffects(to: outputImage, clip: matched, extent: request.sourceImage.extent)

                if matched.rotationDegrees != 0 || matched.isFlippedHorizontal {
                    let extent = request.sourceImage.extent
                    let cx = extent.midX
                    let cy = extent.midY
                    var t = CGAffineTransform(translationX: cx, y: cy)
                    if matched.rotationDegrees != 0 {
                        t = t.rotated(by: CGFloat(matched.rotationDegrees) * .pi / 180.0)
                    }
                    if matched.isFlippedHorizontal {
                        t = t.scaledBy(x: -1, y: 1)
                    }
                    t = t.translatedBy(x: -cx, y: -cy)
                    outputImage = outputImage.transformed(by: t)
                }
            }

            let sourceExtent = outputImage.extent.isInfinite ? request.sourceImage.extent : outputImage.extent
            let scaleX = renderSize.width / max(1, sourceExtent.width)
            let scaleY = renderSize.height / max(1, sourceExtent.height)
            let fitScale = min(scaleX, scaleY)
            let tx = (renderSize.width - sourceExtent.width * fitScale) / 2.0
            let ty = (renderSize.height - sourceExtent.height * fitScale) / 2.0

            let fgTransform = CGAffineTransform(translationX: -sourceExtent.origin.x, y: -sourceExtent.origin.y)
                .scaledBy(x: fitScale, y: fitScale)
                .translatedBy(x: tx / fitScale, y: ty / fitScale)
            var foreground = outputImage.transformed(by: fgTransform)

            if let matched = matchedEntry?.1, matched.motionFX != .none {
                let t = requestTime.seconds
                let cx = renderSize.width / 2
                let cy = renderSize.height / 2
                switch matched.motionFX {
                case .pulseBeat:
                    let beat = 1.0 + 0.08 * abs(sin(t * .pi * 2.0))
                    let zt = CGAffineTransform(translationX: cx, y: cy)
                        .scaledBy(x: beat, y: beat)
                        .translatedBy(x: -cx, y: -cy)
                    foreground = foreground.transformed(by: zt)
                case .shake:
                    let dx = CGFloat(sin(t * 28.0) * 16.0)
                    let dy = CGFloat(cos(t * 35.0) * 12.0)
                    foreground = foreground.transformed(by: CGAffineTransform(translationX: dx, y: dy))
                case .flashBeat:
                    let flashAlpha = CGFloat(max(0, sin(t * .pi * 4.0))) * 0.45
                    let flash = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: flashAlpha))
                        .cropped(to: CGRect(origin: .zero, size: renderSize))
                    foreground = flash.composited(over: foreground)
                case .none:
                    break
                }
            }

            if let matched = matchedEntry?.1, matched.opacity < 0.99 {
                if let alphaFilter = CIFilter(name: "CIColorMatrix") {
                    alphaFilter.setValue(foreground, forKey: kCIInputImageKey)
                    alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(matched.opacity)), forKey: "inputAVector")
                    foreground = alphaFilter.outputImage ?? foreground
                }
            }

            if let (range, clip) = matchedEntry, clip.transitionOut != .none {
                let remaining = CMTimeSubtract(range.end, requestTime).seconds
                if remaining >= 0 && remaining <= clip.transitionDuration {
                    let progress = max(0, min(1, remaining / max(0.05, clip.transitionDuration)))
                    switch clip.transitionOut {
                    case .dissolve:
                        if let fadeFilter = CIFilter(name: "CIColorMatrix") {
                            fadeFilter.setValue(foreground, forKey: kCIInputImageKey)
                            fadeFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(progress)), forKey: "inputAVector")
                            foreground = fadeFilter.outputImage ?? foreground
                        }
                    case .flash:
                        let whiteAlpha = CGFloat(1.0 - progress) * 0.9
                        let flashImg = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: whiteAlpha))
                            .cropped(to: CGRect(origin: .zero, size: renderSize))
                        foreground = flashImg.composited(over: foreground)
                    case .zoom:
                        let zoomScale = 1.0 + (1.0 - progress) * 0.25
                        let cx = renderSize.width / 2
                        let cy = renderSize.height / 2
                        let zt = CGAffineTransform(translationX: cx, y: cy)
                            .scaledBy(x: zoomScale, y: zoomScale)
                            .translatedBy(x: -cx, y: -cy)
                        foreground = foreground.transformed(by: zt)
                    case .slideLeft:
                        let offsetX = -renderSize.width * CGFloat(1.0 - progress)
                        foreground = foreground.transformed(by: CGAffineTransform(translationX: offsetX, y: 0))
                    case .blurFade:
                        let blurAmt = (1.0 - progress) * 20.0
                        foreground = foreground.applyingGaussianBlur(sigma: blurAmt)
                    case .none:
                        break
                    }
                }
            }

            let bgImage: CIImage
            switch bgStyle {
            case .black:
                bgImage = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: renderSize))
            case .white:
                bgImage = CIImage(color: .white).cropped(to: CGRect(origin: .zero, size: renderSize))
            case .blur:
                let fillScale = max(scaleX, scaleY)
                let btx = (renderSize.width - sourceExtent.width * fillScale) / 2.0
                let bty = (renderSize.height - sourceExtent.height * fillScale) / 2.0
                let bgTransform = CGAffineTransform(translationX: -sourceExtent.origin.x, y: -sourceExtent.origin.y)
                    .scaledBy(x: fillScale, y: fillScale)
                    .translatedBy(x: btx / fillScale, y: bty / fillScale)
                let stretched = request.sourceImage.transformed(by: bgTransform).clampedToExtent()
                bgImage = stretched.applyingGaussianBlur(sigma: 24).cropped(to: CGRect(origin: .zero, size: renderSize))
            }

            var composited = foreground.composited(over: bgImage).cropped(to: CGRect(origin: .zero, size: renderSize))

            // Apply Canvas Frame Overlay
            switch frameStyle {
            case .none:
                break
            case .cinema:
                let barH = renderSize.height * 0.11
                let topBar = CIImage(color: .black).cropped(to: CGRect(x: 0, y: renderSize.height - barH, width: renderSize.width, height: barH))
                let botBar = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: renderSize.width, height: barH))
                composited = topBar.composited(over: botBar.composited(over: composited))
            case .polaroid:
                let inset: CGFloat = 28.0 * exportResolution.scaleFactor
                let inner = composited.transformed(by: CGAffineTransform(scaleX: (renderSize.width - inset * 2) / renderSize.width, y: (renderSize.height - inset * 2) / renderSize.height).translatedBy(x: inset, y: inset))
                let whiteFrame = CIImage(color: .white).cropped(to: CGRect(origin: .zero, size: renderSize))
                composited = inner.composited(over: whiteFrame)
            }

            request.finish(with: composited, context: self.ciContext)
        }
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: Int32(exportFPS.rawValue))

        if includeOverlaysForExport && (!project.textOverlays.isEmpty || !project.stickers.isEmpty || !project.drawings.isEmpty || includeWatermark) {
            let parentLayer = CALayer()
            let videoLayer = CALayer()
            parentLayer.frame = CGRect(origin: .zero, size: renderSize)
            videoLayer.frame = CGRect(origin: .zero, size: renderSize)
            parentLayer.addSublayer(videoLayer)

            for overlay in project.textOverlays {
                let textLayer = CATextLayer()
                textLayer.string = overlay.text
                textLayer.fontSize = CGFloat(overlay.fontSize) * exportResolution.scaleFactor
                textLayer.alignmentMode = .center
                textLayer.foregroundColor = UIColor(Color(hex: overlay.colorHex)).cgColor
                if let bgHex = overlay.backgroundHex {
                    textLayer.backgroundColor = UIColor(Color(hex: bgHex)).withAlphaComponent(0.65).cgColor
                    textLayer.cornerRadius = 10
                }
                let width = renderSize.width * 0.85
                let height = CGFloat(overlay.fontSize * 1.9) * exportResolution.scaleFactor
                let x = CGFloat(overlay.positionX) * renderSize.width - width / 2
                let y = (1.0 - CGFloat(overlay.positionY)) * renderSize.height - height / 2
                textLayer.frame = CGRect(x: x, y: y, width: width, height: height)
                textLayer.opacity = 0

                let anim = CABasicAnimation(keyPath: "opacity")
                anim.fromValue = 1.0
                anim.toValue = 1.0
                anim.beginTime = AVCoreAnimationBeginTimeAtZero + overlay.startTime
                anim.duration = overlay.duration
                anim.isRemovedOnCompletion = false
                textLayer.add(anim, forKey: "show")

                parentLayer.addSublayer(textLayer)
            }

            for sticker in project.stickers {
                let stickerLayer = CATextLayer()
                stickerLayer.string = sticker.symbol
                let fontSize = CGFloat(64.0 * sticker.scale) * exportResolution.scaleFactor
                stickerLayer.fontSize = fontSize
                stickerLayer.alignmentMode = .center
                let size = fontSize * 1.4
                let x = CGFloat(sticker.positionX) * renderSize.width - size / 2
                let y = (1.0 - CGFloat(sticker.positionY)) * renderSize.height - size / 2
                stickerLayer.frame = CGRect(x: x, y: y, width: size, height: size)
                stickerLayer.opacity = 0

                let anim = CABasicAnimation(keyPath: "opacity")
                anim.fromValue = 1.0
                anim.toValue = 1.0
                anim.beginTime = AVCoreAnimationBeginTimeAtZero + sticker.startTime
                anim.duration = sticker.duration
                anim.isRemovedOnCompletion = false
                stickerLayer.add(anim, forKey: "showSticker")

                parentLayer.addSublayer(stickerLayer)
            }

            for stroke in project.drawings where stroke.points.count > 1 {
                let shape = CAShapeLayer()
                let path = CGMutablePath()
                let first = stroke.points[0]
                path.move(to: CGPoint(x: first.x * renderSize.width, y: (1.0 - first.y) * renderSize.height))
                for pt in stroke.points.dropFirst() {
                    path.addLine(to: CGPoint(x: pt.x * renderSize.width, y: (1.0 - pt.y) * renderSize.height))
                }
                shape.path = path
                shape.strokeColor = UIColor(Color(hex: stroke.colorHex)).cgColor
                shape.fillColor = nil
                shape.lineWidth = CGFloat(stroke.lineWidth) * exportResolution.scaleFactor
                shape.lineCap = .round
                shape.lineJoin = .round
                shape.opacity = 0

                let anim = CABasicAnimation(keyPath: "opacity")
                anim.fromValue = 1.0
                anim.toValue = 1.0
                anim.beginTime = AVCoreAnimationBeginTimeAtZero + stroke.startTime
                anim.duration = stroke.duration
                anim.isRemovedOnCompletion = false
                shape.add(anim, forKey: "showStroke")
                parentLayer.addSublayer(shape)
            }

            if includeWatermark {
                let wm = CATextLayer()
                wm.string = "VcCut"
                wm.fontSize = 26 * exportResolution.scaleFactor
                wm.foregroundColor = UIColor.white.withAlphaComponent(0.65).cgColor
                wm.alignmentMode = .right
                let w: CGFloat = 140 * exportResolution.scaleFactor
                let h: CGFloat = 36 * exportResolution.scaleFactor
                wm.frame = CGRect(x: renderSize.width - w - 24, y: 24, width: w, height: h)
                parentLayer.addSublayer(wm)
            }

            videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
                postProcessingAsVideoLayer: videoLayer,
                in: parentLayer
            )
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = audioInputParams

        return (composition, videoComposition, audioMix)
    }

    private func applyPersonCutout(to source: CIImage) -> CIImage {
        let req = VNGeneratePersonSegmentationRequest()
        req.qualityLevel = .balanced
        req.outputPixelFormat = kCVPixelFormatType_OneComponent8
        let handler = VNImageRequestHandler(ciImage: source, options: [:])
        do {
            try handler.perform([req])
            if let maskPixel = req.results?.first?.pixelBuffer {
                var maskImage = CIImage(cvPixelBuffer: maskPixel)
                let sx = source.extent.width / maskImage.extent.width
                let sy = source.extent.height / maskImage.extent.height
                maskImage = maskImage.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                if let blend = CIFilter(name: "CIBlendWithMask") {
                    blend.setValue(source, forKey: kCIInputImageKey)
                    blend.setValue(CIImage.empty(), forKey: kCIInputBackgroundImageKey)
                    blend.setValue(maskImage, forKey: kCIInputMaskImageKey)
                    return blend.outputImage ?? source
                }
            }
        } catch {}
        return source
    }

    private func applyGreenScreenKey(to source: CIImage) -> CIImage {
        let size = 32
        var cubeData = [Float](repeating: 0, count: size * size * size * 4)
        var offset = 0
        for b in 0..<size {
            let blue = Float(b) / Float(size - 1)
            for g in 0..<size {
                let green = Float(g) / Float(size - 1)
                for r in 0..<size {
                    let red = Float(r) / Float(size - 1)
                    let isGreen = (green > 0.35 && green > red * 1.25 && green > blue * 1.25)
                    let alpha: Float = isGreen ? 0.0 : 1.0
                    cubeData[offset] = red * alpha
                    cubeData[offset + 1] = green * alpha
                    cubeData[offset + 2] = blue * alpha
                    cubeData[offset + 3] = alpha
                    offset += 4
                }
            }
        }
        let data = Data(bytes: &cubeData, count: cubeData.count * MemoryLayout<Float>.size)
        if let cube = CIFilter(name: "CIColorCube") {
            cube.setValue(size, forKey: "inputCubeDimension")
            cube.setValue(data, forKey: "inputCubeData")
            cube.setValue(source, forKey: kCIInputImageKey)
            return cube.outputImage ?? source
        }
        return source
    }

    private func applyFiltersAndEffects(to image: CIImage, clip: TrackClip, extent: CGRect) -> CIImage {
        var result = image

        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(result, forKey: kCIInputImageKey)
            controls.setValue(clip.adjustment.brightness, forKey: kCIInputBrightnessKey)
            controls.setValue(clip.adjustment.contrast, forKey: kCIInputContrastKey)
            controls.setValue(clip.adjustment.saturation, forKey: kCIInputSaturationKey)
            if let out = controls.outputImage { result = out }
        }

        if abs(clip.adjustment.exposure) > 0.02, let exp = CIFilter(name: "CIExposureAdjust") {
            exp.setValue(result, forKey: kCIInputImageKey)
            exp.setValue(clip.adjustment.exposure, forKey: kCIInputEVKey)
            if let out = exp.outputImage { result = out }
        }

        if clip.adjustment.sharpen > 0.05, let sh = CIFilter(name: "CISharpenLuminance") {
            sh.setValue(result, forKey: kCIInputImageKey)
            sh.setValue(clip.adjustment.sharpen, forKey: kCIInputSharpnessKey)
            if let out = sh.outputImage { result = out }
        }

        if abs(clip.adjustment.temperature - 6500.0) > 50, let temp = CIFilter(name: "CITemperatureAndTint") {
            temp.setValue(result, forKey: kCIInputImageKey)
            temp.setValue(CIVector(x: CGFloat(clip.adjustment.temperature), y: 0), forKey: "inputNeutral")
            temp.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
            if let out = temp.outputImage { result = out }
        }

        if clip.adjustment.vignette > 0.05, let vig = CIFilter(name: "CIVignette") {
            vig.setValue(result, forKey: kCIInputImageKey)
            vig.setValue(clip.adjustment.vignette, forKey: kCIInputIntensityKey)
            vig.setValue(1.5, forKey: kCIInputRadiusKey)
            if let out = vig.outputImage { result = out }
        }

        if let recipe = clip.customFilterRecipe {
            if let c = CIFilter(name: "CIColorControls") {
                c.setValue(result, forKey: kCIInputImageKey)
                c.setValue(recipe.brightness, forKey: kCIInputBrightnessKey)
                c.setValue(recipe.contrast, forKey: kCIInputContrastKey)
                c.setValue(recipe.saturation, forKey: kCIInputSaturationKey)
                if let out = c.outputImage { result = out }
            }
            if abs(recipe.temperature - 6500.0) > 50, let t = CIFilter(name: "CITemperatureAndTint") {
                t.setValue(result, forKey: kCIInputImageKey)
                t.setValue(CIVector(x: CGFloat(recipe.temperature), y: 0), forKey: "inputNeutral")
                t.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
                if let out = t.outputImage { result = out }
            }
            if recipe.vignette > 0.05, let v = CIFilter(name: "CIVignette") {
                v.setValue(result, forKey: kCIInputImageKey)
                v.setValue(recipe.vignette, forKey: kCIInputIntensityKey)
                v.setValue(1.5, forKey: kCIInputRadiusKey)
                if let out = v.outputImage { result = out }
            }
            if let filterName = recipe.ciFilter, let fx = CIFilter(name: filterName) {
                fx.setValue(result, forKey: kCIInputImageKey)
                if filterName == "CIVibrance" { fx.setValue(0.85, forKey: "inputAmount") }
                if let out = fx.outputImage { result = out }
            }
        } else if let filterName = clip.filter.ciFilterName, let fx = CIFilter(name: filterName) {
            fx.setValue(result, forKey: kCIInputImageKey)
            if filterName == "CIVibrance" {
                fx.setValue(0.85, forKey: "inputAmount")
            }
            if let out = fx.outputImage { result = out }
        }

        switch clip.effect {
        case .none:
            break
        case .bloom:
            if let f = CIFilter(name: "CIBloom") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(12.0, forKey: kCIInputRadiusKey)
                f.setValue(0.8, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { result = out }
            }
        case .zoomBlur:
            if let f = CIFilter(name: "CIZoomBlur") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
                f.setValue(12.0, forKey: "inputAmount")
                if let out = f.outputImage { result = out }
            }
        case .pixelate:
            if let f = CIFilter(name: "CIPixellate") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(18.0, forKey: kCIInputScaleKey)
                if let out = f.outputImage { result = out }
            }
        case .comic:
            if let f = CIFilter(name: "CIComicEffect") {
                f.setValue(result, forKey: kCIInputImageKey)
                if let out = f.outputImage { result = out }
            }
        case .halftone:
            if let f = CIFilter(name: "CICMYKHalftone") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(8.0, forKey: kCIInputWidthKey)
                if let out = f.outputImage { result = out }
            }
        case .crystal:
            if let f = CIFilter(name: "CICrystallize") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(18.0, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { result = out }
            }
        case .edges:
            if let f = CIFilter(name: "CIEdges") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(4.0, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { result = out }
            }
        case .thermal:
            if let f = CIFilter(name: "CIFalseColor") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(CIColor(red: 0.1, green: 0.0, blue: 0.6), forKey: "inputColor0")
                f.setValue(CIColor(red: 1.0, green: 0.85, blue: 0.1), forKey: "inputColor1")
                if let out = f.outputImage { result = out }
            }
        case .kaleidoscope:
            if let f = CIFilter(name: "CIKaleidoscope") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(6, forKey: "inputCount")
                f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
                if let out = f.outputImage { result = out }
            }
        case .motionBlur:
            if let f = CIFilter(name: "CIMotionBlur") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(20.0, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { result = out }
            }
        case .twirl:
            if let f = CIFilter(name: "CITwirlDistortion") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
                f.setValue(min(extent.width, extent.height) * 0.4, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { result = out }
            }
        case .vhs:
            if let f = CIFilter(name: "CIColorPosterize") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(6.0, forKey: "inputLevels")
                if let out = f.outputImage { result = out }
            }
        case .invert:
            if let f = CIFilter(name: "CIColorInvert") {
                f.setValue(result, forKey: kCIInputImageKey)
                if let out = f.outputImage { result = out }
            }
        case .pointillize:
            if let f = CIFilter(name: "CIPointillize") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(14.0, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { result = out }
            }
        case .spotlight:
            if let f = CIFilter(name: "CISpotLight") {
                f.setValue(result, forKey: kCIInputImageKey)
                if let out = f.outputImage { result = out }
            }
        case .glowVignette:
            if let f = CIFilter(name: "CIGloom") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(10.0, forKey: kCIInputRadiusKey)
                f.setValue(0.8, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { result = out }
            }
        case .sepia:
            if let f = CIFilter(name: "CISepiaTone") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(0.9, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { result = out }
            }
        case .xray:
            if let f = CIFilter(name: "CIXRay") {
                f.setValue(result, forKey: kCIInputImageKey)
                if let out = f.outputImage { result = out }
            }
        case .bump:
            if let f = CIFilter(name: "CIBumpDistortion") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
                f.setValue(min(extent.width, extent.height) * 0.45, forKey: kCIInputRadiusKey)
                f.setValue(0.6, forKey: kCIInputScaleKey)
                if let out = f.outputImage { result = out }
            }
        case .kaleido12:
            if let f = CIFilter(name: "CIKaleidoscope") {
                f.setValue(result, forKey: kCIInputImageKey)
                f.setValue(12, forKey: "inputCount")
                f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
                if let out = f.outputImage { result = out }
            }
        case .rgbSplit:
            let shifted = result.transformed(by: CGAffineTransform(translationX: 12, y: 0))
            if let f = CIFilter(name: "CIAdditionCompositing") {
                f.setValue(shifted, forKey: kCIInputImageKey)
                f.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let out = f.outputImage { result = out }
            }
        }

        return result
    }

    func exportProject(
        _ project: VideoProject,
        resolution: ExportResolution,
        fps: ExportFPS,
        includeWatermark: Bool = false,
        mediaURLProvider: (String) -> URL,
        progressHandler: @escaping @Sendable (Float) -> Void
    ) async throws -> URL {
        let (composition, videoComposition, audioMix) = try await buildComposition(
            for: project,
            mediaURLProvider: mediaURLProvider,
            includeOverlaysForExport: true,
            exportResolution: resolution,
            exportFPS: fps,
            includeWatermark: includeWatermark
        )

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VcCut_\(UUID().uuidString.prefix(8)).mp4")

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "VcCut", code: -2, userInfo: [NSLocalizedDescriptionKey: "Export session unavailable"])
        }
        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.videoComposition = videoComposition
        session.audioMix = audioMix
        session.shouldOptimizeForNetworkUse = true

        let progressTask = Task {
            while !Task.isCancelled && session.status == .exporting {
                progressHandler(session.progress)
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }

        await session.export()
        progressTask.cancel()

        if session.status == .completed {
            progressHandler(1.0)
            return outputURL
        } else {
            throw session.error ?? NSError(domain: "VcCut", code: -3, userInfo: [NSLocalizedDescriptionKey: "Export failed"])
        }
    }
}
