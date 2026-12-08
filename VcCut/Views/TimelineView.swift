import SwiftUI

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
                        // Time ruler
                        timeRuler

                        // Video Track
                        HStack(spacing: 2) {
                            ForEach(viewModel.project.clips) { clip in
                                ClipCellView(
                                    clip: clip,
                                    width: max(36, CGFloat(clip.effectiveDuration) * viewModel.timelineScale),
                                    isSelected: viewModel.selectedClipID == clip.id,
                                    store: store
                                )
                                .onTapGesture {
                                    viewModel.selectedClipID = clip.id
                                }
                            }

                            Button {
                                viewModel.showMediaPicker = true
                            } label: {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(hex: "#232332"))
                                    .frame(width: 44, height: 52)
                                    .overlay(
                                        Image(systemName: "plus")
                                            .foregroundColor(.white)
                                    )
                            }
                        }

                        // Text Track
                        if !viewModel.project.textOverlays.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(viewModel.project.textOverlays) { overlay in
                                    Text(overlay.text)
                                        .font(.caption2.bold())
                                        .lineLimit(1)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .frame(
                                            width: max(50, CGFloat(overlay.duration) * viewModel.timelineScale),
                                            height: 24
                                        )
                                        .background(Color(hex: "#E17055").opacity(0.85))
                                        .clipShape(RoundedRectangle(cornerRadius: 5))
                                        .onTapGesture {
                                            viewModel.selectedTextID = overlay.id
                                            viewModel.activeToolTab = .text
                                        }
                                }
                            }
                        }

                        // Audio Track
                        if !viewModel.project.audioClips.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(viewModel.project.audioClips) { audio in
                                    HStack(spacing: 4) {
                                        Image(systemName: "waveform")
                                        Text(audio.title)
                                            .lineLimit(1)
                                    }
                                    .font(.caption2)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .frame(
                                        width: max(60, CGFloat(audio.duration) * viewModel.timelineScale),
                                        height: 24
                                    )
                                    .background(Color(hex: "#0984E3").opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, halfWidth)
                    .padding(.vertical, 10)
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

                // Center Playhead Needle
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
                    .frame(width: width / max(1, CGFloat(thumbs.count)), height: 52)
                    .clipped()
            }
        }
        .frame(width: width, height: 52)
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
