import Foundation
import AVFAudio

@MainActor
final class VoiceoverRecorder: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var recordingDuration: Double = 0
    @Published var permissionDenied = false

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var currentFileName: String?

    func startRecording(to url: URL, fileName: String) {
        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !granted {
                    self.permissionDenied = true
                    return
                }
                do {
                    try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                    try session.setActive(true)
                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 44100,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                    ]
                    let rec = try AVAudioRecorder(url: url, settings: settings)
                    rec.record()
                    self.recorder = rec
                    self.currentFileName = fileName
                    self.recordingDuration = 0
                    self.isRecording = true
                    self.timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                        Task { @MainActor [weak self] in
                            self?.recordingDuration += 0.1
                        }
                    }
                } catch {
                    print("Voiceover start error: \(error)")
                }
            }
        }
    }

    func stopRecording() -> (fileName: String, duration: Double)? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        guard let name = currentFileName, recordingDuration > 0.2 else { return nil }
        let dur = recordingDuration
        currentFileName = nil
        recordingDuration = 0
        return (name, dur)
    }
}
