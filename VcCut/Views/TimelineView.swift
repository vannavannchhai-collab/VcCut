import SwiftUI
import WaveformScrubber

struct TimelineView: View {
    @EnvironmentObject var store: ProjectStore
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        GeometryReader { geo in
            let halfWidth = geo.size.width / 2.0

            ZStack(alignment: .center) {
                Color(hex: "#111118")

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        timeRuler

                        HStack(spacing: 4) {
                            ForEach(Array(viewModel.project.clips.enumerated()), id: \.element.id) { idx, clip in
                                ClipCellView(
                                    clip: clip,
                                    width: max(36, CGFloat(clip.effectiveDuration) * viewModel.timelineScale),
                                    isSelected: viewModel.selectedClipID == clip.id,
                                    store: store
                                )
                                .onTapGesture {
                                    viewModel.selectedClipID = clip.id
                                }

                                if idx < viewModel.project.clips.count - 1 {
                                    Menu {
                                        ForEach(TransitionType.allCases) { t in
                                            Button(t.rawValue) {
                                                viewModel.selectedClipID = clip.id
                                                viewModel.updateSelectedClip { $0.transitionOut = t }
                                            }
                                        }
                                    } label: {
                                        Image(systemName: clip.transitionOut == .none ? "square.split.2x1" : "sparkles")
                                            .font(.caption2)
                                            .foregroundColor(clip.transitionOut == .none ? .gray : Color(hex: "#00F0FF"))
                                            .frame(width: 22, height: 22)
                                            .background(Color(hex: "#232332"))
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                            }

                            Button {
                                viewModel.showMediaPicker = true
                            } label: {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(hex: "#232332"))
                                    .frame(width: 44, height: 50)
                                    .overlay(
                                        Image(systemName: "plus")
                                            .foregroundColor(.white)
                                    )
                            }
                        }

                        if !viewModel.project.textOverlays.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(viewModel.project.textOverlays) { overlay in
                                    Text(overlay.text)
                                        .font(.caption2.bold())
                                        .lineLimit(1)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .frame(
                                            width: max(54, CGFloat(overlay.duration) * viewModel.timelineScale),
                                            height: 22
                                        )
                                        .background(Color(hex: "#E17055").opacity(0.88))
                                        .clipShape(RoundedRectangle(cornerRadius: 5))
                                        .onTapGesture {
                                            viewModel.selectedTextID = overlay.id
                                            viewModel.activeToolTab = .text
                                        }
                                }
                            }
                        }

                        if !viewModel.project.audioClips.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(viewModel.project.audioClips) { audio in
                                    ZStack(alignment: .leading) {
                                        WaveformScrubber(
                                            drawer: BarDrawer(config: .init(barWidth: 2, spacing: 2, minBarHeight: 2, cornerRadius: 1)),
                                            url: store.mediaURL(for: audio.fileName),
                                            progress: .constant(1.0)
                                        )
                                        .waveformScrubberStyle(
                                            DefaultWaveformScrubberStyle(
                                                active: .white.opacity(0.65),
                                                inactive: .white.opacity(0.25)
                                            )
                                        )
                                        .allowsHitTesting(false)

                                        HStack(spacing: 4) {
                                            Image(systemName: audio.isVoiceover ? "mic.fill" : "waveform")
                                            Text(audio.title)
                                                .lineLimit(1)
                                        }
                                        .font(.caption2.bold())
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 6)
                                    }
                                    .frame(
                                        width: max(72, CGFloat(audio.duration) * viewModel.timelineScale),
                                        height: 28
                                    )
                                    .background(audio.isVoiceover ? Color(hex: "#6C5CE7").opacity(0.85) : Color(hex: "#0984E3").opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            viewModel.deleteAudioClip(audio.id)
                                        } label: {
                                            Label("Delete Audio", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, halfWidth)
                    .padding(.vertical, 8)
                }
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            let delta = -value.translation.width / viewModel.timelineScale
                            viewModel.seek(to: viewModel.currentTime + Double(delta) * 0.08)
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { scale in
                            viewModel.timelineScale = min(120, max(20, 48 * scale))
                        }
                )

                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
                    .shadow(color: .black, radius: 2)
            }
        }
    }

    private var timeRuler: some View {
        let total = max(5, Int(ceil(viewModel.project.totalDuration)))
        return HStack(spacing: 0) {
            ForEach(0...total, id: \.self) { sec in
                Text("\(sec)s")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.gray)
                    .frame(width: viewModel.timelineScale, alignment: .leading)
            }
        }
    }
}

struct ClipCellView: View {
    let clip: TrackClip
    let width: CGFloat
    let isSelected: Bool
    let store: ProjectStore
    @State private var thumbs: [UIImage] = []

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(thumbs.enumerated()), id: \.offset) { _, img in
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width / max(1, CGFloat(thumbs.count)), height: 50)
                    .clipped()
            }
        }
        .frame(width: width, height: 50)
        .background(Color(hex: "#252535"))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isSelected ? Color(hex: "#00F0FF") : Color.white.opacity(0.2), lineWidth: isSelected ? 2.5 : 1)
        )
        .task(id: clip.id) {
            let count = max(2, min(8, Int(width / 36)))
            let url = store.mediaURL(for: clip.mediaFileName)
            thumbs = await ThumbnailGenerator.shared.filmstrip(for: url, count: count, duration: clip.sourceDuration)
        }
    }
}
