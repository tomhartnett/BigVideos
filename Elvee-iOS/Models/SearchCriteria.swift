import Foundation

/// Units for the minimum file size. Decimal units, matching how iOS and the
/// Photos app report storage.
nonisolated enum SizeUnit: String, CaseIterable, Identifiable, Sendable {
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

nonisolated enum DateComparison: String, CaseIterable, Identifiable, Sendable {
    case anyDate = "Any Date"
    case olderThan = "Older Than"
    case newerThan = "Newer Than"

    var id: Self { self }
}

nonisolated enum DateUnit: String, CaseIterable, Identifiable, Sendable {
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

nonisolated struct SearchCriteria: Equatable, Sendable {
    var minimumSize: Double = 1
    var sizeUnit: SizeUnit = .gigabytes

    var dateComparison: DateComparison = .olderThan
    var dateAmount: Int = 1
    var dateUnit: DateUnit = .years

    var minimumBytes: Int64 {
        Int64((minimumSize * Double(sizeUnit.bytes)).rounded())
    }

    /// The date that videos must be created before (`olderThan`) or after
    /// (`newerThan`). `nil` when no date filter applies.
    func cutoffDate(relativeTo now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard dateComparison != .anyDate else { return nil }
        return calendar.date(byAdding: dateUnit.calendarComponent, value: -dateAmount, to: now)
    }

    var summary: String {
        let size = minimumSize.formatted(.number.precision(.fractionLength(0...2)))
        var text = "Videos \(size) \(sizeUnit.rawValue) or larger"
        if dateComparison != .anyDate {
            let unit = dateAmount == 1 ? String(dateUnit.rawValue.dropLast()) : dateUnit.rawValue
            text += ", \(dateComparison.rawValue.lowercased()) \(dateAmount) \(unit.lowercased())"
        }
        return text
    }
}
