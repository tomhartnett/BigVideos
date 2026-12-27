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

/// How recently a video must have been created.
nonisolated enum DateRange: String, CaseIterable, Identifiable, Codable, Sendable {
    case anyDate = "Any Date"
    case lastThreeMonths = "Last 3 Months"
    case lastYear = "Last Year"
    case custom = "Custom"

    var id: Self { self }
}

nonisolated enum DateUnit: String, CaseIterable, Identifiable, Codable, Sendable {
    case days = "Days"
    case weeks = "Weeks"
    case months = "Months"
    case years = "Years"

    var id: Self { self }

    var calendarComponent: Calendar.Component {
        switch self {
        case .days: .day
        case .weeks: .weekOfYear
        case .months: .month
        case .years: .year
        }
    }
}

nonisolated struct SearchCriteria: Equatable, Codable, Sendable {
    var minimumSize: Double = 1
    var minimumUnit: SizeUnit = .gigabytes

    var usesMaximumSize = false
    var maximumSize: Double = 10
    var maximumUnit: SizeUnit = .gigabytes

    var dateRange: DateRange = .anyDate
    /// Used when `dateRange` is `.custom`: "the last `customAmount` `customUnit`".
    var customAmount: Int = 6
    var customUnit: DateUnit = .months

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
    /// `cutoff` is `cutoffDate()`, worked out once per search.
    func admits(creationDate: Date?, isInSharedAlbum: Bool, isInSkippedAlbum: Bool, cutoff: Date?) -> Bool {
        if isInSharedAlbum, !includesSharedAlbums { return false }
        if isInSkippedAlbum { return false }
        if let cutoff {
            guard let creationDate, creationDate >= cutoff else { return false }
        }
        return true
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

    /// Videos must be created on or after this date. `nil` when no date filter applies.
    func cutoffDate(relativeTo now: Date = .now, calendar: Calendar = .current) -> Date? {
        switch dateRange {
        case .anyDate: nil
        case .lastThreeMonths: calendar.date(byAdding: .month, value: -3, to: now)
        case .lastYear: calendar.date(byAdding: .year, value: -1, to: now)
        case .custom: calendar.date(byAdding: customUnit.calendarComponent, value: -customAmount, to: now)
        }
    }

    /// For example "1 GB or larger" or "1 GB to 5 GB".
    var sizeSummary: String {
        let minimum = Self.format(minimumSize, minimumUnit)
        return usesMaximumSize
            ? "\(minimum) to \(Self.format(maximumSize, maximumUnit))"
            : "\(minimum) or larger"
    }

    /// For example "Any Date", "Last Year" or "Last 6 Months".
    var dateSummary: String {
        dateRange == .custom ? customSummary : dateRange.rawValue
    }

    /// The custom range, for example "Last 6 Months" or "Last Week".
    var customSummary: String {
        customAmount == 1
            ? "Last \(customUnit.rawValue.dropLast())"
            : "Last \(customAmount) \(customUnit.rawValue)"
    }

    var summary: String {
        var text = "Videos \(sizeSummary)"
        if dateRange != .anyDate {
            text += ", from the \(dateSummary.lowercased())"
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
        customAmount = value(.customAmount, defaults.customAmount)
        customUnit = value(.customUnit, defaults.customUnit)
        excludedAlbum = (try? container.decodeIfPresent(AlbumInfo.self, forKey: .excludedAlbum)) ?? nil
        // Settings saved before the switch existed skipped whenever an album was set.
        skipsAlbum = value(.skipsAlbum, excludedAlbum != nil)
        includesSharedAlbums = value(.includesSharedAlbums, defaults.includesSharedAlbums)
    }
}
