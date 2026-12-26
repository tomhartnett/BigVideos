import SwiftUI

@main
struct BigVideosApp: App {
    @State private var library = PhotoLibraryService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
        }
    }
}
