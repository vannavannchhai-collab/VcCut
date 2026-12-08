import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import AVFoundation

struct ToolPanels: View {
    @ObservedObject var viewModel: EditorViewModel
    @StateObject private var recorder = VoiceoverRecorder()
    @State private var audioVideoItem: PhotosPickerItem?

    var body: some View {
        Group {
            switch viewModel.activeToolTab {
            case .edit: editPanel
            case .audio: audioPanel
            case .text: textPanel
            case .effects: effectsPanel
            case .filters: filtersPanel
            case .adjust: adjustPanel
            case .canvas: canvasPanel
            case .draw: drawPanel
            case .stickers: stickersPanel
            }
        }
        .frame(height: 118)
        .frame(maxWidth: .infinity)
        .background(Color(hex: "#161620"))
        .fileImporter(
            isPresented: $viewModel.showAudioImporter,
            allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav, .aiff],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                handleImportedAudioURL(url)
            case .failure(let error):
                viewModel.statusBanner = "Import failed: \(error.localizedDescription)"
            }
        }
    }

    private func handleImportedAudioURL(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let safeName = "audio_\(UUID().uuidString.prefix(8)).\(ext)"
        let dest = viewModel.store.mediaURL(for: safeName)
        let title = url.deletingPathExtension().lastPathComponent

        var coordError: NSError?
        var copySuccess = false
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { newURL in
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: newURL, to: dest)
                copySuccess = true
            } catch {
                viewModel.statusBanner = "Copy error: \(error.localizedDescription)"
            }
        }

        if let coordError {
            viewModel.statusBanner = "File error: \(coordError.localizedDescription)"
            return
        }
        guard copySuccess else { return }

        Task {
            let asset = AVURLAsset(url: dest)
            let loaded = (try? await asset.load(.duration).seconds) ?? 10.0
            let dur = (loaded.isFinite && loaded > 0.2) ? loaded : 10.0
            viewModel.addAudioClip(title: title, fileName: safeName, duration: dur)
        }
    }

    private var editPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                toolButton("Magic Mix", icon: "dice.fill") { viewModel.applyMagicMix() }
                toolButton("Split", icon: "scissors") { viewModel.splitSelectedClipAtPlayhead() }
                toolButton("Freeze", icon: "snowflake") {
                    Task { await viewModel.freezeSelectedClipAtPlayhead() }
                }
                if let clip = viewModel.selectedClip {
                    toolButton(clip.removeBackground ? "BG On" : "Cutout", icon: "person.crop.rectangle") {
                        viewModel.updateSelectedClip { $0.removeBackground.toggle() }
                    }
                    toolButton(clip.chromaKeyGreen ? "Key On" : "GreenKey", icon: "eyedropper") {
                        viewModel.updateSelectedClip { $0.chromaKeyGreen.toggle() }
                    }
                }
                toolButton("Duplicate", icon: "plus.square.on.square") { viewModel.duplicateSelectedClip() }
                toolButton("Rotate", icon: "rotate.right") {
                    viewModel.updateSelectedClip { $0.rotationDegrees = ($0.rotationDegrees + 90) % 360 }
                }
                toolButton("Mirror", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                    viewModel.updateSelectedClip { $0.isFlippedHorizontal.toggle() }
                }
                toolButton("Move <", icon: "arrow.left") { viewModel.moveSelectedClip(offset: -1) }
                toolButton("Move >", icon: "arrow.right") { viewModel.moveSelectedClip(offset: 1) }
                toolButton("Delete", icon: "trash") { viewModel.deleteSelectedClip() }

                if let clip = viewModel.selectedClip {
                    Menu {
                        Button("Slow-Mo (0.5x)") { viewModel.updateSelectedClip { $0.speed = 0.5 } }
                        Button("Normal (1.0x)") { viewModel.updateSelectedClip { $0.speed = 1.0 } }
                        Button("Fast (1.5x)") { viewModel.updateSelectedClip { $0.speed = 1.5 } }
                        Button("Hyper (3.0x)") { viewModel.updateSelectedClip { $0.speed = 3.0 } }
                    } label: {
                        toolBadge("Speed \(String(format: "%.1fx", clip.speed))", icon: "speedometer")
                    }

                    VStack(spacing: 4) {
                        Text("Trim In \(String(format: "%.1fs", clip.trimStart))")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.trimStart },
                                set: { val in
                                    viewModel.updateSelectedClip {
                                        $0.trimStart = min(val, $0.trimEnd - 0.3)
                                    }
                                }
                            ),
                            in: 0...max(0.5, clip.sourceDuration - 0.3)
                        )
                        .frame(width: 100)
                    }
                    VStack(spacing: 4) {
                        Text("Trim Out \(String(format: "%.1fs", clip.trimEnd))")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.trimEnd },
                                set: { val in
                                    viewModel.updateSelectedClip {
                                        $0.trimEnd = max(val, $0.trimStart + 0.3)
                                    }
                                }
                            ),
                            in: 0.3...max(0.5, clip.sourceDuration)
                        )
                        .frame(width: 100)
                    }
                    VStack(spacing: 4) {
                        Text("Opacity \(Int(clip.opacity * 100))%")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.opacity },
                                set: { val in viewModel.updateSelectedClip { $0.opacity = val } }
                            ),
                            in: 0.1...1.0
                        )
                        .frame(width: 100)
                    }
                    toolButton(clip.isMuted ? "Unmute" : "Mute", icon: clip.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                        viewModel.updateSelectedClip { $0.isMuted.toggle() }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var audioPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                toolButton("Files", icon: "folder.badge.plus") {
                    viewModel.showAudioImporter = true
                }

                PhotosPicker(selection: $audioVideoItem, matching: .videos) {
                    VStack(spacing: 6) {
                        Image(systemName: "waveform.and.magnifyingglass")
                            .font(.system(size: 18))
                            .frame(width: 40, height: 40)
                            .background(Color(hex: "#252535"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("Extract")
                            .font(.caption2)
                    }
                    .foregroundColor(.white)
                }
                .onChange(of: audioVideoItem) { item in
                    guard let item else { return }
                    Task {
                        if let movie = try? await item.loadTransferable(type: VideoTransferable.self) {
                            let fileName = "ext_\(UUID().uuidString.prefix(8)).mov"
                            let dest = viewModel.store.mediaURL(for: fileName)
                            try? FileManager.default.copyItem(at: movie.url, to: dest)
                            let asset = AVURLAsset(url: dest)
                            let loaded = (try? await asset.load(.duration).seconds) ?? 10.0
                            let dur = (loaded.isFinite && loaded > 0.2) ? loaded : 10.0
                            viewModel.addAudioClip(title: "Extracted", fileName: fileName, duration: dur)
                        }
                        audioVideoItem = nil
                    }
                }

                Menu {
                    ForEach(SoundFXType.allCases) { sfx in
                        Button(sfx.rawValue) {
                            viewModel.addBuiltInSFX(sfx)
                        }
                    }
                } label: {
                    toolBadge("SFX", icon: "speaker.wave.3.fill")
                }

                Button {
                    if recorder.isRecording {
                        if let res = recorder.stopRecording() {
                            viewModel.addAudioClip(title: "Voiceover", fileName: res.fileName, duration: res.duration, isVoiceover: true)
                        }
                    } else {
                        let name = "vo_\(UUID().uuidString.prefix(6)).m4a"
                        let url = viewModel.store.mediaURL(for: name)
                        recorder.startRecording(to: url, fileName: name)
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: recorder.isRecording ? "stop.circle.fill" : "mic.fill")
                            .font(.system(size: 18))
                            .frame(width: 40, height: 40)
                            .background(recorder.isRecording ? Color.red : Color(hex: "#252535"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(recorder.isRecording ? String(format: "%.1fs", recorder.recordingDuration) : "Record")
                            .font(.caption2)
                    }
                    .foregroundColor(.white)
                }

                if let clip = viewModel.selectedClip {
                    VStack(spacing: 4) {
                        Text("Volume \(Int(clip.volume * 100))%")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { Double(clip.volume) },
                                set: { val in viewModel.updateSelectedClip { $0.volume = Float(val) } }
                            ),
                            in: 0...1
                        )
                        .frame(width: 110)
                    }
                    VStack(spacing: 4) {
                        Text("Fade In \(String(format: "%.1fs", clip.fadeInDuration))")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.fadeInDuration },
                                set: { val in viewModel.updateSelectedClip { $0.fadeInDuration = val } }
                            ),
                            in: 0...3.0,
                            step: 0.5
                        )
                        .frame(width: 100)
                    }
                    VStack(spacing: 4) {
                        Text("Fade Out \(String(format: "%.1fs", clip.fadeOutDuration))")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.fadeOutDuration },
                                set: { val in viewModel.updateSelectedClip { $0.fadeOutDuration = val } }
                            ),
                            in: 0...3.0,
                            step: 0.5
                        )
                        .frame(width: 100)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var textPanel: some View {
        VStack(spacing: 8) {
            if let selected = viewModel.selectedTextOverlay {
                HStack(spacing: 8) {
                    TextField("Overlay text", text: Binding(
                        get: { selected.text },
                        set: { newText in
                            var updated = selected
                            updated.text = newText
                            viewModel.updateTextOverlay(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 130)

                    Menu {
                        ForEach(TextFontStyle.allCases) { style in
                            Button(style.rawValue) {
                                var updated = selected
                                updated.fontStyle = style
                                viewModel.updateTextOverlay(updated)
                            }
                        }
                    } label: {
                        Text(selected.fontStyle.rawValue)
                            .font(.caption.bold())
                            .padding(6)
                            .background(Color(hex: "#252535"))
                            .cornerRadius(6)
                    }

                    Button {
                        var updated = selected
                        updated.backgroundHex = (selected.backgroundHex == nil) ? "#000000" : nil
                        viewModel.updateTextOverlay(updated)
                    } label: {
                        Text(selected.backgroundHex == nil ? "No BG" : "BG")
                            .font(.caption2.bold())
                            .padding(6)
                            .background(selected.backgroundHex == nil ? Color(hex: "#252535") : Color(hex: "#00F0FF"))
                            .foregroundColor(selected.backgroundHex == nil ? .white : .black)
                            .cornerRadius(6)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(["#FFFFFF", "#00F0FF", "#FFEAA7", "#FF7675", "#55EFC4", "#A29BFE", "#FD79A8", "#000000"], id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().stroke(.white, lineWidth: selected.colorHex == hex ? 2 : 0))
                                    .onTapGesture {
                                        var updated = selected
                                        updated.colorHex = hex
                                        viewModel.updateTextOverlay(updated)
                                    }
                            }
                        }
                    }
                    .frame(maxWidth: 100)

                    Button(role: .destructive) {
                        viewModel.deleteTextOverlay(selected.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                }
                .padding(.horizontal, 12)

                HStack(spacing: 12) {
                    Text("Size \(Int(selected.fontSize))")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    Slider(value: Binding(
                        get: { selected.fontSize },
                        set: { v in
                            var updated = selected
                            updated.fontSize = v
                            viewModel.updateTextOverlay(updated)
                        }
                    ), in: 20...72)
                    .frame(width: 100)

                    Text("Dur \(String(format: "%.1fs", selected.duration))")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    Slider(value: Binding(
                        get: { selected.duration },
                        set: { v in
                            var updated = selected
                            updated.duration = v
                            viewModel.updateTextOverlay(updated)
                        }
                    ), in: 0.5...max(1.0, viewModel.project.totalDuration))
                    .frame(width: 100)
                }
                .padding(.horizontal, 12)
            } else {
                HStack(spacing: 16) {
                    Button {
                        viewModel.addTextOverlay("VcCut Pro")
                    } label: {
                        Label("Add Text", systemImage: "plus.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundColor(Color(hex: "#00F0FF"))
                    }

                    Menu {
                        ForEach(PresetCatalog.textTemplates) { tmpl in
                            Button(tmpl.title) {
                                viewModel.addTextOverlay(tmpl.sampleText, fontStyle: tmpl.fontStyle, colorHex: tmpl.colorHex, bgHex: tmpl.backgroundHex)
                            }
                        }
                    } label: {
                        Label("Templates", systemImage: "text.badge.star")
                            .font(.subheadline.bold())
                            .foregroundColor(Color(hex: "#FFEAA7"))
                    }

                    Button {
                        Task { await viewModel.generateAutoCaptionsForSelectedClip() }
                    } label: {
                        Label("Auto Cap", systemImage: "captions.bubble.fill")
                            .font(.subheadline.bold())
                            .foregroundColor(Color(hex: "#55EFC4"))
                    }
                }
            }
        }
    }

    private var effectsPanel: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("Motion:")
                    .font(.caption2.bold())
                    .foregroundColor(.gray)
                ForEach(MotionFXPreset.allCases) { mfx in
                    let active = viewModel.selectedClip?.motionFX == mfx
                    Button {
                        viewModel.updateSelectedClip { $0.motionFX = mfx }
                    } label: {
                        Text(mfx.rawValue)
                            .font(.caption2.bold())
                            .foregroundColor(active ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(active ? Color(hex: "#00F0FF") : Color(hex: "#252535"))
                            .clipShape(Capsule())
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(VideoEffectPreset.allCases) { fx in
                        let isSelected = viewModel.selectedClip?.effect == fx
                        Button {
                            viewModel.updateSelectedClip { $0.effect = fx }
                        } label: {
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isSelected ? Color(hex: "#A29BFE") : Color(hex: "#252535"))
                                    .frame(width: 52, height: 42)
                                    .overlay(
                                        Image(systemName: fx == .none ? "nosign" : "sparkles")
                                            .foregroundColor(isSelected ? .black : .white)
                                    )
                                Text(fx.rawValue)
                                    .font(.caption2)
                                    .foregroundColor(.white)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var filtersPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                ForEach(PresetCatalog.filters) { recipe in
                    let isSelected = viewModel.selectedClip?.customFilterRecipe?.name == recipe.name
                    Button {
                        viewModel.updateSelectedClip {
                            $0.customFilterRecipe = (recipe.name == "Original") ? nil : recipe
                            $0.filter = .none
                        }
                    } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSelected ? Color(hex: "#00F0FF") : Color(hex: "#252535"))
                                .frame(width: 56, height: 50)
                                .overlay(
                                    Text(String(recipe.name.prefix(4)))
                                        .font(.caption2.bold())
                                        .foregroundColor(isSelected ? .black : .white)
                                )
                            Text(recipe.name)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .frame(width: 60)
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var adjustPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                if let clip = viewModel.selectedClip {
                    adjustSlider("Brightness", value: Binding(
                        get: { clip.adjustment.brightness },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.brightness = v } }
                    ), range: -0.4...0.4)

                    adjustSlider("Contrast", value: Binding(
                        get: { clip.adjustment.contrast },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.contrast = v } }
                    ), range: 0.5...1.6)

                    adjustSlider("Saturation", value: Binding(
                        get: { clip.adjustment.saturation },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.saturation = v } }
                    ), range: 0.0...2.0)

                    adjustSlider("Exposure", value: Binding(
                        get: { clip.adjustment.exposure },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.exposure = v } }
                    ), range: -1.5...1.5)

                    adjustSlider("Sharpen", value: Binding(
                        get: { clip.adjustment.sharpen },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.sharpen = v } }
                    ), range: 0.0...1.5)

                    adjustSlider("Temp", value: Binding(
                        get: { clip.adjustment.temperature },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.temperature = v } }
                    ), range: 3500...9500)

                    adjustSlider("Vignette", value: Binding(
                        get: { clip.adjustment.vignette },
                        set: { v in viewModel.updateSelectedClip { $0.adjustment.vignette = v } }
                    ), range: 0.0...2.0)

                    toolButton("Reset", icon: "arrow.counterclockwise") {
                        viewModel.updateSelectedClip { $0.adjustment = ColorAdjustment() }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func adjustSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.white)
            Slider(value: value, in: range)
                .frame(width: 100)
        }
    }

    private var canvasPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ForEach(AspectRatioPreset.allCases) { preset in
                    let active = viewModel.project.aspectRatio == preset
                    Button {
                        viewModel.setAspectRatio(preset)
                    } label: {
                        Text(preset.rawValue)
                            .font(.caption.bold())
                            .foregroundColor(active ? .black : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? Color(hex: "#00F0FF") : Color(hex: "#252535"))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach(CanvasBackgroundStyle.allCases) { bg in
                    let active = viewModel.project.backgroundStyle == bg
                    Button {
                        viewModel.setBackgroundStyle(bg)
                    } label: {
                        Text(bg.rawValue)
                            .font(.caption2.bold())
                            .foregroundColor(active ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(active ? Color(hex: "#A29BFE") : Color(hex: "#252535"))
                            .clipShape(Capsule())
                    }
                }
                Divider().frame(height: 16)
                ForEach(CanvasFrameStyle.allCases) { fr in
                    let active = viewModel.project.frameStyle == fr
                    Button {
                        viewModel.setFrameStyle(fr)
                    } label: {
                        Text(fr.rawValue)
                            .font(.caption2.bold())
                            .foregroundColor(active ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(active ? Color(hex: "#FFEAA7") : Color(hex: "#252535"))
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private var drawPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(["#00F0FF", "#FF3B30", "#FFEAA7", "#55EFC4", "#A29BFE", "#FFFFFF"], id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().stroke(.white, lineWidth: viewModel.activeBrushColorHex == hex ? 2.5 : 0))
                        .onTapGesture { viewModel.activeBrushColorHex = hex }
                }
                Spacer()
                Button("Undo") { viewModel.undoLastDrawing() }
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(hex: "#252535"))
                    .clipShape(Capsule())
                Button("Clear", role: .destructive) { viewModel.clearDrawings() }
                    .font(.caption.bold())
            }
            .padding(.horizontal, 16)

            HStack {
                Text("Brush Size: \(Int(viewModel.activeBrushWidth))")
                    .font(.caption2)
                    .foregroundColor(.gray)
                Slider(value: $viewModel.activeBrushWidth, in: 2...24)
                Text("Draw directly on video!")
                    .font(.caption2)
                    .foregroundColor(Color(hex: "#00F0FF"))
            }
            .padding(.horizontal, 16)
        }
    }

    private var stickersPanel: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(PresetCatalog.stickers.enumerated()), id: \.offset) { _, emoji in
                        Button {
                            viewModel.addSticker(emoji)
                        } label: {
                            Text(emoji)
                                .font(.system(size: 30))
                                .padding(6)
                                .background(Color(hex: "#252535"))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            if let selected = viewModel.selectedStickerOverlay {
                HStack {
                    Text("Selected: \(selected.symbol) (Drag or pinch on video)")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    Button("Delete", role: .destructive) {
                        viewModel.deleteSticker(selected.id)
                    }
                    .font(.caption2.bold())
                }
            }
        }
    }

    private func toolButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            toolBadge(title, icon: icon)
        }
    }

    private func toolBadge(_ title: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .frame(width: 40, height: 40)
                .background(Color(hex: "#252535"))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(title)
                .font(.caption2)
        }
        .foregroundColor(.white)
    }
}
