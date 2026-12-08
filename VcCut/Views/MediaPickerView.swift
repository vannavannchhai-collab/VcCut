import SwiftUI
import PhotosUI
import AVFoundation

struct MediaPickerView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var isLoading = false

    let onSelect: ([TrackClip]) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                PhotosPicker(selection: $selectedItems, maxSelectionCount: 10, matching: .any(of: [.videos, .images])) {
                    Label("Choose Videos or Photos", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color(hex: "#00F0FF"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding()

                if isLoading {
                    ProgressView("Adding clips...")
                }
                Spacer()
            }
            .background(Color(hex: "#0D0D12").ignoresSafeArea())
            .navigationTitle("Add Clips")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: selectedItems) { items in
                guard !items.isEmpty else { return }
                Task {
                    isLoading = true
                    var clips: [TrackClip] = []
                    for item in items {
                        if let movie = try? await item.loadTransferable(type: VideoTransferable.self) {
                            let fileName = "\(UUID().uuidString).mov"
                            let dest = store.mediaURL(for: fileName)
                            try? FileManager.default.copyItem(at: movie.url, to: dest)
                            let asset = AVURLAsset(url: dest)
                            let dur = (try? await asset.load(.duration).seconds) ?? 5.0
                            clips.append(TrackClip(mediaFileName: fileName, sourceDuration: dur, trimEnd: dur))
                        } else if let imgData = try? await item.loadTransferable(type: Data.self) {
                            let fileName = "\(UUID().uuidString).mp4"
                            let dest = store.mediaURL(for: fileName)
                            try? await ImageToVideoConverter.convert(imageData: imgData, to: dest, duration: 3.0)
                            clips.append(TrackClip(mediaFileName: fileName, isPhoto: true, sourceDuration: 3.0, trimEnd: 3.0))
                        }
                    }
                    isLoading = false
                    onSelect(clips)
                    dismiss()
                }
            }
        }
    }
}
