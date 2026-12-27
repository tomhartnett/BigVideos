#if DEBUG
import Foundation
import Photos

/// Launch arguments that let UI tests run the app on the sample library, so
/// they never touch the photo library or trigger its system prompts. Debug
/// builds only.
///
/// - `-UITestSampleLibrary`: use the sample videos and albums, starting from
///   the default search settings.
/// - `-UITestAccess <value>`: the photo access to start with: `authorized`
///   (the default), `limited`, `notDetermined`, `denied` or `restricted`.
enum UITestLaunch {
    static let sampleLibraryArgument = "-UITestSampleLibrary"
    static let accessArgument = "-UITestAccess"

    static func sampleLibrary(arguments: [String]) -> PhotoLibraryService? {
        guard arguments.contains(sampleLibraryArgument) else { return nil }
        // Each test starts from the default search settings.
        SearchCriteria.removeSaved()
        return PhotoLibraryService.preview(access(in: arguments))
    }

    private static func access(in arguments: [String]) -> PHAuthorizationStatus {
        guard let index = arguments.firstIndex(of: accessArgument), index + 1 < arguments.count else {
            return .authorized
        }
        return switch arguments[index + 1] {
        case "limited": .limited
        case "notDetermined": .notDetermined
        case "denied": .denied
        case "restricted": .restricted
        default: .authorized
        }
    }
}
#endif
