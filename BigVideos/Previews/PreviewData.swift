import Photos

// Sample data for SwiftUI previews. Nothing here touches the photo library.

extension VideoItem {
    /// Videos of a range of sizes, dates and resolutions, two of them from shared albums.
    static let samples: [VideoItem] = [
        VideoItem(sampleID: "sample-1", fileSize: 7_800_000_000, filename: "IMG_4821.MOV",
                  creationDate: daysAgo(400), duration: 872, isFavorite: true),
        VideoItem(sampleID: "sample-2", fileSize: 5_200_000_000, filename: "Graduation.mov",
                  creationDate: daysAgo(220), duration: 3612),
        VideoItem(sampleID: "sample-3", fileSize: 4_400_000_000, filename: "Recital 2024.mov",
                  creationDate: daysAgo(500), duration: 1510, isInSharedAlbum: true),
        VideoItem(sampleID: "sample-4", fileSize: 3_400_000_000, filename: "IMG_3307.MOV",
                  creationDate: daysAgo(30), duration: 545),
        VideoItem(sampleID: "sample-5", fileSize: 2_100_000_000, filename: "Beach Day.mp4",
                  creationDate: daysAgo(700), duration: 760, pixelWidth: 1920, pixelHeight: 1080),
        VideoItem(sampleID: "sample-6", fileSize: 1_600_000_000, filename: "IMG_5012.MOV",
                  creationDate: daysAgo(10), duration: 258, pixelWidth: 2160, pixelHeight: 3840),
        VideoItem(sampleID: "sample-7", fileSize: 1_200_000_000, filename: "Holiday Concert.mov",
                  creationDate: daysAgo(370), duration: 1205, pixelWidth: 1920, pixelHeight: 1080,
                  isInSharedAlbum: true),
        VideoItem(sampleID: "sample-8", fileSize: 820_000_000, filename: "IMG_1180.MOV",
                  creationDate: daysAgo(95), duration: 150),
    ]

    private static func daysAgo(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
    }
}

extension AlbumInfo {
    static let samples: [AlbumInfo] = [
        AlbumInfo(id: "album-big-videos", title: "Big Videos", assetCount: 18),
        AlbumInfo(id: "album-vacation", title: "Vacation 2025", assetCount: 214),
        AlbumInfo(id: "album-soccer", title: "Kids\u{2019} Soccer", assetCount: 37),
    ]
}

extension PhotoLibraryService {
    /// A library of sample albums and videos. Searching, adding to albums and
    /// deleting work on the samples, so previews can be tapped through.
    static func preview(
        _ status: PHAuthorizationStatus = .authorized,
        albums: [AlbumInfo] = AlbumInfo.samples,
        lastAlbum: AlbumInfo? = AlbumInfo.samples.first,
        videos: [VideoItem] = VideoItem.samples
    ) -> PhotoLibraryService {
        PhotoLibraryService(sampleStatus: status, albums: albums, lastAlbum: lastAlbum, videos: videos)
    }
}
