import SwiftUI

struct ToolPanels: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        Group {
            switch viewModel.activeToolTab {
            case .edit:
                editPanel
            case .audio:
                audioPanel
            case .text:
                textPanel
            case .filters:
                filtersPanel
            case .ratio:
                ratioPanel
            case .stickers:
                stickersPanel
            }
        }
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .background(Color(hex: "#161620"))
    }

    private var editPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                toolButton("Split", icon: "scissors") {
                    viewModel.splitSelectedClipAtPlayhead()
                }
                toolButton("Duplicate", icon: "plus.square.on.square") {
                    viewModel.duplicateSelectedClip()
                }
                toolButton("Delete", icon: "trash") {
                    viewModel.deleteSelectedClip()
                }
                if let clip = viewModel.selectedClip {
                    VStack(spacing: 4) {
                        Text("Speed \(String(format: "%.1fx", clip.speed))")
                            .font(.caption2)
                            .foregroundColor(.white)
                        Slider(
                            value: Binding(
                                get: { clip.speed },
                                set: { val in
                                    viewModel.updateSelectedClip { $0.speed = val }
                                }
                            ),
                            in: 0.25...4.0,
                            step: 0.25
                        )
                        .frame(width: 110)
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
        VStack(spacing: 8) {
            if let clip = viewModel.selectedClip {
                HStack {
                    Text("Clip Volume: \(Int(clip.volume * 100))%")
                        .font(.caption)
                        .foregroundColor(.white)
                    Slider(
                        value: Binding(
                            get: { Double(clip.volume) },
                            set: { val in
                                viewModel.updateSelectedClip { $0.volume = Float(val) }
                            }
                        ),
                        in: 0...1
                    )
                }
                .padding(.horizontal, 20)
            }
            Text("Tap + on timeline or import audio tracks to layer music")
                .font(.caption2)
                .foregroundColor(.gray)
        }
    }

    private var textPanel: some View {
        VStack(spacing: 8) {
            if let selected = viewModel.selectedTextOverlay {
                HStack(spacing: 10) {
                    TextField("Overlay text", text: Binding(
                        get: { selected.text },
                        set: { newText in
                            var updated = selected
                            updated.text = newText
                            viewModel.updateTextOverlay(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)

                    Button(role: .destructive) {
                        viewModel.deleteTextOverlay(selected.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                }
                .padding(.horizontal, 16)
            } else {
                Button {
                    viewModel.addTextOverlay("VcCut Edit")
                } label: {
                    Label("Add Text at Playhead", systemImage: "plus.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundColor(Color(hex: "#00F0FF"))
                }
            }
        }
    }

    private var filtersPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(FilterPreset.allCases) { preset in
                    let isSelected = viewModel.selectedClip?.filter == preset
                    Button {
                        viewModel.updateSelectedClip { $0.filter = preset }
                    } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSelected ? Color(hex: "#00F0FF") : Color(hex: "#252535"))
                                .frame(width: 52, height: 52)
                                .overlay(
                                    Text(String(preset.rawValue.prefix(2)))
                                        .font(.caption.bold())
                                        .foregroundColor(isSelected ? .black : .white)
                                )
                            Text(preset.rawValue)
                                .font(.caption2)
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var ratioPanel: some View {
        HStack(spacing: 14) {
            ForEach(AspectRatioPreset.allCases) { preset in
                let active = viewModel.project.aspectRatio == preset
                Button {
                    viewModel.setAspectRatio(preset)
                } label: {
                    Text(preset.rawValue)
                        .font(.caption.bold())
                        .foregroundColor(active ? .black : .white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(active ? Color(hex: "#00F0FF") : Color(hex: "#252535"))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var stickersPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(["🔥", "✨", "🎬", "❤️", "🚀", "💥", "🎵", "⭐️"], id: \.self) { emoji in
                    Button {
                        viewModel.addSticker(emoji)
                    } label: {
                        Text(emoji)
                            .font(.system(size: 32))
                            .padding(8)
                            .background(Color(hex: "#252535"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func toolButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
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
}
