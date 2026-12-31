import Foundation
import Photos
import Testing
@testable import BigVideos

/// The photo library service running on sample data. This covers the service's
/// own logic and the search rules; PhotoKit itself needs a real photo library.
final class PhotoLibraryServiceTests {
    private let suiteName = "BigVideosTests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    private let bigVideos = AlbumInfo(id: "big", title: "Big Videos", assetCount: 0)
    private let vacation = AlbumInfo(id: "vacation", title: "Vacation", assetCount: 40)

    private let recent = testVideo("recent", gigabytes: 3, daysAgo: 20)
    private let old = testVideo("old", gigabytes: 5, daysAgo: 500)
    private let small = testVideo("small", gigabytes: 0.5, daysAgo: 20)
    private let shared = testVideo("shared", gigabytes: 4, daysAgo: 20, isInSharedAlbum: true)

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeLibrary(
        _ status: PHAuthorizationStatus = .authorized,
        lastAlbum: AlbumInfo? = nil
    ) -> PhotoLibraryService {
        PhotoLibraryService(
            sampleStatus: status,
            albums: [bigVideos, vacation],
            lastAlbum: lastAlbum,
            videos: [recent, old, small, shared],
            defaults: defaults,
            searchStepDelay: .zero
        )
    }

    private func search(_ library: PhotoLibraryService, _ criteria: SearchCriteria = SearchCriteria()) async throws -> Set<String> {
        Set(try await library.search(criteria) { _ in }.map(\.id))
    }

    // MARK: Searching

    @Test func defaultSearchFindsOwnVideosOneGigabyteOrLarger() async throws {
        #expect(try await search(makeLibrary()) == ["recent", "old"])
    }

    @Test func sharedAlbumVideosNeedTheOption() async throws {
        var criteria = SearchCriteria()
        criteria.includesSharedAlbums = true
        #expect(try await search(makeLibrary(), criteria) == ["recent", "old", "shared"])
    }

    @Test func dateRangeLeavesOutOlderVideos() async throws {
        var criteria = SearchCriteria()
        criteria.dateRange = .lastYear
        #expect(try await search(makeLibrary(), criteria) == ["recent"])
    }

    @Test func videoYearsFollowTheSharedAlbumsOption() async {
        let sharedOld = testVideo("sharedOld", gigabytes: 1, daysAgo: 3000, isInSharedAlbum: true)
        let library = PhotoLibraryService(sampleStatus: .authorized, videos: [recent, old, small, sharedOld])
        let own = SearchCriteria.years(of: [recent, old].compactMap(\.creationDate))
        let sharedYears = SearchCriteria.years(of: [sharedOld].compactMap(\.creationDate))
        #expect(await library.videoYears(includingSharedAlbums: false) == own)
        #expect(await library.videoYears(includingSharedAlbums: true) == own + sharedYears)
    }

    @Test func maximumSizeLeavesOutLargerVideos() async throws {
        var criteria = SearchCriteria()
        criteria.usesMaximumSize = true
        criteria.maximumSize = 4
        #expect(try await search(makeLibrary(), criteria) == ["recent"])
    }

    @Test func searchReportsProgressUpToComplete() async throws {
        var reported: [Double] = []
        _ = try await makeLibrary().search(SearchCriteria()) { reported.append($0) }
        #expect(reported.last == 1)
        #expect(reported == reported.sorted())
    }

    @Test func skippingAnAlbumLeavesOutWhatWasAddedToIt() async throws {
        let library = makeLibrary()
        try await library.add([recent], to: bigVideos)

        var criteria = SearchCriteria()
        criteria.skipsAlbum = true
        criteria.excludedAlbum = bigVideos
        #expect(try await search(library, criteria) == ["old"])
    }

    // MARK: Access

    @Test(arguments: [PHAuthorizationStatus.denied, .restricted, .notDetermined])
    func withoutAccessChangesFail(status: PHAuthorizationStatus) async {
        let library = makeLibrary(status)
        await #expect(throws: PhotoLibraryError.accessDenied) { _ = try await library.search(SearchCriteria()) { _ in } }
        await #expect(throws: PhotoLibraryError.accessDenied) { try await library.add([self.recent], to: self.bigVideos) }
        await #expect(throws: PhotoLibraryError.accessDenied) { try await library.delete([self.recent]) }
        await #expect(throws: PhotoLibraryError.accessDenied) {
            try await library.createAlbum(named: "New", adding: [self.recent])
        }
    }

    @Test func limitedAccessCanSearch() async throws {
        let library = makeLibrary(.limited)
        #expect(library.hasAccess)
        #expect(library.isLimited)
        #expect(try await search(library) == ["recent", "old"])
    }

    @Test func allowingAccessGrantsIt() async {
        let library = makeLibrary(.notDetermined)
        #expect(!library.hasAccess)
        await library.requestAuthorization()
        #expect(library.authorizationStatus == .authorized)
    }

    @Test func sampleAccessIgnoresTheRealLibrary() {
        let library = makeLibrary(.denied)
        library.refreshAuthorizationStatus()
        #expect(library.authorizationStatus == .denied)
    }

    // MARK: Albums

    @Test func addingRemembersTheAlbumAndUpdatesIt() async throws {
        let library = makeLibrary()
        try await library.add([recent, old], to: bigVideos)

        #expect(library.lastAlbum == bigVideos)
        #expect(library.albumAddCount == 1)
        #expect(library.fetchAlbums().first { $0.id == "big" }?.assetCount == 2)
        #expect(library.albumTitles(containing: recent) == ["Big Videos"])
        #expect(library.albumTitles(containing: small).isEmpty)
    }

    @Test func addingTheSameVideosAgainDoesntCountThemTwice() async throws {
        let library = makeLibrary()
        try await library.add([recent], to: bigVideos)
        try await library.add([recent, old], to: bigVideos)

        #expect(library.albumAddCount == 2, "Each add counts, even to the same album")
        #expect(library.fetchAlbums().first { $0.id == "big" }?.assetCount == 2)
    }

    @Test func creatingAnAlbumAddsTheVideosAndRemembersIt() async throws {
        let library = makeLibrary()
        let album = try await library.createAlbum(named: "  Soccer  ", adding: [recent])

        #expect(album.title == "Soccer")
        #expect(library.fetchAlbums().contains { $0.id == album.id && $0.assetCount == 1 })
        #expect(library.lastAlbum == album)
        #expect(library.albumAddCount == 1)
    }

    @Test func blankAlbumNamesAreRejected() async {
        let library = makeLibrary()
        await #expect(throws: PhotoLibraryError.emptyAlbumName) {
            try await library.createAlbum(named: "   ", adding: [self.recent])
        }
        #expect(library.lastAlbum == nil)
    }

    // MARK: The last-used album

    @Test func lastAlbumIsSavedBetweenLaunches() async throws {
        try await makeLibrary().add([recent], to: vacation)
        // A new service, as on the next launch, with the same settings store.
        #expect(makeLibrary().lastAlbum == vacation)
    }

    @Test func lastAlbumResolvesToTheAlbumAsItIsNow() {
        let library = makeLibrary(lastAlbum: vacation)
        let renamed = AlbumInfo(id: "vacation", title: "Summer Trip", assetCount: 41)
        #expect(library.resolveLastAlbum(in: [bigVideos, renamed])?.title == "Summer Trip")
    }

    @Test func deletedLastAlbumResolvesToNothing() {
        let library = makeLibrary(lastAlbum: vacation)
        #expect(library.resolveLastAlbum(in: [bigVideos]) == nil)
    }

    // MARK: Deleting

    @Test func deletedVideosLeaveSearchesAndAlbums() async throws {
        let library = makeLibrary()
        try await library.add([recent, old], to: bigVideos)
        try await library.delete([recent])

        #expect(try await search(library) == ["old"])
        #expect(library.fetchAlbums().first { $0.id == "big" }?.assetCount == 1)
        #expect(library.albumTitles(containing: recent).isEmpty)
    }
}
