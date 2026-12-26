import Foundation
import Photos

/// A video in the photo library that matched a search, with its storage size.
nonisolated struct VideoItem: Identifiable, Hashable, @unchecked Sendable {
    /// The asset's local identifier.
    let id: String
    /// The video in the photo library. `nil` for sample videos in SwiftUI
    /// previews, which have no thumbnail and can't be played.
    let asset: PHAsset?
    /// Total bytes used by the video's resources (original plus any edited version).
    let fileSize: Int64
    let filename: String
    let creationDate: Date?
    let duration: TimeInterval
    let pixelWidth: Int
    let pixelHeight: Int
    let isFavorite: Bool
    /// In a shared album someone else owns. These can be watched, but can't be
    /// added to the user's albums or deleted (PhotoKit fails with error 3300).
    let isInSharedAlbum: Bool

    init(asset: PHAsset, fileSize: Int64, filename: String) {
        self.id = asset.localIdentifier
        self.asset = asset
        self.fileSize = fileSize
        self.filename = filename
        self.creationDate = asset.creationDate
        self.duration = asset.duration
        self.pixelWidth = asset.pixelWidth
        self.pixelHeight = asset.pixelHeight
        self.isFavorite = asset.isFavorite
        self.isInSharedAlbum = asset.sourceType.contains(.typeCloudShared)
    }

    /// A video with no photo library asset, for SwiftUI previews.
    init(
        sampleID id: String,
        fileSize: Int64,
        filename: String,
        creationDate: Date?,
        duration: TimeInterval,
        pixelWidth: Int = 3840,
        pixelHeight: Int = 2160,
        isFavorite: Bool = false,
        isInSharedAlbum: Bool = false
    ) {
        self.id = id
        self.asset = nil
        self.fileSize = fileSize
        self.filename = filename
        self.creationDate = creationDate
        self.duration = duration
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isFavorite = isFavorite
        self.isInSharedAlbum = isInSharedAlbum
    }

    var pixelSize: String { "\(pixelWidth) × \(pixelHeight)" }

    static let sharedAlbumExplanation = "This video is in a shared album that someone else owns. You can watch it, but you can't add it to your albums or delete it. To stop seeing it, unsubscribe from the shared album in Photos, or ask its owner to remove it."

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var formattedDuration: String {
        Duration.seconds(duration).formatted(.time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    static func == (lhs: VideoItem, rhs: VideoItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

nonisolated enum ResultSort: String, CaseIterable, Identifiable, Sendable {
    case largestFirst = "Largest First"
    case smallestFirst = "Smallest First"
    case oldestFirst = "Oldest First"
    case newestFirst = "Newest First"
    case longestFirst = "Longest First"

    var id: Self { self }

    func sorted(_ items: [VideoItem]) -> [VideoItem] {
        switch self {
        case .largestFirst: items.sorted { $0.fileSize > $1.fileSize }
        case .smallestFirst: items.sorted { $0.fileSize < $1.fileSize }
        case .oldestFirst: items.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        case .newestFirst: items.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        case .longestFirst: items.sorted { $0.duration > $1.duration }
        }
    }
}

/// A user album that videos can be added to.
nonisolated struct AlbumInfo: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let title: String
    let assetCount: Int

    // Identity is the album itself, so a selection survives a refresh that
    // changes the album's video count.
    static func == (lhs: AlbumInfo, rhs: AlbumInfo) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
