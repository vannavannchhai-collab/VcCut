import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published var projects: [VideoProject] = []

    private let fileManager = FileManager.default

    var documentsURL: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var mediaDirectoryURL: URL {
        let url = documentsURL.appendingPathComponent("VcCutMedia", isDirectory: true)
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private var projectsFileURL: URL {
        documentsURL.appendingPathComponent("vccut_projects.json")
    }

    init() {
        loadProjects()
    }

    func mediaURL(for fileName: String) -> URL {
        mediaDirectoryURL.appendingPathComponent(fileName)
    }

    func loadProjects() {
        guard let data = try? Data(contentsOf: projectsFileURL),
              let decoded = try? JSONDecoder().decode([VideoProject].self, from: data) else {
            projects = []
            return
        }
        projects = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveProjects() {
        if let data = try? JSONEncoder().encode(projects) {
            try? data.write(to: projectsFileURL, options: .atomic)
        }
    }

    func upsert(_ project: VideoProject) {
        var updated = project
        updated.updatedAt = Date()
        if let idx = projects.firstIndex(where: { $0.id == project.id }) {
            projects[idx] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        projects.sort { $0.updatedAt > $1.updatedAt }
        saveProjects()
    }

    func delete(_ project: VideoProject) {
        projects.removeAll { $0.id == project.id }
        saveProjects()
    }

    func duplicate(_ project: VideoProject) {
        var copy = project
        copy.id = UUID()
        copy.name = "\(project.name) Copy"
        copy.createdAt = Date()
        copy.updatedAt = Date()
        upsert(copy)
    }

    func createNewProject(with clips: [TrackClip], aspectRatio: AspectRatioPreset = .portrait9x16, frameStyle: CanvasFrameStyle = .none) -> VideoProject {
        let count = projects.count + 1
        let project = VideoProject(
            name: "Project \(count)",
            aspectRatio: aspectRatio,
            frameStyle: frameStyle,
            clips: clips
        )
        upsert(project)
        return project
    }
}
