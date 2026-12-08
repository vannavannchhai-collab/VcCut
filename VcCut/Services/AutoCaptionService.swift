import Foundation
import Speech
import AVFoundation

enum AutoCaptionService {
    static func generateCaptions(from videoURL: URL, offsetTime: Double) async throws -> [TextOverlay] {
        let authStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard authStatus == .authorized else {
            throw NSError(domain: "VcCut", code: -20, userInfo: [NSLocalizedDescriptionKey: "Speech recognition permission denied"])
        }

        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw NSError(domain: "VcCut", code: -21, userInfo: [NSLocalizedDescriptionKey: "Speech recognizer unavailable"])
        }

        // Extract audio to m4a for recognition
        let audioURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        let asset = AVURLAsset(url: videoURL)
        if let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) {
            export.outputURL = audioURL
            export.outputFileType = .m4a
            await export.export()
        }

        let request = SFSpeechURLRecognitionRequest(url: FileManager.default.fileExists(atPath: audioURL.path) ? audioURL : videoURL)
        request.shouldReportPartialResults = false

        return try await withCheckedThrowingContinuation { continuation in
            recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let result, result.isFinal else { return }

                var overlays: [TextOverlay] = []
                let segments = result.bestTranscription.segments
                var currentWords: [String] = []
                var chunkStart: Double = 0
                var chunkEnd: Double = 0

                for seg in segments {
                    if currentWords.isEmpty { chunkStart = seg.timestamp }
                    currentWords.append(seg.substring)
                    chunkEnd = seg.timestamp + seg.duration
                    if currentWords.count >= 4 {
                        overlays.append(TextOverlay(
                            text: currentWords.joined(separator: " "),
                            startTime: offsetTime + chunkStart,
                            duration: max(0.8, chunkEnd - chunkStart),
                            positionX: 0.5,
                            positionY: 0.78,
                            fontSize: 30,
                            fontStyle: .rounded,
                            colorHex: "#FFFFFF",
                            backgroundHex: "#000000"
                        ))
                        currentWords = []
                    }
                }
                if !currentWords.isEmpty {
                    overlays.append(TextOverlay(
                        text: currentWords.joined(separator: " "),
                        startTime: offsetTime + chunkStart,
                        duration: max(0.8, chunkEnd - chunkStart),
                        positionX: 0.5,
                        positionY: 0.78,
                        fontSize: 30,
                        fontStyle: .rounded,
                        colorHex: "#FFFFFF",
                        backgroundHex: "#000000"
                    ))
                }
                continuation.resume(returning: overlays)
            }
        }
    }
}
