import Foundation
import Testing
@testable import BigVideos

struct VideoResultsTests {
    private let small = testVideo("small", gigabytes: 1, daysAgo: 10, duration: 600)
    private let large = testVideo("large", gigabytes: 3, daysAgo: 300, duration: 120)
    private let medium = testVideo("medium", gigabytes: 2, daysAgo: 100, duration: 3600)
    private let shared = testVideo("shared", gigabytes: 4, daysAgo: 50, duration: 30, isInSharedAlbum: true)

    private var all: [VideoItem] { [small, large, medium, shared] }

    // MARK: Sorting

    @Test(arguments: [
        (ResultSort.largestFirst, ["shared", "large", "medium", "small"]),
        (.smallestFirst, ["small", "medium", "large", "shared"]),
        (.oldestFirst, ["large", "medium", "shared", "small"]),
        (.newestFirst, ["small", "shared", "medium", "large"]),
        (.longestFirst, ["medium", "small", "large", "shared"]),
    ])
    func sortOrders(sort: ResultSort, expected: [String]) {
        #expect(sort.sorted(all).map(\.id) == expected)
    }

    @Test func videosWithoutDatesSortAsOldest() {
        let undated = VideoItem(sampleID: "undated", fileSize: 1, filename: "undated.mov",
                                creationDate: nil, duration: 1)
        #expect(ResultSort.oldestFirst.sorted([small, undated]).first?.id == "undated")
        #expect(ResultSort.newestFirst.sorted([small, undated]).last?.id == "undated")
    }

    // MARK: Selection

    @Test func sharedAlbumVideosCantBeChanged() {
        let results = VideoResults(items: all)
        #expect(results.changeable.map(\.id) == ["large", "medium", "small"])
    }

    @Test func selectedVideosFollowTheSortOrder() {
        var results = VideoResults(items: all)
        results.sort = .smallestFirst
        #expect(results.selected(["large", "small"]).map(\.id) == ["small", "large"])
    }

    @Test func selectAllSkipsSharedAlbumVideos() {
        let results = VideoResults(items: all)
        let selection = results.toggledSelectAll([])
        #expect(selection == ["small", "large", "medium"])
        #expect(results.allChangeableSelected(selection))
    }

    @Test func deselectAllAfterEverythingIsSelected() {
        let results = VideoResults(items: all)
        #expect(results.toggledSelectAll(["small", "large", "medium"]).isEmpty)
    }

    @Test func partialSelectionSelectsTheRest() {
        let results = VideoResults(items: all)
        #expect(!results.allChangeableSelected(["small"]))
        #expect(results.toggledSelectAll(["small"]) == ["small", "large", "medium"])
    }

    @Test func nothingToSelectWhenAllVideosAreShared() {
        let results = VideoResults(items: [shared])
        #expect(!results.allChangeableSelected([]))
        #expect(results.toggledSelectAll([]).isEmpty)
    }

    // MARK: Summary

    @Test func summaryCountsVideosAndSize() {
        let results = VideoResults(items: [small, medium])
        #expect(results.summary(selection: [], isSelecting: false) == "2 videos · 3 GB")
    }

    @Test func summaryForOneVideo() {
        let results = VideoResults(items: [large])
        #expect(results.summary(selection: [], isSelecting: false) == "1 video · 3 GB")
    }

    @Test func summaryMentionsSharedAlbumVideos() {
        let results = VideoResults(items: all)
        #expect(results.summary(selection: [], isSelecting: false) == "4 videos · 10 GB · 1 in shared albums")
    }

    @Test func summaryWhileSelecting() {
        let results = VideoResults(items: all)
        #expect(results.summary(selection: ["small", "medium"], isSelecting: true) == "2 of 4 videos selected · 3 GB")
        // With nothing selected yet, it shows the totals.
        #expect(results.summary(selection: [], isSelecting: true) == "4 videos · 10 GB · 1 in shared albums")
    }

    // MARK: Formatting

    @Test(arguments: [
        (TimeInterval(75), "1:15"),
        (5, "0:05"),
        (3725, "1:02:05"),
    ])
    func durations(seconds: TimeInterval, expected: String) {
        #expect(testVideo("v", gigabytes: 1, duration: seconds).formattedDuration == expected)
    }

    @Test func sizesUseDecimalUnits() {
        #expect(testVideo("v", gigabytes: 1.5).formattedSize == "1.5 GB")
    }

    @Test func albumsAreTheSameAlbumWhateverTheirCount() {
        let before = AlbumInfo(id: "big", title: "Big Videos", assetCount: 3)
        let after = AlbumInfo(id: "big", title: "Big Videos", assetCount: 8)
        #expect(before == after)
        #expect(Set([before, after]).count == 1)
    }
}
