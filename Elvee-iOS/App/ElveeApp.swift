import SwiftUI

@main
struct ElveeApp: App {
    @State private var library = PhotoLibraryService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
        }
    }
}
