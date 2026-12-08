import SwiftUI

@main
struct VcCutApp: App {
    @StateObject private var projectStore = ProjectStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(projectStore)
                .preferredColorScheme(.dark)
        }
    }
}
