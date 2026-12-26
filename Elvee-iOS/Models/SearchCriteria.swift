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

    /// Videos already in this album are left out of the results.
    var excludedAlbum: AlbumInfo?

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
        if let excludedAlbum {
            text += ", not in \u{201C}\(excludedAlbum.title)\u{201D}"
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
}
