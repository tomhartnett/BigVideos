import Foundation
@testable import BigVideos

/// Builds a sample video for tests. Sizes are in decimal gigabytes.
func testVideo(
    _ id: String,
    gigabytes: Double,
    daysAgo: Int = 30,
    duration: TimeInterval = 60,
    isInSharedAlbum: Bool = false,
    now: Date = .now
) -> VideoItem {
    VideoItem(
        sampleID: id,
        fileSize: Int64(gigabytes * 1_000_000_000),
        filename: "\(id).mov",
        creationDate: Calendar.current.date(byAdding: .day, value: -daysAgo, to: now),
        duration: duration,
        isInSharedAlbum: isInSharedAlbum
    )
}
