import Foundation
import SwiftUI
import AVFoundation
import Combine

@MainActor
final class EditorViewModel: ObservableObject {
    @Published var project: VideoProject
    @Published var player: AVPlayer = AVPlayer()
    @Published var isPlaying: Bool = false
    @Published var currentTime: Double = 0.0
    @Published var selectedClipID: UUID?
    @Published var selectedTextID: UUID?
    @Published var selectedStickerID: UUID?
    @Published var activeToolTab: EditorToolTab = .edit
    @Published var timelineScale: CGFloat = 48.0
    @Published var showExportSheet: Bool = false
    @Published var showMediaPicker: Bool = false
    @Published var showAudioImporter: Bool = false
    @Published var isFullscreenPreview: Bool = false
    @Published var isRebuildingPlayer: Bool = false
    @Published var isGeneratingCaptions: Bool = false
    @Published var statusBanner: String?
    @Published var activeBrushColorHex: String = "#00F0FF"
    @Published var activeBrushWidth: Double = 6.0

    private var undoStack: [VideoProject] = []
    private var redoStack: [VideoProject] = []
    private var timeObserver: Any?
    private let engine = VideoCompositionEngine()
    let store: ProjectStore

    init(project: VideoProject, store: ProjectStore) {
        self.project = project
        self.store = store
        self.selectedClipID = project.clips.first?.id
        setupTimeObserver()
        Task { await rebuildPlayer() }
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var selectedClip: TrackClip? {
        project.clips.first { $0.id == selectedClipID }
    }

    var selectedTextOverlay: TextOverlay? {
        project.textOverlays.first { $0.id == selectedTextID }
    }

    var selectedStickerOverlay: StickerOverlay? {
        project.stickers.first { $0.id == selectedStickerID }
    }

    private func pushUndo() {
        undoStack.append(project)
        if undoStack.count > 25 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(project)
        project = prev
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func cleanup() {
        player.pause()
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
    }

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 0.03, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let sec = time.seconds
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentTime = sec
                if self.currentTime >= max(0.1, self.project.totalDuration - 0.05) && self.isPlaying {
                    self.player.pause()
                    self.isPlaying = false
                    self.seek(to: 0)
                }
            }
        }
    }

    func togglePlayPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if currentTime >= max(0.1, project.totalDuration - 0.05) {
                seek(to: 0)
            }
            player.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, project.totalDuration))
        currentTime = clamped
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func rebuildPlayer() async {
        guard !project.clips.isEmpty else {
            player.replaceCurrentItem(with: nil)
            return
        }
        isRebuildingPlayer = true
        let wasPlaying = isPlaying
        let savedTime = currentTime
        do {
            let (comp, videoComp, audioMix) = try await engine.buildComposition(
                for: project,
                mediaURLProvider: { store.mediaURL(for: $0) },
                includeOverlaysForExport: false
            )
            let item = AVPlayerItem(asset: comp)
            item.videoComposition = videoComp
            item.audioMix = audioMix
            player.replaceCurrentItem(with: item)
            seek(to: min(savedTime, project.totalDuration))
            if wasPlaying { player.play() }
        } catch {
            print("Rebuild error: \(error)")
        }
        isRebuildingPlayer = false
    }

    func addClips(_ newClips: [TrackClip]) {
        pushUndo()
        project.clips.append(contentsOf: newClips)
        if selectedClipID == nil { selectedClipID = newClips.first?.id }
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func splitSelectedClipAtPlayhead() {
        guard let id = selectedClipID,
              let index = project.clips.firstIndex(where: { $0.id == id }) else { return }

        var offset: Double = 0
        for i in 0..<index { offset += project.clips[i].effectiveDuration }

        let clip = project.clips[index]
        let localTime = currentTime - offset
        guard localTime > 0.25 && localTime < clip.effectiveDuration - 0.25 else { return }

        Haptics.tap(.medium)
        pushUndo()
        let splitSourcePoint = clip.trimStart + localTime * clip.speed

        var firstPart = clip
        firstPart.trimEnd = splitSourcePoint

        var secondPart = clip
        secondPart.id = UUID()
        secondPart.trimStart = splitSourcePoint

        project.clips.remove(at: index)
        project.clips.insert(contentsOf: [firstPart, secondPart], at: index)
        selectedClipID = secondPart.id
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func freezeSelectedClipAtPlayhead() async {
        guard let id = selectedClipID,
              let index = project.clips.firstIndex(where: { $0.id == id }) else { return }

        var offset: Double = 0
        for i in 0..<index { offset += project.clips[i].effectiveDuration }
        let clip = project.clips[index]
        let localTime = max(0, min(clip.effectiveDuration, currentTime - offset))
        let sourceTime = clip.trimStart + localTime * clip.speed

        let url = store.mediaURL(for: clip.mediaFileName)
        guard let img = await ThumbnailGenerator.shared.thumbnail(for: url, at: sourceTime, maxSize: CGSize(width: 1920, height: 1920)),
              let data = img.jpegData(compressionQuality: 0.9) else { return }

        let freezeFile = "freeze_\(UUID().uuidString.prefix(6)).mp4"
        let dest = store.mediaURL(for: freezeFile)
        try? await ImageToVideoConverter.convert(imageData: data, to: dest, duration: 2.0)

        pushUndo()
        let freezeClip = TrackClip(mediaFileName: freezeFile, isPhoto: true, sourceDuration: 2.0, trimEnd: 2.0)
        project.clips.insert(freezeClip, at: index + 1)
        selectedClipID = freezeClip.id
        store.upsert(project)
        await rebuildPlayer()
    }

    func generateAutoCaptionsForSelectedClip() async {
        guard let id = selectedClipID,
              let index = project.clips.firstIndex(where: { $0.id == id }) else { return }
        var offset: Double = 0
        for i in 0..<index { offset += project.clips[i].effectiveDuration }

        isGeneratingCaptions = true
        let url = store.mediaURL(for: project.clips[index].mediaFileName)
        do {
            let captions = try await AutoCaptionService.generateCaptions(from: url, offsetTime: offset)
            if !captions.isEmpty {
                pushUndo()
                project.textOverlays.append(contentsOf: captions)
                store.upsert(project)
                statusBanner = "Added \(captions.count) auto captions"
            } else {
                statusBanner = "No speech detected in clip"
            }
        } catch {
            statusBanner = error.localizedDescription
        }
        isGeneratingCaptions = false
    }

    func addBuiltInSFX(_ type: SoundFXType) {
        let fileName = "sfx_\(type.rawValue.lowercased())_\(UUID().uuidString.prefix(6)).wav"
        let dest = store.mediaURL(for: fileName)
        do {
            let dur = try SoundFXGenerator.generate(type, to: dest)
            addAudioClip(title: "SFX: \(type.rawValue)", fileName: fileName, duration: dur, isVoiceover: false)
        } catch {
            statusBanner = "SFX error: \(error.localizedDescription)"
        }
    }

    func moveSelectedClip(offset: Int) {
        guard let id = selectedClipID,
              let idx = project.clips.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + offset
        guard target >= 0 && target < project.clips.count else { return }
        pushUndo()
        project.clips.swapAt(idx, target)
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func deleteSelectedClip() {
        guard let id = selectedClipID, project.clips.count > 1 else { return }
        pushUndo()
        project.clips.removeAll { $0.id == id }
        selectedClipID = project.clips.first?.id
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func applyMagicMix() {
        updateSelectedClip { clip in
            clip.customFilterRecipe = PresetCatalog.filters.randomElement()
            clip.effect = VideoEffectPreset.allCases.randomElement() ?? .none
            clip.motionFX = MotionFXPreset.allCases.randomElement() ?? .none
            clip.adjustment.brightness = Double.random(in: -0.12...0.12)
            clip.adjustment.contrast = Double.random(in: 0.9...1.35)
            clip.adjustment.saturation = Double.random(in: 0.7...1.5)
            clip.adjustment.temperature = Double.random(in: 4800...8200)
        }
        Haptics.success()
        statusBanner = "Magic Mix applied!"
    }

    func duplicateSelectedClip() {
        guard let id = selectedClipID,
              let index = project.clips.firstIndex(where: { $0.id == id }) else { return }
        pushUndo()
        var copy = project.clips[index]
        copy.id = UUID()
        project.clips.insert(copy, at: index + 1)
        selectedClipID = copy.id
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func updateSelectedClip(_ transform: (inout TrackClip) -> Void, rebuild: Bool = true) {
        guard let id = selectedClipID,
              let index = project.clips.firstIndex(where: { $0.id == id }) else { return }
        pushUndo()
        transform(&project.clips[index])
        store.upsert(project)
        if rebuild {
            Task { await rebuildPlayer() }
        }
    }

    func setAspectRatio(_ ratio: AspectRatioPreset) {
        pushUndo()
        project.aspectRatio = ratio
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func setBackgroundStyle(_ style: CanvasBackgroundStyle) {
        pushUndo()
        project.backgroundStyle = style
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func setFrameStyle(_ style: CanvasFrameStyle) {
        pushUndo()
        project.frameStyle = style
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func addAudioClip(title: String, fileName: String, duration: Double, isVoiceover: Bool = false) {
        pushUndo()
        let audio = AudioClip(
            title: title,
            fileName: fileName,
            startTime: currentTime,
            duration: duration,
            isVoiceover: isVoiceover
        )
        project.audioClips.append(audio)
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func deleteAudioClip(_ id: UUID) {
        pushUndo()
        project.audioClips.removeAll { $0.id == id }
        store.upsert(project)
        Task { await rebuildPlayer() }
    }

    func addTextOverlay(_ text: String = "VcCut Pro", fontStyle: TextFontStyle = .modern, colorHex: String = "#FFFFFF", bgHex: String? = "#000000") {
        pushUndo()
        let overlay = TextOverlay(
            text: text,
            startTime: currentTime,
            duration: min(3.0, max(1.0, project.totalDuration - currentTime)),
            fontStyle: fontStyle,
            colorHex: colorHex,
            backgroundHex: bgHex
        )
        project.textOverlays.append(overlay)
        selectedTextID = overlay.id
        store.upsert(project)
    }

    func updateTextOverlay(_ overlay: TextOverlay) {
        guard let idx = project.textOverlays.firstIndex(where: { $0.id == overlay.id }) else { return }
        project.textOverlays[idx] = overlay
        store.upsert(project)
    }

    func deleteTextOverlay(_ id: UUID) {
        pushUndo()
        project.textOverlays.removeAll { $0.id == id }
        if selectedTextID == id { selectedTextID = nil }
        store.upsert(project)
    }

    func addSticker(_ symbol: String) {
        pushUndo()
        let sticker = StickerOverlay(
            symbol: symbol,
            startTime: currentTime,
            duration: min(3.0, max(1.0, project.totalDuration - currentTime))
        )
        project.stickers.append(sticker)
        selectedStickerID = sticker.id
        store.upsert(project)
    }

    func updateSticker(_ sticker: StickerOverlay) {
        guard let idx = project.stickers.firstIndex(where: { $0.id == sticker.id }) else { return }
        project.stickers[idx] = sticker
        store.upsert(project)
    }

    func addDrawingStroke(_ points: [NormalizedPoint]) {
        guard points.count > 1 else { return }
        pushUndo()
        let stroke = DrawingStroke(
            points: points,
            colorHex: activeBrushColorHex,
            lineWidth: activeBrushWidth,
            startTime: currentTime,
            duration: max(2.0, project.totalDuration - currentTime)
        )
        project.drawings.append(stroke)
        store.upsert(project)
    }

    func undoLastDrawing() {
        guard !project.drawings.isEmpty else { return }
        pushUndo()
        project.drawings.removeLast()
        store.upsert(project)
    }

    func clearDrawings() {
        guard !project.drawings.isEmpty else { return }
        pushUndo()
        project.drawings.removeAll()
        store.upsert(project)
    }

    func deleteSticker(_ id: UUID) {
        pushUndo()
        project.stickers.removeAll { $0.id == id }
        if selectedStickerID == id { selectedStickerID = nil }
        store.upsert(project)
    }
}
