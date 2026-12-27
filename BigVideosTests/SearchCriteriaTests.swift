import Foundation
import Testing
@testable import BigVideos

struct SearchCriteriaTests {

    // MARK: Defaults and sizes

    @Test func defaultsFindVideosOneGigabyteOrLarger() {
        let criteria = SearchCriteria()
        #expect(criteria.minimumBytes == 1_000_000_000)
        #expect(criteria.maximumBytes == nil)
        #expect(criteria.dateRange == .anyDate)
        #expect(criteria.albumToSkip == nil)
        #expect(!criteria.includesSharedAlbums)
        #expect(criteria.validationMessage == nil)
    }

    @Test(arguments: [
        (500.0, SizeUnit.megabytes, Int64(500_000_000)),
        (1.5, .gigabytes, 1_500_000_000),
        (0.25, .gigabytes, 250_000_000),
        (0, .megabytes, 0),
    ])
    func minimumBytesUseDecimalUnits(size: Double, unit: SizeUnit, bytes: Int64) {
        var criteria = SearchCriteria()
        criteria.minimumSize = size
        criteria.minimumUnit = unit
        #expect(criteria.minimumBytes == bytes)
    }

    @Test func maximumBytesOnlyApplyWhenTurnedOn() {
        var criteria = SearchCriteria()
        criteria.maximumSize = 5
        #expect(criteria.maximumBytes == nil)
        criteria.usesMaximumSize = true
        #expect(criteria.maximumBytes == 5_000_000_000)
    }

    @Test(arguments: [
        (Int64(999_999_999), false),
        (1_000_000_000, true),
        (5_000_000_000, true),
        (5_000_000_001, false),
    ])
    func sizeRangeIncludesBothEnds(size: Int64, matches: Bool) {
        var criteria = SearchCriteria()
        criteria.usesMaximumSize = true
        criteria.maximumSize = 5
        #expect(criteria.matches(size: size) == matches)
    }

    @Test func withoutMaximumAnyLargerSizeMatches() {
        #expect(SearchCriteria().matches(size: .max))
    }

    // MARK: Validation

    @Test func maximumBelowMinimumIsInvalid() {
        var criteria = SearchCriteria()
        criteria.minimumSize = 5
        criteria.usesMaximumSize = true
        criteria.maximumSize = 2
        #expect(criteria.validationMessage == "The maximum size must be at least the minimum size.")
    }

    @Test func maximumEqualToMinimumIsValid() {
        var criteria = SearchCriteria()
        criteria.minimumSize = 1000
        criteria.minimumUnit = .megabytes
        criteria.usesMaximumSize = true
        criteria.maximumSize = 1
        criteria.maximumUnit = .gigabytes
        #expect(criteria.validationMessage == nil)
    }

    @Test func negativeSizesAreInvalid() {
        var criteria = SearchCriteria()
        criteria.minimumSize = -1
        #expect(criteria.validationMessage == "Sizes can't be negative.")
    }

    @Test func negativeMaximumIsIgnoredWhileTurnedOff() {
        var criteria = SearchCriteria()
        criteria.maximumSize = -1
        #expect(criteria.validationMessage == nil)
        criteria.usesMaximumSize = true
        #expect(criteria.validationMessage == "Sizes can't be negative.")
    }

    // MARK: Dates

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func date(_ text: String) -> Date {
        try! Date(text, strategy: .iso8601)
    }

    private static let now = date("2026-06-15T12:00:00Z")

    @Test(arguments: [
        (DateRange.lastThreeMonths, 6, DateUnit.months, "2026-03-15T12:00:00Z"),
        (.lastYear, 6, .months, "2025-06-15T12:00:00Z"),
        (.custom, 10, .days, "2026-06-05T12:00:00Z"),
        (.custom, 2, .weeks, "2026-06-01T12:00:00Z"),
        (.custom, 6, .months, "2025-12-15T12:00:00Z"),
        (.custom, 2, .years, "2024-06-15T12:00:00Z"),
    ])
    func cutoffDates(range: DateRange, amount: Int, unit: DateUnit, expected: String) {
        var criteria = SearchCriteria()
        criteria.dateRange = range
        criteria.customAmount = amount
        criteria.customUnit = unit
        #expect(criteria.cutoffDate(relativeTo: Self.now, calendar: Self.calendar) == Self.date(expected))
    }

    @Test func anyDateHasNoCutoff() {
        #expect(SearchCriteria().cutoffDate(relativeTo: Self.now, calendar: Self.calendar) == nil)
    }

    // MARK: The rule a search applies before reading sizes

    @Test func sharedAlbumVideosNeedTheOption() {
        var criteria = SearchCriteria()
        #expect(!criteria.admits(creationDate: Self.now, isInSharedAlbum: true, isInSkippedAlbum: false, cutoff: nil))
        criteria.includesSharedAlbums = true
        #expect(criteria.admits(creationDate: Self.now, isInSharedAlbum: true, isInSkippedAlbum: false, cutoff: nil))
    }

    @Test func videosInTheSkippedAlbumAreLeftOut() {
        let criteria = SearchCriteria()
        #expect(!criteria.admits(creationDate: Self.now, isInSharedAlbum: false, isInSkippedAlbum: true, cutoff: nil))
    }

    @Test func cutoffKeepsVideosCreatedOnOrAfterIt() {
        let criteria = SearchCriteria()
        let cutoff = Self.now
        func admits(_ date: Date?) -> Bool {
            criteria.admits(creationDate: date, isInSharedAlbum: false, isInSkippedAlbum: false, cutoff: cutoff)
        }
        #expect(admits(cutoff))
        #expect(admits(cutoff.addingTimeInterval(60)))
        #expect(!admits(cutoff.addingTimeInterval(-60)))
        // A video with no creation date can't be shown to be recent enough.
        #expect(!admits(nil))
    }

    @Test func withoutCutoffVideosWithNoDateAreKept() {
        let criteria = SearchCriteria()
        #expect(criteria.admits(creationDate: nil, isInSharedAlbum: false, isInSkippedAlbum: false, cutoff: nil))
    }

    // MARK: Summaries

    @Test func sizeSummaries() {
        var criteria = SearchCriteria()
        #expect(criteria.sizeSummary == "1 GB or larger")
        criteria.minimumSize = 500
        criteria.minimumUnit = .megabytes
        criteria.usesMaximumSize = true
        criteria.maximumSize = 1.5
        #expect(criteria.sizeSummary == "500 MB to 1.5 GB")
    }

    @Test(arguments: [
        (DateRange.anyDate, 6, DateUnit.months, "Any Date"),
        (.lastThreeMonths, 6, .months, "Last 3 Months"),
        (.lastYear, 6, .months, "Last Year"),
        (.custom, 6, .months, "Last 6 Months"),
        (.custom, 1, .weeks, "Last Week"),
        (.custom, 1, .days, "Last Day"),
    ])
    func dateSummaries(range: DateRange, amount: Int, unit: DateUnit, expected: String) {
        var criteria = SearchCriteria()
        criteria.dateRange = range
        criteria.customAmount = amount
        criteria.customUnit = unit
        #expect(criteria.dateSummary == expected)
    }

    @Test func summaryListsEveryActiveOption() {
        var criteria = SearchCriteria()
        #expect(criteria.summary == "Videos 1 GB or larger")
        criteria.dateRange = .lastYear
        criteria.includesSharedAlbums = true
        criteria.skipsAlbum = true
        criteria.excludedAlbum = AlbumInfo(id: "a", title: "Big Videos", assetCount: 3)
        #expect(criteria.summary == "Videos 1 GB or larger, from the last year, including shared albums, not in \u{201C}Big Videos\u{201D}")
    }

    // MARK: Skipping an album

    private static let bigVideos = AlbumInfo(id: "big", title: "Big Videos", assetCount: 3)
    private static let vacation = AlbumInfo(id: "vacation", title: "Vacation", assetCount: 40)

    @Test func albumToSkipNeedsTheSwitch() {
        var criteria = SearchCriteria()
        criteria.excludedAlbum = Self.bigVideos
        #expect(criteria.albumToSkip == nil)
        criteria.skipsAlbum = true
        #expect(criteria.albumToSkip == Self.bigVideos)
    }

    @Test func addingToAnAlbumSkipsItFromThenOn() {
        var criteria = SearchCriteria()
        criteria.excludedAlbum = Self.vacation
        let updated = AlbumInfo(id: "big", title: "Big Videos", assetCount: 8)
        criteria.refreshAlbumToSkip(albums: [updated, Self.vacation], justAddedTo: Self.bigVideos)
        #expect(criteria.skipsAlbum)
        // Uses the album as it is now, with its new count.
        #expect(criteria.excludedAlbum?.assetCount == 8)
        #expect(criteria.albumToSkip == Self.bigVideos)
    }

    @Test func addingToAnAlbumThatWasThenDeletedKeepsTheChoice() {
        var criteria = SearchCriteria()
        criteria.excludedAlbum = Self.vacation
        criteria.refreshAlbumToSkip(albums: [Self.vacation], justAddedTo: Self.bigVideos)
        #expect(!criteria.skipsAlbum)
        #expect(criteria.excludedAlbum == Self.vacation)
    }

    @Test func renamedAlbumIsPickedUp() {
        var criteria = SearchCriteria()
        criteria.excludedAlbum = Self.vacation
        let renamed = AlbumInfo(id: "vacation", title: "Summer Trip", assetCount: 40)
        criteria.refreshAlbumToSkip(albums: [renamed], justAddedTo: nil)
        #expect(criteria.excludedAlbum?.title == "Summer Trip")
    }

    @Test func deletedAlbumIsCleared() {
        var criteria = SearchCriteria()
        criteria.skipsAlbum = true
        criteria.excludedAlbum = Self.vacation
        criteria.refreshAlbumToSkip(albums: [Self.bigVideos], justAddedTo: nil)
        #expect(criteria.excludedAlbum == nil)
        #expect(criteria.albumToSkip == nil)
    }

    @Test func turningSkippingOnStartsWithTheLastAlbum() {
        var criteria = SearchCriteria()
        criteria.skippingTurnedOn(lastAlbum: Self.bigVideos)
        #expect(criteria.excludedAlbum == nil, "Nothing changes while the switch is off")
        criteria.skipsAlbum = true
        criteria.skippingTurnedOn(lastAlbum: Self.bigVideos)
        #expect(criteria.excludedAlbum == Self.bigVideos)
    }

    @Test func turningSkippingOnKeepsAnEarlierChoice() {
        var criteria = SearchCriteria()
        criteria.excludedAlbum = Self.vacation
        criteria.skipsAlbum = true
        criteria.skippingTurnedOn(lastAlbum: Self.bigVideos)
        #expect(criteria.excludedAlbum == Self.vacation)
    }
}
