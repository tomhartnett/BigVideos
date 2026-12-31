import Photos
import SwiftUI

/// Edits the minimum and optional maximum file size.
struct SizeCriteriaView: View {
    @Binding var criteria: SearchCriteria

    private let presets: [(Double, SizeUnit)] = [(500, .megabytes), (1, .gigabytes), (5, .gigabytes), (10, .gigabytes)]

    var body: some View {
        Form {
            Section {
                SizeField(label: "Minimum", size: $criteria.minimumSize, unit: $criteria.minimumUnit)
                HStack {
                    ForEach(presets, id: \.0) { amount, unit in
                        let selected = criteria.minimumSize == amount && criteria.minimumUnit == unit
                        Button("\(amount.formatted()) \(unit.rawValue)") {
                            criteria.minimumSize = amount
                            criteria.minimumUnit = unit
                        }
                        .buttonStyle(.bordered)
                        .tint(selected ? .accentColor : .secondary)
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                    }
                }
            } footer: {
                Text("Find videos at least this large.")
            }

            Section {
                Toggle("Maximum Size", isOn: $criteria.usesMaximumSize.animation())
                if criteria.usesMaximumSize {
                    SizeField(label: "Maximum", size: $criteria.maximumSize, unit: $criteria.maximumUnit)
                }
            } footer: {
                if let message = criteria.validationMessage {
                    Text(message).foregroundStyle(.red)
                } else {
                    Text("Set a maximum to leave out the very largest videos.")
                }
            }
        }
        .navigationTitle("File Size")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Chooses when videos must have been created: a preset, or a calendar year.
struct DateCriteriaView: View {
    @Binding var criteria: SearchCriteria
    @Environment(PhotoLibraryService.self) private var library

    /// The years that have videos, or `nil` until they're loaded.
    @State private var yearsWithVideos: [Int]?

    var body: some View {
        Form {
            Section {
                ForEach(DateRange.allCases) { range in
                    Button {
                        withAnimation { choose(range) }
                    } label: {
                        HStack {
                            Text(range.rawValue)
                            Spacer()
                            if criteria.dateRange == range {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                    .tint(.primary)
                }
                if criteria.dateRange == .year, let yearsWithVideos {
                    if yearsWithVideos.isEmpty {
                        Text(library.isLimited
                            ? "None of the items you\u{2019}ve allowed Big Videos to see are videos."
                            : "No videos found in your library.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Year", selection: $criteria.year) {
                            ForEach(yearsWithVideos, id: \.self) { year in
                                // A String, so the year has no thousands separator.
                                Text(String(year)).tag(year)
                            }
                        }
                        .pickerStyle(.wheel)
                    }
                }
            } header: {
                Text("Created In")
            } footer: {
                footer
            }
        }
        .navigationTitle("Date")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            yearsWithVideos = await library.videoYears(includingSharedAlbums: criteria.includesSharedAlbums)
            moveToYearWithVideos()
        }
    }

    private func choose(_ range: DateRange) {
        criteria.dateRange = range
        moveToYearWithVideos()
    }

    /// The wheel lists only years with videos, so a chosen year that has none,
    /// for example because they were deleted, moves to the newest that does.
    private func moveToYearWithVideos() {
        guard criteria.dateRange == .year, let yearsWithVideos else { return }
        criteria.yearTurnedOn(yearsWithVideos: yearsWithVideos)
    }

    /// What the chosen dates find.
    private var footer: Text {
        if criteria.dateRange == .year, yearsWithVideos?.isEmpty == true {
            // The message in place of the wheel says it all.
            Text(verbatim: "")
        } else if criteria.dateRange == .year {
            // With limited access, a missing year may still have videos the app can't see.
            library.isLimited
                ? Text("Finds videos created in \(String(criteria.year)). Only years with videos you\u{2019}ve allowed Big Videos to see are shown.")
                : Text("Finds videos created in \(String(criteria.year)). Only years with videos are shown.")
        } else if let earliest = criteria.dateBounds().earliest {
            Text("Finds videos created on or after \(earliest.formatted(date: .long, time: .omitted)).")
        } else {
            Text("Finds videos from any date.")
        }
    }
}

/// A size entry with a MB/GB unit picker.
struct SizeField: View {
    let label: String
    @Binding var size: Double
    @Binding var unit: SizeUnit

    var body: some View {
        HStack {
            Text(label)
            TextField(label, value: $size, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity)
            Picker("\(label) Unit", selection: $unit) {
                ForEach(SizeUnit.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 120)
            .labelsHidden()
        }
    }
}

#Preview("File Size") {
    @Previewable @State var criteria = SearchCriteria()
    NavigationStack {
        SizeCriteriaView(criteria: $criteria)
    }
}

#Preview("File Size, Invalid") {
    @Previewable @State var criteria: SearchCriteria = {
        var criteria = SearchCriteria()
        criteria.minimumSize = 5
        criteria.minimumUnit = .gigabytes
        criteria.usesMaximumSize = true
        criteria.maximumSize = 2
        criteria.maximumUnit = .gigabytes
        return criteria
    }()
    NavigationStack {
        SizeCriteriaView(criteria: $criteria)
    }
}

#Preview("Date") {
    @Previewable @State var criteria = SearchCriteria()
    NavigationStack {
        DateCriteriaView(criteria: $criteria)
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("Date, By Year") {
    @Previewable @State var criteria: SearchCriteria = {
        var criteria = SearchCriteria()
        criteria.dateRange = .year
        return criteria
    }()
    NavigationStack {
        DateCriteriaView(criteria: $criteria)
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("Date, By Year, Limited Access") {
    @Previewable @State var criteria: SearchCriteria = {
        var criteria = SearchCriteria()
        criteria.dateRange = .year
        return criteria
    }()
    NavigationStack {
        DateCriteriaView(criteria: $criteria)
    }
    .environment(PhotoLibraryService.preview(.limited))
}

#Preview("Date, By Year, No Videos") {
    @Previewable @State var criteria: SearchCriteria = {
        var criteria = SearchCriteria()
        criteria.dateRange = .year
        return criteria
    }()
    NavigationStack {
        DateCriteriaView(criteria: $criteria)
    }
    .environment(PhotoLibraryService.preview(videos: []))
}

#Preview("Size Field") {
    @Previewable @State var size = 1.5
    @Previewable @State var unit = SizeUnit.gigabytes
    Form {
        SizeField(label: "Minimum", size: $size, unit: $unit)
    }
}
