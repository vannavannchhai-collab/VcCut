import SwiftUI
import PhotosUI
import AVFoundation

struct HomeView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var activeProject: VideoProject?
    @State private var isImporting = false
    @State private var renamingProject: VideoProject?
    @State private var renameText = ""
    @State private var pendingAspect: AspectRatioPreset = .portrait9x16
    @State private var pendingFrame: CanvasFrameStyle = .none

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "#0D0D12").ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        headerBar
                        newProjectHeroCard
                        templatesStrip
                        projectsSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                }

                if isImporting {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    ProgressView("Importing media...")
                        .padding(24)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { activeProject != nil },
                set: { if !$0 { activeProject = nil } }
            )) {
                if let project = activeProject {
                    EditorView(viewModel: EditorViewModel(project: project, store: store))
                }
            }
            .alert("Rename Project", isPresented: Binding(
                get: { renamingProject != nil },
                set: { if !$0 { renamingProject = nil } }
            )) {
                TextField("Project Name", text: $renameText)
                Button("Save") {
                    if var p = renamingProject, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                        p.name = renameText
                        store.upsert(p)
                    }
                    renamingProject = nil
                }
                Button("Cancel", role: .cancel) { renamingProject = nil }
            }
        }
    }

    private var headerBar: some View {
        HStack {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "#00D4F5"), Color(hex: "#6C5CE7")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "scissors")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.black)
                    )
                Text("VcCut")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }
            Spacer()
            Text("PRO v6")
                .font(.caption2.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(hex: "#00D4F5").opacity(0.18))
                .foregroundColor(Color(hex: "#00D4F5"))
                .clipShape(Capsule())
        }
    }

    private var newProjectHeroCard: some View {
        PhotosPicker(selection: $selectedItems, maxSelectionCount: 15, matching: .any(of: [.videos, .images])) {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.22))
                        .frame(width: 56, height: 56)
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.black)
                }
                Text("New Project")
                    .font(.title3.bold())
                    .foregroundColor(.black)
                Text("AI Cutout • GreenKey • 18 Effects • Waveform • 4K")
                    .font(.caption)
                    .foregroundColor(.black.opacity(0.75))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
            .background(
                LinearGradient(
                    colors: [Color(hex: "#00F0FF"), Color(hex: "#00C2FF")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 22))
        }
        .onChange(of: selectedItems) { items in
            guard !items.isEmpty else { return }
            Task { await importAndOpen(items: items) }
        }
    }

    private var templatesStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Templates")
                .font(.subheadline.bold())
                .foregroundColor(.white.opacity(0.9))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    templateBtn("TikTok 9:16", icon: "iphone", ratio: .portrait9x16, frame: .none, color: "#00F0FF")
                    templateBtn("YouTube 16:9", icon: "play.rectangle.fill", ratio: .landscape16x9, frame: .none, color: "#FF7675")
                    templateBtn("Cinema Film", icon: "film", ratio: .landscape16x9, frame: .cinema, color: "#FFEAA7")
                    templateBtn("Polaroid 1:1", icon: "photo.artframe", ratio: .square1x1, frame: .polaroid, color: "#A29BFE")
                }
            }
        }
    }

    private func templateBtn(_ title: String, icon: String, ratio: AspectRatioPreset, frame: CanvasFrameStyle, color: String) -> some View {
        let isSelected = pendingAspect == ratio && pendingFrame == frame
        return Button {
            pendingAspect = ratio
            pendingFrame = frame
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(Color(hex: color))
                Text(title)
                    .font(.caption.bold())
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? Color(hex: "#2B2B3D") : Color(hex: "#191922"))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color(hex: color) : Color.clear, lineWidth: 1.5)
            )
        }
    }

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Projects (\(store.projects.count))")
                .font(.headline)
                .foregroundColor(.white)

            if store.projects.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "film.stack")
                        .font(.largeTitle)
                        .foregroundColor(.gray)
                    Text("No projects yet. Tap New Project to start editing.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 44)
                .background(Color(hex: "#14141C"))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(store.projects) { project in
                    Button {
                        activeProject = project
                    } label: {
                        ProjectRowCard(project: project, store: store)
                    }
                    .contextMenu {
                        Button {
                            renameText = project.name
                            renamingProject = project
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        Button {
                            store.duplicate(project)
                        } label: {
                            Label("Duplicate", systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) {
                            store.delete(project)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func importAndOpen(items: [PhotosPickerItem]) async {
        isImporting = true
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
        selectedItems = []
        isImporting = false
        if !clips.isEmpty {
            activeProject = store.createNewProject(with: clips, aspectRatio: pendingAspect, frameStyle: pendingFrame)
        }
    }
}

struct ProjectRowCard: View {
    let project: VideoProject
    let store: ProjectStore
    @State private var thumb: UIImage?

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(hex: "#232330"))
                    .frame(width: 72, height: 72)
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Image(systemName: "film")
                        .foregroundColor(.gray)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name)
                    .font(.headline)
                    .foregroundColor(.white)
                Text("\(String(format: "%.1fs", project.totalDuration)) • \(project.aspectRatio.rawValue) • \(project.clips.count) clip(s)")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(.gray)
        }
        .padding(12)
        .background(Color(hex: "#16161F"))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .task {
            if let first = project.clips.first {
                let url = store.mediaURL(for: first.mediaFileName)
                thumb = await ThumbnailGenerator.shared.thumbnail(for: url)
            }
        }
    }
}

struct VideoTransferable: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Self(url: copy)
        }
    }
}
