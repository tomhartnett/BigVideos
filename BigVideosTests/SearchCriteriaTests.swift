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
        (DateRange.lastThreeMonths, "2026-03-15T12:00:00Z"),
        (.lastYear, "2025-06-15T12:00:00Z"),
    ])
    func recentRangesHaveNoEnd(range: DateRange, earliest: String) {
        var criteria = SearchCriteria()
        criteria.dateRange = range
        let bounds = criteria.dateBounds(relativeTo: Self.now, calendar: Self.calendar)
        #expect(bounds == DateBounds(earliest: Self.date(earliest)))
    }

    @Test func anyDateIsUnbounded() {
        #expect(SearchCriteria().dateBounds(relativeTo: Self.now, calendar: Self.calendar) == .unbounded)
    }

    @Test func yearCoversJanuaryFirstThroughDecemberThirtyFirst() {
        var criteria = SearchCriteria()
        criteria.dateRange = .year
        criteria.year = 2024
        let bounds = criteria.dateBounds(relativeTo: Self.now, calendar: Self.calendar)
        #expect(!bounds.contains(Self.date("2023-12-31T23:59:59Z")))
        #expect(bounds.contains(Self.date("2024-01-01T00:00:00Z")))
        #expect(bounds.contains(Self.date("2024-12-31T23:59:59Z")))
        #expect(!bounds.contains(Self.date("2025-01-01T00:00:00Z")))
        #expect(!bounds.contains(nil))
    }

    @Test func yearIsGregorianInTheDevicesTimeZone() {
        var criteria = SearchCriteria()
        criteria.dateRange = .year
        criteria.year = 2024
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(secondsFromGMT: -5 * 3600)!
        #expect(criteria.dateBounds(relativeTo: Self.now, calendar: buddhist) == DateBounds(
            earliest: Self.date("2024-01-01T05:00:00Z"),
            latest: Self.date("2025-01-01T05:00:00Z")
        ))
    }

    @Test func yearsAreListedOnceNewestFirst() {
        let dates = ["2024-05-01T00:00:00Z", "2016-01-01T00:00:00Z", "2024-01-01T00:00:00Z", "0001-06-01T00:00:00Z"].map { Self.date($0) }
        #expect(SearchCriteria.years(of: dates, timeZone: .gmt) == [2024, 2016, 1])
    }

    @Test func yearsUseTheTimeZone() {
        let newYear = Self.date("2024-01-01T02:00:00Z")
        #expect(SearchCriteria.years(of: [newYear], timeZone: TimeZone(secondsFromGMT: -5 * 3600)!) == [2023])
    }

    @Test(arguments: [
        ([2024, 2016], 2024),
        ([2024, 2019], 2019),
        ([], 2019),
    ])
    func yearWithNoVideosMovesToTheNewestThatHasThem(yearsWithVideos: [Int], expected: Int) {
        var criteria = SearchCriteria()
        criteria.year = 2019
        criteria.yearTurnedOn(yearsWithVideos: yearsWithVideos)
        #expect(criteria.year == expected)
    }

    // MARK: The rule a search applies before reading sizes

    @Test func sharedAlbumVideosNeedTheOption() {
        var criteria = SearchCriteria()
        #expect(!criteria.admits(creationDate: Self.now, isInSharedAlbum: true, isInSkippedAlbum: false, dates: .unbounded))
        criteria.includesSharedAlbums = true
        #expect(criteria.admits(creationDate: Self.now, isInSharedAlbum: true, isInSkippedAlbum: false, dates: .unbounded))
    }

    @Test func videosInTheSkippedAlbumAreLeftOut() {
        let criteria = SearchCriteria()
        #expect(!criteria.admits(creationDate: Self.now, isInSharedAlbum: false, isInSkippedAlbum: true, dates: .unbounded))
    }

    @Test func earliestDateKeepsVideosCreatedOnOrAfterIt() {
        let criteria = SearchCriteria()
        let cutoff = Self.now
        func admits(_ date: Date?) -> Bool {
            criteria.admits(creationDate: date, isInSharedAlbum: false, isInSkippedAlbum: false, dates: DateBounds(earliest: cutoff))
        }
        #expect(admits(cutoff))
        #expect(admits(cutoff.addingTimeInterval(60)))
        #expect(!admits(cutoff.addingTimeInterval(-60)))
        // A video with no creation date can't be shown to be recent enough.
        #expect(!admits(nil))
    }

    @Test func withoutBoundsVideosWithNoDateAreKept() {
        let criteria = SearchCriteria()
        #expect(criteria.admits(creationDate: nil, isInSharedAlbum: false, isInSkippedAlbum: false, dates: .unbounded))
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
        (DateRange.anyDate, "Any Date", "Videos 1 GB or larger"),
        (.lastThreeMonths, "Last 3 Months", "Videos 1 GB or larger, from the last 3 months"),
        (.lastYear, "Last Year", "Videos 1 GB or larger, from the last year"),
        (.year, "2024", "Videos 1 GB or larger, from 2024"),
    ])
    func dateSummaries(range: DateRange, dateSummary: String, summary: String) {
        var criteria = SearchCriteria()
        criteria.dateRange = range
        criteria.year = 2024
        #expect(criteria.dateSummary == dateSummary)
        #expect(criteria.summary == summary)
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
