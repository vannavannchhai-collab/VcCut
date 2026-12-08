import SwiftUI
import AVKit

struct EditorView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @StateObject var viewModel: EditorViewModel
    @State private var exportResolution: ExportResolution = .p1080

    var body: some View {
        ZStack {
            Color(hex: "#0A0A0F").ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                previewCanvas
                playbackControls
                TimelineView(viewModel: viewModel)
                    .frame(height: 190)
                ToolPanels(viewModel: viewModel)
                bottomTabBar
            }
        }
        .navigationBarBackButtonHidden(true)
        .sheet(isPresented: $viewModel.showExportSheet) {
            ExportView(project: viewModel.project, resolution: exportResolution)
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
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.white)
            }

            Spacer()

            Menu {
                ForEach(ExportResolution.allCases) { res in
                    Button(res.rawValue) { exportResolution = res }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(exportResolution.rawValue)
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
        .padding(.vertical, 10)
    }

    private var previewCanvas: some View {
        GeometryReader { geo in
            let ratio = viewModel.project.aspectRatio.ratio
            let maxW = geo.size.width - 24
            let maxH = geo.size.height - 12
            let fitW = min(maxW, maxH * ratio)
            let fitH = fitW / ratio

            ZStack {
                VideoPlayer(player: viewModel.player)
                    .disabled(true)
                    .frame(width: fitW, height: fitH)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                // Interactive Text Overlays
                ForEach(viewModel.project.textOverlays) { overlay in
                    if viewModel.currentTime >= overlay.startTime &&
                        viewModel.currentTime <= overlay.startTime + overlay.duration {
                        Text(overlay.text)
                            .font(.system(size: overlay.fontSize * 0.5, weight: .bold))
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

                // Interactive Sticker Overlays
                ForEach(viewModel.project.stickers) { sticker in
                    if viewModel.currentTime >= sticker.startTime &&
                        viewModel.currentTime <= sticker.startTime + sticker.duration {
                        Text(sticker.symbol)
                            .font(.system(size: 40 * sticker.scale))
                            .position(x: sticker.positionX * fitW, y: sticker.positionY * fitH)
                    }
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

            HStack(spacing: 16) {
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
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
    }

    private var bottomTabBar: some View {
        HStack(spacing: 0) {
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
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            }
        }
        .background(Color(hex: "#12121A"))
    }

    private func formatTime(_ t: Double) -> String {
        let mins = Int(t) / 60
        let secs = Int(t) % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
