import SwiftUI
import Photos

struct ExportView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss

    let project: VideoProject
    let resolution: ExportResolution
    let fps: ExportFPS

    @State private var progress: Float = 0.0
    @State private var exportedURL: URL?
    @State private var errorMessage: String?
    @State private var savedToPhotos = false
    @State private var includeWatermark = false

    private let engine = VideoCompositionEngine()

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "#0D0D12").ignoresSafeArea()

                VStack(spacing: 24) {
                    if let url = exportedURL {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 64))
                            .foregroundColor(Color(hex: "#00F0FF"))

                        Text("Ready to Share!")
                            .font(.title2.bold())
                            .foregroundColor(.white)

                        Button {
                            saveToPhotoLibrary(url)
                        } label: {
                            Label(savedToPhotos ? "Saved to Photos" : "Save to Photos", systemImage: "square.and.arrow.down")
                                .font(.headline)
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(hex: "#00F0FF"))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(savedToPhotos)

                        ShareLink(item: url) {
                            Label("Share Video", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(hex: "#232330"))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    } else if let errorMessage {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundColor(.red)
                        Text(errorMessage)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                    } else {
                        ProgressView(value: progress)
                            .tint(Color(hex: "#00F0FF"))
                            .scaleEffect(y: 2)
                            .padding(.horizontal, 32)
                        Text("Exporting \(resolution.rawValue) • \(fps.label) • \(Int(progress * 100))%")
                            .font(.headline)
                            .foregroundColor(.white)
                        Toggle("Show VcCut Watermark", isOn: $includeWatermark)
                            .tint(Color(hex: "#00F0FF"))
                            .padding(.horizontal, 32)
                        Text("Keep VcCut open while rendering...")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                .padding(24)
            }
            .navigationTitle("Export Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await startExport()
            }
        }
    }

    private func startExport() async {
        do {
            let url = try await engine.exportProject(
                project,
                resolution: resolution,
                fps: fps,
                includeWatermark: includeWatermark,
                mediaURLProvider: { store.mediaURL(for: $0) }
            ) { p in
                Task { @MainActor in
                    self.progress = p
                }
            }
            Haptics.success()
            exportedURL = url
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveToPhotoLibrary(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: { success, _ in
                if success {
                    Task { @MainActor in savedToPhotos = true }
                }
            }
        }
    }
}
