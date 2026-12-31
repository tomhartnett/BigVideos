import Foundation
import Photos
import Testing
@testable import BigVideos

struct LimitedLibraryPickerTests {
    /// Select More Videos crashed because PhotosUI, which adds this method, wasn't
    /// linked. This file must not import PhotosUI, which could hide that.
    @Test func photosUIIsLinked() {
        let selector = NSSelectorFromString("presentLimitedLibraryPickerFromViewController:")
        #expect(PHPhotoLibrary.instancesRespond(to: selector))
    }
}
