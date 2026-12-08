import Foundation
import AVFoundation
import CoreImage
import UIKit
import SwiftUI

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

final class VideoCompositionEngine: @unchecked Sendable {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    func buildComposition(
        for project: VideoProject,
        mediaURLProvider: (String) -> URL,
        includeOverlaysForExport: Bool = false,
        exportResolution: ExportResolution = .p1080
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
                    audioInputParams.append(params)
                }

                let finalRange = CMTimeRange(start: currentCursor, duration: scaledDuration)
                clipMetadataRanges.append((finalRange, clip))
                currentCursor = CMTimeAdd(currentCursor, scaledDuration)
            }
        }

        // Mix external audio tracks
        for extraAudio in project.audioClips {
            let url = mediaURLProvider(extraAudio.fileName)
            let asset = AVURLAsset(url: url)
            if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first,
               let bgTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let dur = CMTime(seconds: min(extraAudio.duration, max(0.1, project.totalDuration - extraAudio.startTime)), preferredTimescale: 600)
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

        let videoComposition = AVMutableVideoComposition(asset: composition) { request in
            var outputImage = request.sourceImage.clampedToExtent()
            let requestTime = request.compositionTime

            if let matched = clipMetadataRanges.first(where: { $0.0.containsTime(requestTime) })?.1 {
                outputImage = self.applyFilters(to: outputImage, clip: matched)
            }

            // Fit into target renderSize
            let sourceExtent = request.sourceImage.extent
            let scaleX = renderSize.width / max(1, sourceExtent.width)
            let scaleY = renderSize.height / max(1, sourceExtent.height)
            let scale = min(scaleX, scaleY)
            let tx = (renderSize.width - sourceExtent.width * scale) / 2.0
            let ty = (renderSize.height - sourceExtent.height * scale) / 2.0

            let transform = CGAffineTransform(translationX: -sourceExtent.origin.x, y: -sourceExtent.origin.y)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: tx / scale, y: ty / scale)

            let scaled = outputImage.transformed(by: transform)
            let bg = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: renderSize))
            let composited = scaled.composited(over: bg).cropped(to: CGRect(origin: .zero, size: renderSize))
            request.finish(with: composited, context: self.ciContext)
        }
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        if includeOverlaysForExport && (!project.textOverlays.isEmpty || !project.stickers.isEmpty) {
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
                    textLayer.backgroundColor = UIColor(Color(hex: bgHex)).withAlphaComponent(0.6).cgColor
                    textLayer.cornerRadius = 8
                }
                let width = renderSize.width * 0.8
                let height = CGFloat(overlay.fontSize * 1.8) * exportResolution.scaleFactor
                let x = CGFloat(overlay.positionX) * renderSize.width - width / 2
                let y = (1.0 - CGFloat(overlay.positionY)) * renderSize.height - height / 2
                textLayer.frame = CGRect(x: x, y: y, width: width, height: height)
                textLayer.opacity = 0
                textLayer.beginTime = AVCoreAnimationBeginTimeAtZero + overlay.startTime
                textLayer.duration = overlay.duration

                let anim = CABasicAnimation(keyPath: "opacity")
                anim.fromValue = 1.0
                anim.toValue = 1.0
                anim.beginTime = AVCoreAnimationBeginTimeAtZero + overlay.startTime
                anim.duration = overlay.duration
                anim.isRemovedOnCompletion = false
                textLayer.add(anim, forKey: "show")

                parentLayer.addSublayer(textLayer)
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

    private func applyFilters(to image: CIImage, clip: TrackClip) -> CIImage {
        var result = image

        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(result, forKey: kCIInputImageKey)
            controls.setValue(clip.adjustment.brightness, forKey: kCIInputBrightnessKey)
            controls.setValue(clip.adjustment.contrast, forKey: kCIInputContrastKey)
            controls.setValue(clip.adjustment.saturation, forKey: kCIInputSaturationKey)
            if let out = controls.outputImage {
                result = out
            }
        }

        if let filterName = clip.filter.ciFilterName, let fx = CIFilter(name: filterName) {
            fx.setValue(result, forKey: kCIInputImageKey)
            if filterName == "CIVibrance" {
                fx.setValue(0.8, forKey: "inputAmount")
            }
            if let out = fx.outputImage {
                result = out
            }
        }
        return result
    }

    func exportProject(
        _ project: VideoProject,
        resolution: ExportResolution,
        mediaURLProvider: (String) -> URL,
        progressHandler: @escaping (Float) -> Void
    ) async throws -> URL {
        let (composition, videoComposition, audioMix) = try await buildComposition(
            for: project,
            mediaURLProvider: mediaURLProvider,
            includeOverlaysForExport: true,
            exportResolution: resolution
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
