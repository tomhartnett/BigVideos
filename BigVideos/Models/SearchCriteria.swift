import Foundation

/// Units for the minimum file size. Decimal units, matching how iOS and the
/// Photos app report storage.
nonisolated enum SizeUnit: String, CaseIterable, Identifiable, Codable, Sendable {
    case megabytes = "MB"
    case gigabytes = "GB"

    var id: Self { self }

    var bytes: Int64 {
        switch self {
        case .megabytes: 1_000_000
        case .gigabytes: 1_000_000_000
        }
    }
}

/// When a video must have been created.
nonisolated enum DateRange: String, CaseIterable, Identifiable, Codable, Sendable {
    case anyDate = "Any Date"
    case lastThreeMonths = "Last 3 Months"
    case lastYear = "Last Year"
    case year = "By Year"

    var id: Self { self }
}

/// The creation dates a search keeps: on or after `earliest` and before
/// `latest`. A `nil` bound doesn't limit the search on that side.
nonisolated struct DateBounds: Equatable, Sendable {
    var earliest: Date?
    var latest: Date?

    static let unbounded = DateBounds()

    func contains(_ date: Date?) -> Bool {
        if earliest == nil, latest == nil { return true }
        // A video with no creation date can't be shown to fall within the bounds.
        guard let date else { return false }
        if let earliest, date < earliest { return false }
        if let latest, date >= latest { return false }
        return true
    }
}

nonisolated struct SearchCriteria: Equatable, Codable, Sendable {
    var minimumSize: Double = 1
    var minimumUnit: SizeUnit = .gigabytes

    var usesMaximumSize = false
    var maximumSize: Double = 10
    var maximumUnit: SizeUnit = .gigabytes

    var dateRange: DateRange = .anyDate
    /// Used when `dateRange` is `.year`: the calendar year to search.
    var year = Self.currentYear

    /// The years the dates fall in, newest first, each listed once.
    static func years(of dates: some Sequence<Date>, timeZone: TimeZone = .current) -> [Int] {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return Set(dates.map { gregorian.component(.year, from: $0) }).sorted(by: >)
    }

    /// By Year is on and the years have loaded: if the chosen year has no videos, start with the newest that does.
    mutating func yearTurnedOn(yearsWithVideos: [Int]) {
        if !yearsWithVideos.contains(year), let newest = yearsWithVideos.max() {
            year = newest
        }
    }

    /// Years are always Gregorian, whatever calendar the device uses.
    static var currentYear: Int {
        Calendar(identifier: .gregorian).component(.year, from: .now)
    }

    /// Whether to leave out videos already in `excludedAlbum`.
    var skipsAlbum = false
    /// The album to skip. Kept while `skipsAlbum` is off, so turning it back on
    /// restores the choice. Use `albumToSkip` for what a search actually skips.
    var excludedAlbum: AlbumInfo?

    /// The album whose videos a search leaves out, or `nil` to skip nothing.
    var albumToSkip: AlbumInfo? { skipsAlbum ? excludedAlbum : nil }

    /// Include videos from shared albums owned by other people. They can't be
    /// added to albums or deleted, so they're off by default.
    var includesSharedAlbums = false

    var minimumBytes: Int64 {
        Int64((max(minimumSize, 0) * Double(minimumUnit.bytes)).rounded())
    }

    /// The largest size to include, or `nil` for no upper limit.
    var maximumBytes: Int64? {
        guard usesMaximumSize else { return nil }
        return Int64((max(maximumSize, 0) * Double(maximumUnit.bytes)).rounded())
    }

    /// Explains why the criteria can't be searched, or `nil` if they're valid.
    var validationMessage: String? {
        if minimumSize < 0 || (usesMaximumSize && maximumSize < 0) {
            return "Sizes can't be negative."
        }
        if let maximumBytes, maximumBytes < minimumBytes {
            return "The maximum size must be at least the minimum size."
        }
        return nil
    }

    func matches(size: Int64) -> Bool {
        size >= minimumBytes && size <= (maximumBytes ?? .max)
    }

    /// The checks that don't need a video's file size, which is slow to read.
    /// A search keeps a video if this is true and then `matches(size:)` is too.
    /// `dates` is `dateBounds()`, worked out once per search.
    func admits(creationDate: Date?, isInSharedAlbum: Bool, isInSkippedAlbum: Bool, dates: DateBounds) -> Bool {
        if isInSharedAlbum, !includesSharedAlbums { return false }
        if isInSkippedAlbum { return false }
        return dates.contains(creationDate)
    }

    // MARK: Following the album videos were added to

    /// Updates the album to skip after the albums are reloaded. If videos were
    /// just added to an album, skip it from now on, so repeat searches only show
    /// new videos. Otherwise pick up a renamed album, or clear the choice if the
    /// album was deleted.
    mutating func refreshAlbumToSkip(albums: [AlbumInfo], justAddedTo: AlbumInfo?) {
        if let justAddedTo, let album = albums.first(where: { $0.id == justAddedTo.id }) {
            excludedAlbum = album
            skipsAlbum = true
        } else if let excluded = excludedAlbum {
            excludedAlbum = albums.first { $0.id == excluded.id }
        }
    }

    /// Skipping was turned on: with no album chosen yet, start with the last-used one.
    mutating func skippingTurnedOn(lastAlbum: AlbumInfo?) {
        if skipsAlbum, excludedAlbum == nil {
            excludedAlbum = lastAlbum
        }
    }

    /// The creation dates to keep.
    func dateBounds(relativeTo now: Date = .now, calendar: Calendar = .current) -> DateBounds {
        switch dateRange {
        case .anyDate:
            return .unbounded
        case .lastThreeMonths:
            return DateBounds(earliest: calendar.date(byAdding: .month, value: -3, to: now))
        case .lastYear:
            return DateBounds(earliest: calendar.date(byAdding: .year, value: -1, to: now))
        case .year:
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            return DateBounds(
                earliest: gregorian.date(from: DateComponents(year: year, month: 1, day: 1)),
                latest: gregorian.date(from: DateComponents(year: year + 1, month: 1, day: 1))
            )
        }
    }

    /// For example "1 GB or larger" or "1 GB to 5 GB".
    var sizeSummary: String {
        let minimum = Self.format(minimumSize, minimumUnit)
        return usesMaximumSize
            ? "\(minimum) to \(Self.format(maximumSize, maximumUnit))"
            : "\(minimum) or larger"
    }

    /// For example "Any Date", "Last Year" or "2024".
    var dateSummary: String {
        dateRange == .year ? String(year) : dateRange.rawValue
    }

    /// How the summary describes the dates, for example "from the last year"
    /// or "from 2024". `nil` for any date.
    private var dateClause: String? {
        switch dateRange {
        case .anyDate: nil
        case .lastThreeMonths, .lastYear: "from the \(dateRange.rawValue.lowercased())"
        case .year: "from \(year)"
        }
    }

    var summary: String {
        var text = "Videos \(sizeSummary)"
        if let dateClause {
            text += ", \(dateClause)"
        }
        if includesSharedAlbums {
            text += ", including shared albums"
        }
        if let albumToSkip {
            text += ", not in \u{201C}\(albumToSkip.title)\u{201D}"
        }
        return text
    }

    private static func format(_ size: Double, _ unit: SizeUnit) -> String {
        "\(size.formatted(.number.precision(.fractionLength(0...2)))) \(unit.rawValue)"
    }
}

// MARK: - Saving between launches

extension SearchCriteria {
    private static let defaultsKey = "searchCriteria"

    /// The criteria from the last time the app ran, or the defaults.
    static func loadSaved(from defaults: UserDefaults = .standard) -> SearchCriteria {
        guard let data = defaults.data(forKey: defaultsKey),
              let saved = try? JSONDecoder().decode(SearchCriteria.self, from: data) else {
            return SearchCriteria()
        }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    static func removeSaved(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }
}

extension SearchCriteria {
    /// Decodes each setting on its own, keeping the default for any that is
    /// missing or unreadable, so adding or changing a setting in a later version
    /// doesn't throw away the user's other saved settings.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? container.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let defaults = SearchCriteria()
        self.init()
        minimumSize = value(.minimumSize, defaults.minimumSize)
        minimumUnit = value(.minimumUnit, defaults.minimumUnit)
        usesMaximumSize = value(.usesMaximumSize, defaults.usesMaximumSize)
        maximumSize = value(.maximumSize, defaults.maximumSize)
        maximumUnit = value(.maximumUnit, defaults.maximumUnit)
        dateRange = value(.dateRange, defaults.dateRange)
        year = value(.year, defaults.year)
        excludedAlbum = (try? container.decodeIfPresent(AlbumInfo.self, forKey: .excludedAlbum)) ?? nil
        // Settings saved before the switch existed skipped whenever an album was set.
        skipsAlbum = value(.skipsAlbum, excludedAlbum != nil)
        includesSharedAlbums = value(.includesSharedAlbums, defaults.includesSharedAlbums)
    }
}
