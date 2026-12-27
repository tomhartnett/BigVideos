import Photos
import Testing
@testable import BigVideos

struct PhotoLibraryErrorTests {
    private struct OtherError: LocalizedError {
        var errorDescription: String? { "Something else happened." }
    }

    @Test(arguments: [PhotoLibraryError.accessDenied, .albumNotFound, .emptyAlbumName])
    func appErrorsUseTheirOwnMessage(error: PhotoLibraryError) {
        #expect(PhotoLibraryError.message(for: error) == error.errorDescription)
    }

    @Test func sharedAlbumChangesExplainWhy() {
        // Error 3300: changing a video in a shared album someone else owns.
        let message = PhotoLibraryError.message(for: PHPhotosError(.changeNotSupported))
        #expect(message.contains("shared albums"))
    }

    @Test(arguments: [PHPhotosError.Code.accessUserDenied, .accessRestricted])
    func accessErrorsPointToSettings(code: PHPhotosError.Code) {
        #expect(PhotoLibraryError.message(for: PHPhotosError(code)) == PhotoLibraryError.accessDenied.errorDescription)
    }

    @Test(arguments: [PHPhotosError.Code.networkAccessRequired, .networkError])
    func iCloudErrorsMentionTheConnection(code: PHPhotosError.Code) {
        #expect(PhotoLibraryError.message(for: PHPhotosError(code)).contains("iCloud"))
    }

    @Test func otherErrorsUseTheirDescription() {
        #expect(PhotoLibraryError.message(for: OtherError()) == "Something else happened.")
    }

    @Test func decliningTheDeletePromptIsACancellation() {
        #expect(PhotoLibraryError.isUserCancellation(PHPhotosError(.userCancelled)))
        #expect(!PhotoLibraryError.isUserCancellation(PHPhotosError(.changeNotSupported)))
        #expect(!PhotoLibraryError.isUserCancellation(OtherError()))
    }
}
