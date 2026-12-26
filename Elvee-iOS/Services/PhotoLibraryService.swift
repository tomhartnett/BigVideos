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

    var hasAccess: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    var isLimited: Bool { authorizationStatus == .limited }

    // MARK: Authorization

    func refreshAuthorizationStatus() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async {
        authorizationStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Lets a user with limited access change which items Elvee can see.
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
        let cutoff = criteria.cutoffDate()

        let task = Task.detached(priority: .userInitiated) {
            try PhotoKit.findVideos(
                matching: criteria,
                cutoff: cutoff,
                progress: { value in Task { @MainActor in progress(value) } }
            )
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    // MARK: Albums

    func fetchAlbums() -> [AlbumInfo] {
        PhotoKit.userAlbums()
    }

    func albumTitles(containing item: VideoItem) -> [String] {
        PhotoKit.albumTitles(containing: item.asset)
    }

    /// Creates an album containing the videos and returns it.
    @discardableResult
    func createAlbum(named title: String, adding items: [VideoItem]) async throws -> AlbumInfo {
        try ensureAccess()
        let id = try await PhotoKit.createAlbum(named: title, assetIDs: items.map(\.id))
        let album = AlbumInfo(id: id, title: title.trimmingCharacters(in: .whitespacesAndNewlines), assetCount: items.count)
        rememberLastAlbum(album)
        return album
    }

    func add(_ items: [VideoItem], to album: AlbumInfo) async throws {
        try ensureAccess()
        try await PhotoKit.add(assetIDs: items.map(\.id), toAlbumID: album.id)
        rememberLastAlbum(album)
    }

    // MARK: Last-used album

    private static let lastAlbumKey = "lastAlbum"

    /// The album videos were most recently added to, saved between launches.
    /// May refer to an album that has since been deleted; see `resolveLastAlbum(in:)`.
    private(set) var lastAlbum: AlbumInfo? = {
        guard let data = UserDefaults.standard.data(forKey: lastAlbumKey) else { return nil }
        return try? JSONDecoder().decode(AlbumInfo.self, from: data)
    }()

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
        if let data = try? JSONEncoder().encode(album) {
            UserDefaults.standard.set(data, forKey: Self.lastAlbumKey)
        }
    }

    // MARK: Deletion

    /// Deletes videos from the library. iOS asks the user to confirm. Deleted
    /// videos go to Recently Deleted.
    func delete(_ items: [VideoItem]) async throws {
        try ensureAccess()
        try await PhotoKit.delete(assetIDs: items.map(\.id))
    }

    private func ensureAccess() throws {
        refreshAuthorizationStatus()
        guard hasAccess else { throw PhotoLibraryError.accessDenied }
    }
}

nonisolated enum PhotoLibraryError: LocalizedError {
    case accessDenied
    case albumNotFound
    case emptyAlbumName

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            "Big Video Search doesn't have permission to access your photo library. You can allow access in Settings."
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
        cutoff: Date?,
        progress: (Double) -> Void
    ) throws -> [VideoItem] {
        let excludedIDs = try criteria.excludedAlbum.map { try assetIDs(inAlbumWithID: $0.id) } ?? []

        let options = PHFetchOptions()
        options.includeAssetSourceTypes = criteria.includesSharedAlbums
            ? [.typeUserLibrary, .typeCloudShared, .typeiTunesSynced]
            : [.typeUserLibrary, .typeiTunesSynced]
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        if let cutoff {
            options.predicate = NSPredicate(format: "creationDate >= %@", cutoff as NSDate)
        }

        let assets = PHAsset.fetchAssets(with: .video, options: options)
        let total = assets.count
        var results: [VideoItem] = []
        var lastReported = -1

        for index in 0..<total {
            try Task.checkCancellation()
            let asset = assets.object(at: index)
            // Check the album first: reading file sizes is the slow part.
            if !excludedIDs.contains(asset.localIdentifier) {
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
