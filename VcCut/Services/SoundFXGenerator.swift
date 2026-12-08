import Foundation
import AVFAudio

enum SoundFXType: String, CaseIterable, Identifiable {
    case pop = "Pop"
    case whoosh = "Whoosh"
    case boom = "Boom"
    case ding = "Ding"
    case glitch = "Glitch"
    case laser = "Laser"
    case snap = "Snap"
    case bass = "Bass Drop"
    case sweep = "Riser"
    case zap = "Zap"

    var id: String { rawValue }

    var duration: Double {
        switch self {
        case .pop, .snap: return 0.25
        case .whoosh, .sweep: return 0.65
        case .boom, .bass: return 0.95
        case .ding: return 0.7
        case .glitch, .zap: return 0.35
        case .laser: return 0.45
        }
    }
}

enum SoundFXGenerator {
    static func generate(_ type: SoundFXType, to url: URL) throws -> Double {
        let sampleRate: Double = 44100
        let duration = type.duration
        let frameCount = AVAudioFrameCount(sampleRate * duration)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channelData = buffer.floatChannelData?[0] else {
            throw NSError(domain: "VcCut", code: -30, userInfo: [NSLocalizedDescriptionKey: "Audio buffer unavailable"])
        }

        buffer.frameLength = frameCount
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let norm = t / duration
            var sample: Double = 0

            switch type {
            case .pop:
                sample = sin(2.0 * .pi * (220.0 + 680.0 * norm) * t) * sin(.pi * norm) * 0.7
            case .whoosh:
                sample = Double.random(in: -1...1) * sin(.pi * norm) * 0.55
            case .boom:
                sample = sin(2.0 * .pi * (140.0 * exp(-4.0 * norm) + 35.0) * t) * exp(-3.5 * norm) * 0.9
            case .ding:
                sample = (sin(2.0 * .pi * 880.0 * t) + 0.5 * sin(2.0 * .pi * 1760.0 * t)) * exp(-5.0 * norm) * 0.5
            case .glitch:
                let sq = sin(2.0 * .pi * (i % 400 < 200 ? 1200.0 : 320.0) * t)
                sample = (sq > 0 ? 0.5 : -0.5) * (1.0 - norm)
            case .laser:
                sample = sin(2.0 * .pi * (1600.0 * exp(-3.0 * norm) + 120.0) * t) * (1.0 - norm) * 0.7
            case .snap:
                sample = Double.random(in: -1...1) * exp(-18.0 * norm) * 0.85
            case .bass:
                sample = sin(2.0 * .pi * (95.0 * exp(-2.5 * norm) + 28.0) * t) * (1.0 - norm) * 0.95
            case .sweep:
                sample = sin(2.0 * .pi * (150.0 + 1400.0 * norm * norm) * t) * norm * 0.6
            case .zap:
                sample = sin(2.0 * .pi * (900.0 * (1.0 - norm) + 180.0) * t) * sin(.pi * norm) * 0.65
            }
            channelData[i] = Float(sample)
        }

        let audioFile = try AVAudioFile(forWriting: url, settings: format.settings)
        try audioFile.write(from: buffer)
        return duration
    }
}
