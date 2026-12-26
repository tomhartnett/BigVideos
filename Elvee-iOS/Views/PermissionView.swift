import SwiftUI

struct PermissionView: View {
    enum Kind {
        case request, denied, restricted
    }

    let kind: Kind
    @Environment(PhotoLibraryService.self) private var library

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            switch kind {
            case .request:
                Button("Allow Photo Library Access") {
                    Task { await library.requestAuthorization() }
                }
                .buttonStyle(.borderedProminent)
            case .denied:
                Button("Open Settings") { library.openSettings() }
                    .buttonStyle(.borderedProminent)
            case .restricted:
                EmptyView()
            }
        }
    }

    private var title: String {
        switch kind {
        case .request: "Find Large Videos"
        case .denied: "Photo Access Is Off"
        case .restricted: "Photo Access Is Restricted"
        }
    }

    private var systemImage: String {
        switch kind {
        case .request: "film.stack"
        case .denied, .restricted: "lock.shield"
        }
    }

    private var message: String {
        switch kind {
        case .request:
            "Big Video Search searches your photo library for videos by size and date, so you can review them, gather them into an album, or delete them to free up space. Your videos never leave your device."
        case .denied:
            "Big Video Search needs access to your photo library to find large videos. Open Settings, tap Photos, and choose Full Access."
        case .restricted:
            "Photo library access is restricted on this device, for example by Screen Time or a device management profile. Ask the person who manages this device to allow it."
        }
    }
}
