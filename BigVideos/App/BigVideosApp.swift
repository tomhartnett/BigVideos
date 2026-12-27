import SwiftUI

@main
struct BigVideosApp: App {
    @State private var library = Self.makeLibrary()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
        }
    }

    private static func makeLibrary() -> PhotoLibraryService {
        #if DEBUG
        if let library = UITestLaunch.sampleLibrary(arguments: ProcessInfo.processInfo.arguments) {
            return library
        }
        #endif
        return PhotoLibraryService()
    }
}
