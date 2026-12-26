import Photos
import SwiftUI

/// Shows the permission flow until the app has photo library access, then the search screen.
struct RootView: View {
    @Environment(PhotoLibraryService.self) private var library
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch library.authorizationStatus {
            case .authorized, .limited:
                NavigationStack {
                    SearchCriteriaView()
                }
            case .notDetermined:
                PermissionView(kind: .request)
            case .restricted:
                PermissionView(kind: .restricted)
            case .denied:
                PermissionView(kind: .denied)
            @unknown default:
                PermissionView(kind: .denied)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // The user may have changed access in Settings while the app was in the background.
            if phase == .active { library.refreshAuthorizationStatus() }
        }
    }
}
