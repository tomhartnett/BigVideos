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

/// Chooses how recently videos must have been created.
struct DateCriteriaView: View {
    @Binding var criteria: SearchCriteria

    var body: some View {
        Form {
            Section {
                ForEach([DateRange.anyDate, .lastThreeMonths, .lastYear]) { range in
                    Button {
                        criteria.dateRange = range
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

                NavigationLink {
                    CustomDateView(criteria: $criteria)
                } label: {
                    HStack {
                        Text(DateRange.custom.rawValue)
                        Spacer()
                        if criteria.dateRange == .custom {
                            Text(criteria.customSummary)
                                .foregroundStyle(.secondary)
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tint)
                        }
                    }
                }
            } header: {
                Text("Created In")
            } footer: {
                cutoffFooter(for: criteria)
            }
        }
        .navigationTitle("Date")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Sets the custom range, for example "the last 6 months".
struct CustomDateView: View {
    @Binding var criteria: SearchCriteria

    var body: some View {
        Form {
            Section {
                Stepper(value: $criteria.customAmount, in: 1...999) {
                    LabeledContent("Amount", value: criteria.customAmount.formatted())
                }
                Picker("Unit", selection: $criteria.customUnit) {
                    ForEach(DateUnit.allCases) { Text($0.rawValue).tag($0) }
                }
            } header: {
                Text(criteria.customSummary)
            } footer: {
                cutoffFooter(for: criteria)
            }
        }
        .navigationTitle("Custom")
        .navigationBarTitleDisplayMode(.inline)
        // Opening this screen is how the user chooses Custom.
        .onAppear { criteria.dateRange = .custom }
    }
}

@ViewBuilder
private func cutoffFooter(for criteria: SearchCriteria) -> some View {
    if let cutoff = criteria.cutoffDate() {
        Text("Finds videos created on or after \(cutoff.formatted(date: .long, time: .omitted)).")
    } else {
        Text("Finds videos from any date.")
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
}

#Preview("Date, Custom") {
    @Previewable @State var criteria: SearchCriteria = {
        var criteria = SearchCriteria()
        criteria.dateRange = .custom
        criteria.customAmount = 2
        criteria.customUnit = .years
        return criteria
    }()
    NavigationStack {
        DateCriteriaView(criteria: $criteria)
    }
}

#Preview("Custom Date") {
    @Previewable @State var criteria = SearchCriteria()
    NavigationStack {
        CustomDateView(criteria: $criteria)
    }
}

#Preview("Size Field") {
    @Previewable @State var size = 1.5
    @Previewable @State var unit = SizeUnit.gigabytes
    Form {
        SizeField(label: "Minimum", size: $size, unit: $unit)
    }
}
