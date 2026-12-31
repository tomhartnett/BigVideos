import AVFoundation
import Observation
import Photos
import PhotosUI
import UIKit

/// App-wide access to the photo library: authorization, searching, albums and deletion.
@Observable
final class PhotoLibraryService {
    private(set) var authorizationStatus: PHAuthorizationStatus =
        PHPhotoLibrary.authorizationStatus(for: .readWrite)

    /// Set only for SwiftUI previews and tests: sample albums and videos stand in
    /// for the photo library, so they never touch PhotoKit or ask for access.
    private var sample: SampleLibrary?

    /// Where the last-used album is saved. `nil` saves nothing, as in previews.
    private let defaults: UserDefaults?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lastAlbum = Self.loadLastAlbum(from: defaults)
    }

    /// A library backed by sample data, for SwiftUI previews and tests.
    /// - Parameters:
    ///   - lastAlbum: The last-used album. When `nil`, it's loaded from `defaults`.
    ///   - defaults: Where to save the last-used album, or `nil` to save nothing.
    ///   - searchStepDelay: How long each tenth of a sample search takes, so
    ///     previews show the progress overlay. Tests pass `.zero`.
    init(
        sampleStatus: PHAuthorizationStatus,
        albums: [AlbumInfo] = [],
        lastAlbum: AlbumInfo? = nil,
        videos: [VideoItem] = [],
        defaults: UserDefaults? = nil,
        searchStepDelay: Duration = .milliseconds(60)
    ) {
        sample = SampleLibrary(albums: albums, videos: videos, stepDelay: searchStepDelay)
        authorizationStatus = sampleStatus
        self.defaults = defaults
        self.lastAlbum = lastAlbum ?? defaults.flatMap { Self.loadLastAlbum(from: $0) }
    }

    var hasAccess: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    var isLimited: Bool { authorizationStatus == .limited }

    // MARK: Authorization

    func refreshAuthorizationStatus() {
        guard sample == nil else { return }
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async {
        guard sample == nil else {
            authorizationStatus = .authorized
            return
        }
        authorizationStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Lets a user with limited access change which items the app can see.
    ///
    /// The picker's method is an Objective-C category in PhotosUI, which importing
    /// alone doesn't link: the linker sees no symbols used and drops the framework,
    /// and the call crashes. Link Binary With Libraries includes it explicitly.
    func presentLimitedLibraryPicker() {
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }

    /// Opens the Photos app. iOS has no public API to open Photos at a specific
    /// asset, so this opens the app itself.
    func openPhotosApp() {
        guard let url = URL(string: "photos-redirect://") else { return }
        UIApplication.shared.open(url)
    }

    // MARK: Search

    /// Finds videos matching the criteria. `progress` is called on the main actor
    /// with values from 0 to 1 while file sizes are read.
    func search(
        _ criteria: SearchCriteria,
        progress: @escaping @MainActor (Double) -> Void
    ) async throws -> [VideoItem] {
        try ensureAccess()
        let dates = criteria.dateBounds()
        if let sample {
            return try await sample.search(criteria, dates: dates, progress: progress)
        }

        let task = Task.detached(priority: .userInitiated) {
            try PhotoKit.findVideos(
                matching: criteria,
                dates: dates,
                progress: { value in Task { @MainActor in progress(value) } }
            )
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// The years that have videos of any size, newest first. Reads every video's
    /// date but not its size, so it's much faster than a search.
    func videoYears(includingSharedAlbums: Bool) async -> [Int] {
        if let sample {
            let videos = sample.videos.filter { includingSharedAlbums || !$0.isInSharedAlbum }
            return SearchCriteria.years(of: videos.compactMap(\.creationDate))
        }
        return await Task.detached(priority: .userInitiated) {
            PhotoKit.videoYears(includingSharedAlbums: includingSharedAlbums)
        }.value
    }

    // MARK: Albums

    func fetchAlbums() -> [AlbumInfo] {
        sample?.albums ?? PhotoKit.userAlbums()
    }

    func albumTitles(containing item: VideoItem) -> [String] {
        if let sample { return sample.albumTitles(containing: item) }
        guard let asset = item.asset else { return [] }
        return PhotoKit.albumTitles(containing: asset)
    }

    /// Creates an album containing the videos and returns it.
    @discardableResult
    func createAlbum(named title: String, adding items: [VideoItem]) async throws -> AlbumInfo {
        try ensureAccess()
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let album: AlbumInfo
        if sample != nil {
            guard !trimmed.isEmpty else { throw PhotoLibraryError.emptyAlbumName }
            album = AlbumInfo(id: UUID().uuidString, title: trimmed, assetCount: 0)
            sample?.albums.append(album)
            sample?.add(items, toAlbumID: album.id)
        } else {
            let id = try await PhotoKit.createAlbum(named: title, assetIDs: items.map(\.id))
            album = AlbumInfo(id: id, title: trimmed, assetCount: items.count)
        }
        rememberLastAlbum(album)
        return album
    }

    func add(_ items: [VideoItem], to album: AlbumInfo) async throws {
        try ensureAccess()
        if sample != nil {
            sample?.add(items, toAlbumID: album.id)
        } else {
            try await PhotoKit.add(assetIDs: items.map(\.id), toAlbumID: album.id)
        }
        rememberLastAlbum(album)
    }

    // MARK: Last-used album

    private static let lastAlbumKey = "lastAlbum"

    /// The album videos were most recently added to, saved between launches.
    /// May refer to an album that has since been deleted; see `resolveLastAlbum(in:)`.
    private(set) var lastAlbum: AlbumInfo?

    private static func loadLastAlbum(from defaults: UserDefaults) -> AlbumInfo? {
        guard let data = defaults.data(forKey: lastAlbumKey) else { return nil }
        return try? JSONDecoder().decode(AlbumInfo.self, from: data)
    }

    /// The last-used album as it is now (current title and count), or `nil`
    /// if it no longer exists.
    func resolveLastAlbum(in albums: [AlbumInfo]) -> AlbumInfo? {
        guard let lastAlbum else { return nil }
        return albums.first { $0.id == lastAlbum.id }
    }

    /// Increases each time videos are added to an album, so screens can tell
    /// that an add happened even when it was to the same album as before.
    private(set) var albumAddCount = 0

    private func rememberLastAlbum(_ album: AlbumInfo) {
        lastAlbum = album
        albumAddCount += 1
        if let defaults, let data = try? JSONEncoder().encode(album) {
            defaults.set(data, forKey: Self.lastAlbumKey)
        }
    }

    // MARK: Deletion

    /// Deletes videos from the library. iOS asks the user to confirm. Deleted
    /// videos go to Recently Deleted.
    func delete(_ items: [VideoItem]) async throws {
        try ensureAccess()
        if sample != nil {
            sample?.delete(items)
        } else {
            try await PhotoKit.delete(assetIDs: items.map(\.id))
        }
    }

    private func ensureAccess() throws {
        refreshAuthorizationStatus()
        guard hasAccess else { throw PhotoLibraryError.accessDenied }
    }
}

/// Sample albums and videos that stand in for the photo library in SwiftUI
/// previews. Searching, adding to albums and deleting all work on this data.
private struct SampleLibrary {
    var albums: [AlbumInfo]
    var videos: [VideoItem]
    var stepDelay: Duration
    /// The sample videos in each album, by album id.
    var albumContents: [String: Set<String>] = [:]

    func search(
        _ criteria: SearchCriteria,
        dates: DateBounds,
        progress: @escaping @MainActor (Double) -> Void
    ) async throws -> [VideoItem] {
        // Step the progress bar so the search overlay shows in the preview.
        for step in 1...10 {
            try await Task.sleep(for: stepDelay)
            progress(Double(step) / 10)
        }
        let skipped = criteria.albumToSkip.map { albumContents[$0.id] ?? [] } ?? []
        return videos.filter { video in
            criteria.admits(
                creationDate: video.creationDate,
                isInSharedAlbum: video.isInSharedAlbum,
                isInSkippedAlbum: skipped.contains(video.id),
                dates: dates
            ) && criteria.matches(size: video.fileSize)
        }
    }

    func albumTitles(containing item: VideoItem) -> [String] {
        albums.filter { albumContents[$0.id]?.contains(item.id) == true }.map(\.title)
    }

    mutating func add(_ items: [VideoItem], toAlbumID albumID: String) {
        let added = Set(items.map(\.id)).subtracting(albumContents[albumID] ?? [])
        albumContents[albumID, default: []].formUnion(added)
        changeCount(ofAlbumID: albumID, by: added.count)
    }

    mutating func delete(_ items: [VideoItem]) {
        let ids = Set(items.map(\.id))
        videos.removeAll { ids.contains($0.id) }
        for (albumID, contents) in albumContents {
            let removed = contents.intersection(ids)
            albumContents[albumID] = contents.subtracting(removed)
            changeCount(ofAlbumID: albumID, by: -removed.count)
        }
    }

    private mutating func changeCount(ofAlbumID albumID: String, by change: Int) {
        guard change != 0, let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        let album = albums[index]
        albums[index] = AlbumInfo(id: album.id, title: album.title, assetCount: max(album.assetCount + change, 0))
    }
}

nonisolated enum PhotoLibraryError: LocalizedError {
    case accessDenied
    case albumNotFound
    case emptyAlbumName

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            "Big Videos doesn't have permission to access your photo library. You can allow access in Settings."
        case .albumNotFound:
            "That album could not be found. It may have been deleted."
        case .emptyAlbumName:
            "Please enter a name for the album."
        }
    }

    static func isUserCancellation(_ error: Error) -> Bool {
        (error as? PHPhotosError)?.code == .userCancelled
    }

    /// Converts PhotoKit errors into messages a user can act on.
    static func message(for error: Error) -> String {
        if let error = error as? PhotoLibraryError {
            return error.errorDescription ?? error.localizedDescription
        }
        if let error = error as? PHPhotosError {
            switch error.code {
            case .accessUserDenied, .accessRestricted:
                return PhotoLibraryError.accessDenied.errorDescription!
            case .userCancelled:
                return "The action was cancelled."
            case .changeNotSupported:
                return "Some of these videos can't be changed. Videos in shared albums that someone else owns can't be added to your albums or deleted."
            case .networkAccessRequired, .networkError:
                return "Some videos are stored in iCloud and couldn't be downloaded. Check your connection and try again."
            default:
                break
            }
        }
        return error.localizedDescription
    }
}

/// Thin, nonisolated wrappers around PhotoKit. PhotoKit calls its handlers on
/// background queues, so these must not inherit main-actor isolation.
nonisolated enum PhotoKit {
    static func findVideos(
        matching criteria: SearchCriteria,
        dates: DateBounds,
        progress: (Double) -> Void
    ) throws -> [VideoItem] {
        let excludedIDs = try criteria.albumToSkip.map { try assetIDs(inAlbumWithID: $0.id) } ?? []

        let options = PHFetchOptions()
        options.includeAssetSourceTypes = sourceTypes(includingSharedAlbums: criteria.includesSharedAlbums)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        // Narrows the fetch; `admits` below is the full rule.
        var datePredicates: [NSPredicate] = []
        if let earliest = dates.earliest {
            datePredicates.append(NSPredicate(format: "creationDate >= %@", earliest as NSDate))
        }
        if let latest = dates.latest {
            datePredicates.append(NSPredicate(format: "creationDate < %@", latest as NSDate))
        }
        if !datePredicates.isEmpty {
            options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: datePredicates)
        }

        let assets = PHAsset.fetchAssets(with: .video, options: options)
        let total = assets.count
        var results: [VideoItem] = []
        var lastReported = -1

        for index in 0..<total {
            try Task.checkCancellation()
            let asset = assets.object(at: index)
            // The fetch options already narrow by date and source; `admits` is the
            // full rule. Check it first: reading file sizes is the slow part.
            let admitted = criteria.admits(
                creationDate: asset.creationDate,
                isInSharedAlbum: asset.sourceType.contains(.typeCloudShared),
                isInSkippedAlbum: excludedIDs.contains(asset.localIdentifier),
                dates: dates
            )
            if admitted {
                let (size, filename) = sizeAndFilename(of: asset)
                if criteria.matches(size: size) {
                    results.append(VideoItem(asset: asset, fileSize: size, filename: filename))
                }
            }
            let percent = (index + 1) * 100 / total
            if percent != lastReported {
                lastReported = percent
                progress(Double(index + 1) / Double(total))
            }
        }
        return results
    }

    private static func sourceTypes(includingSharedAlbums: Bool) -> PHAssetSourceType {
        includingSharedAlbums
            ? [.typeUserLibrary, .typeCloudShared, .typeiTunesSynced]
            : [.typeUserLibrary, .typeiTunesSynced]
    }

    /// The years that have videos, newest first.
    static func videoYears(includingSharedAlbums: Bool) -> [Int] {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = sourceTypes(includingSharedAlbums: includingSharedAlbums)
        var dates: [Date] = []
        PHAsset.fetchAssets(with: .video, options: options).enumerateObjects { asset, _, _ in
            if let date = asset.creationDate { dates.append(date) }
        }
        return SearchCriteria.years(of: dates)
    }

    /// The local identifiers of every asset in an album.
    static func assetIDs(inAlbumWithID albumID: String) throws -> Set<String> {
        guard let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject else {
            throw PhotoLibraryError.albumNotFound
        }
        var ids = Set<String>()
        PHAsset.fetchAssets(in: album, options: nil).enumerateObjects { asset, _, _ in
            ids.insert(asset.localIdentifier)
        }
        return ids
    }

    /// Total bytes used by an asset's resources and its original filename.
    /// `fileSize` isn't public API on PHAssetResource, but is reliably available via KVC.
    static func sizeAndFilename(of asset: PHAsset) -> (Int64, String) {
        let resources = PHAssetResource.assetResources(for: asset)
        let size = resources.reduce(Int64(0)) { total, resource in
            total + ((resource.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0)
        }
        let original = resources.first { $0.type == .video }
            ?? resources.first { $0.type == .fullSizeVideo }
            ?? resources.first
        return (size, original?.originalFilename ?? "Untitled Video")
    }

    static func userAlbums() -> [AlbumInfo] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "localizedTitle", ascending: true)]
        let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options)
        var albums: [AlbumInfo] = []
        collections.enumerateObjects { collection, _, _ in
            guard collection.canPerform(.addContent) else { return }
            albums.append(AlbumInfo(
                id: collection.localIdentifier,
                title: collection.localizedTitle ?? "Untitled Album",
                assetCount: PHAsset.fetchAssets(in: collection, options: nil).count
            ))
        }
        return albums
    }

    static func albumTitles(containing asset: PHAsset) -> [String] {
        let collections = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        var titles: [String] = []
        collections.enumerateObjects { collection, _, _ in
            if let title = collection.localizedTitle { titles.append(title) }
        }
        return titles.sorted()
    }

    /// Creates an album with the assets and returns its local identifier.
    static func createAlbum(named title: String, assetIDs: [String]) async throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PhotoLibraryError.emptyAlbumName }
        let createdID = CreatedID()
        try await PHPhotoLibrary.shared().performChanges {
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: trimmed)
            request.addAssets(assets)
            createdID.value = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        return createdID.value
    }

    /// Carries the new album's identifier out of the change block, which
    /// PhotoKit runs on its own queue before `performChanges` returns.
    private final class CreatedID: @unchecked Sendable {
        var value = ""
    }

    static func add(assetIDs: [String], toAlbumID albumID: String) async throws {
        guard let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject else {
            throw PhotoLibraryError.albumNotFound
        }
        try await PHPhotoLibrary.shared().performChanges {
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
            PHAssetCollectionChangeRequest(for: album)?.addAssets(assets)
        }
    }

    static func delete(assetIDs: [String]) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }

    static func thumbnail(for asset: PHAsset, size: CGSize) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset, targetSize: size, contentMode: .aspectFill, options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    static func playerItem(for asset: PHAsset) async throws -> AVPlayerItem {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, info in
                if let item {
                    continuation.resume(returning: item)
                } else {
                    let error = info?[PHImageErrorKey] as? Error
                        ?? PHPhotosError(.networkAccessRequired)
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
