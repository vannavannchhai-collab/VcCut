import SwiftUI
import AVKit

struct EditorView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @StateObject var viewModel: EditorViewModel
    @State private var exportResolution: ExportResolution = .p1080
    @State private var exportFPS: ExportFPS = .fps30
    @State private var activeStrokePoints: [NormalizedPoint] = []

    var body: some View {
        ZStack {
            Color(hex: "#0A0A0F").ignoresSafeArea()

            VStack(spacing: 0) {
                if !viewModel.isFullscreenPreview {
                    topBar
                }
                previewCanvas
                playbackControls
                if !viewModel.isFullscreenPreview {
                    TimelineView(viewModel: viewModel)
                        .frame(height: 185)
                    ToolPanels(viewModel: viewModel)
                    bottomTabBar
                }
            }

            if viewModel.isGeneratingCaptions {
                Color.black.opacity(0.6).ignoresSafeArea()
                ProgressView("Generating Auto Captions...")
                    .padding(24)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .navigationBarBackButtonHidden(true)
        .onDisappear {
            viewModel.cleanup()
        }
        .alert("VcCut", isPresented: Binding(
            get: { viewModel.statusBanner != nil },
            set: { if !$0 { viewModel.statusBanner = nil } }
        )) {
            Button("OK") { viewModel.statusBanner = nil }
        } message: {
            Text(viewModel.statusBanner ?? "")
        }
        .sheet(isPresented: $viewModel.showExportSheet) {
            ExportView(project: viewModel.project, resolution: exportResolution, fps: exportFPS)
                .environmentObject(store)
        }
        .sheet(isPresented: $viewModel.showMediaPicker) {
            MediaPickerView { newClips in
                viewModel.addClips(newClips)
            }
            .environmentObject(store)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.cleanup()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.white)
            }

            Spacer()

            Menu {
                Section("Resolution") {
                    ForEach(ExportResolution.allCases) { res in
                        Button { exportResolution = res } label: {
                            Label(res.rawValue, systemImage: exportResolution == res ? "checkmark" : "")
                        }
                    }
                }
                Section("Frame Rate") {
                    ForEach(ExportFPS.allCases) { f in
                        Button { exportFPS = f } label: {
                            Label(f.label, systemImage: exportFPS == f ? "checkmark" : "")
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(exportResolution.rawValue) • \(exportFPS.rawValue)")
                    Image(systemName: "chevron.down")
                }
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(hex: "#1C1C26"))
                .clipShape(Capsule())
            }

            Button {
                viewModel.showExportSheet = true
            } label: {
                Text("Export")
                    .font(.subheadline.bold())
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color(hex: "#00F0FF"))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var previewCanvas: some View {
        GeometryReader { geo in
            let ratio = viewModel.project.aspectRatio.ratio
            let maxW = geo.size.width - 24
            let maxH = geo.size.height - 10
            let fitW = min(maxW, maxH * ratio)
            let fitH = fitW / ratio

            ZStack {
                VideoPlayer(player: viewModel.player)
                    .disabled(true)
                    .frame(width: fitW, height: fitH)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                ForEach(viewModel.project.textOverlays) { overlay in
                    if viewModel.currentTime >= overlay.startTime &&
                        viewModel.currentTime <= overlay.startTime + overlay.duration {
                        Text(overlay.text)
                            .font(.system(size: overlay.fontSize * 0.5, weight: .bold, design: overlay.fontStyle.design))
                            .foregroundColor(Color(hex: overlay.colorHex))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                overlay.backgroundHex.map { Color(hex: $0).opacity(0.65) } ?? Color.clear
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(viewModel.selectedTextID == overlay.id ? Color(hex: "#00F0FF") : .clear, lineWidth: 1.5)
                            )
                            .position(
                                x: overlay.positionX * fitW,
                                y: overlay.positionY * fitH
                            )
                            .onTapGesture {
                                viewModel.selectedTextID = overlay.id
                                viewModel.activeToolTab = .text
                            }
                            .gesture(
                                DragGesture()
                                    .onChanged { val in
                                        var updated = overlay
                                        updated.positionX = min(0.95, max(0.05, val.location.x / fitW))
                                        updated.positionY = min(0.95, max(0.05, val.location.y / fitH))
                                        viewModel.updateTextOverlay(updated)
                                    }
                            )
                    }
                }

                ForEach(viewModel.project.stickers) { sticker in
                    if viewModel.currentTime >= sticker.startTime &&
                        viewModel.currentTime <= sticker.startTime + sticker.duration {
                        Text(sticker.symbol)
                            .font(.system(size: 42 * sticker.scale))
                            .overlay(
                                Circle()
                                    .stroke(viewModel.selectedStickerID == sticker.id ? Color(hex: "#00F0FF") : .clear, lineWidth: 1.5)
                            )
                            .position(x: sticker.positionX * fitW, y: sticker.positionY * fitH)
                            .onTapGesture {
                                viewModel.selectedStickerID = sticker.id
                                viewModel.activeToolTab = .stickers
                            }
                            .gesture(
                                DragGesture()
                                    .onChanged { val in
                                        var updated = sticker
                                        updated.positionX = min(0.95, max(0.05, val.location.x / fitW))
                                        updated.positionY = min(0.95, max(0.05, val.location.y / fitH))
                                        viewModel.updateSticker(updated)
                                    }
                            )
                            .simultaneousGesture(
                                MagnificationGesture()
                                    .onChanged { scale in
                                        var updated = sticker
                                        updated.scale = min(2.5, max(0.5, scale))
                                        viewModel.updateSticker(updated)
                                    }
                            )
                    }
                }
            }
                // Freehand Drawings Layer
                ForEach(viewModel.project.drawings) { stroke in
                    if viewModel.currentTime >= stroke.startTime &&
                        viewModel.currentTime <= stroke.startTime + stroke.duration {
                        Path { path in
                            guard let first = stroke.points.first else { return }
                            path.move(to: CGPoint(x: first.x * fitW, y: first.y * fitH))
                            for pt in stroke.points.dropFirst() {
                                path.addLine(to: CGPoint(x: pt.x * fitW, y: pt.y * fitH))
                            }
                        }
                        .stroke(Color(hex: stroke.colorHex), style: StrokeStyle(lineWidth: stroke.lineWidth * 0.5, lineCap: .round, lineJoin: .round))
                        .allowsHitTesting(false)
                    }
                }

                if !activeStrokePoints.isEmpty {
                    Path { path in
                        guard let first = activeStrokePoints.first else { return }
                        path.move(to: CGPoint(x: first.x * fitW, y: first.y * fitH))
                        for pt in activeStrokePoints.dropFirst() {
                            path.addLine(to: CGPoint(x: pt.x * fitW, y: pt.y * fitH))
                        }
                    }
                    .stroke(Color(hex: viewModel.activeBrushColorHex), style: StrokeStyle(lineWidth: viewModel.activeBrushWidth * 0.5, lineCap: .round, lineJoin: .round))
                    .allowsHitTesting(false)
                }

                if viewModel.activeToolTab == .draw {
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { val in
                                    let nx = min(1.0, max(0.0, val.location.x / fitW))
                                    let ny = min(1.0, max(0.0, val.location.y / fitH))
                                    activeStrokePoints.append(NormalizedPoint(x: nx, y: ny))
                                }
                                .onEnded { _ in
                                    viewModel.addDrawingStroke(activeStrokePoints)
                                    activeStrokePoints = []
                                }
                        )
                }
            }
            .frame(width: fitW, height: fitH)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var playbackControls: some View {
        HStack {
            Text("\(formatTime(viewModel.currentTime)) / \(formatTime(viewModel.project.totalDuration))")
                .font(.caption.monospacedDigit())
                .foregroundColor(.gray)

            Spacer()

            Button {
                viewModel.togglePlayPause()
            } label: {
                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .foregroundColor(.white)
                    .frame(width: 44, height: 36)
            }

            Spacer()

            HStack(spacing: 14) {
                Button { viewModel.undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .foregroundColor(viewModel.canUndo ? .white : .gray.opacity(0.4))
                }
                .disabled(!viewModel.canUndo)

                Button { viewModel.redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .foregroundColor(viewModel.canRedo ? .white : .gray.opacity(0.4))
                }
                .disabled(!viewModel.canRedo)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.isFullscreenPreview.toggle()
                    }
                } label: {
                    Image(systemName: viewModel.isFullscreenPreview ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
    }

    private var bottomTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(EditorToolTab.allCases) { tab in
                    Button {
                        viewModel.activeToolTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 16))
                            Text(tab.rawValue)
                                .font(.caption2)
                        }
                        .foregroundColor(viewModel.activeToolTab == tab ? Color(hex: "#00F0FF") : .white.opacity(0.75))
                        .frame(width: 58)
                        .padding(.vertical, 8)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Color(hex: "#12121A"))
    }

    private func formatTime(_ t: Double) -> String {
        let mins = Int(t) / 60
        let secs = Int(t) % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
