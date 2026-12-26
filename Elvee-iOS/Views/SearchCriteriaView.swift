import SwiftUI

/// A completed search, used to drive navigation to the results screen.
struct SearchOutcome: Identifiable, Hashable {
    let id = UUID()
    let criteria: SearchCriteria
    let items: [VideoItem]

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct SearchCriteriaView: View {
    @Environment(PhotoLibraryService.self) private var library

    @State private var criteria = SearchCriteria()
    @State private var isSearching = false
    @State private var progress = 0.0
    @State private var searchTask: Task<Void, Never>?
    @State private var outcome: SearchOutcome?
    @State private var errorMessage: String?

    private let sizePresets: [(Double, SizeUnit)] = [(500, .megabytes), (1, .gigabytes), (5, .gigabytes), (10, .gigabytes)]

    var body: some View {
        Form {
            if library.isLimited {
                Section {
                    Label("Elvee can only see the photos and videos you selected.", systemImage: "exclamationmark.triangle")
                    Button("Select More Videos") { library.presentLimitedLibraryPicker() }
                    Button("Allow Full Access in Settings") { library.openSettings() }
                } footer: {
                    Text("Allow full access to search your entire library.")
                }
            }

            Section {
                HStack {
                    TextField("Size", value: $criteria.minimumSize, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity)
                    Picker("Unit", selection: $criteria.sizeUnit) {
                        ForEach(SizeUnit.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
                HStack {
                    ForEach(sizePresets, id: \.0) { amount, unit in
                        let selected = criteria.minimumSize == amount && criteria.sizeUnit == unit
                        Button("\(amount.formatted()) \(unit.rawValue)") {
                            criteria.minimumSize = amount
                            criteria.sizeUnit = unit
                        }
                        .buttonStyle(.bordered)
                        .tint(selected ? .accentColor : .secondary)
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                    }
                }
            } header: {
                Text("Minimum File Size")
            } footer: {
                Text("Find videos at least this large.")
            }

            Section("Date") {
                Picker("Created", selection: $criteria.dateComparison) {
                    ForEach(DateComparison.allCases) { Text($0.rawValue).tag($0) }
                }
                if criteria.dateComparison != .anyDate {
                    Stepper(value: $criteria.dateAmount, in: 1...999) {
                        LabeledContent("Amount", value: criteria.dateAmount.formatted())
                    }
                    Picker("Unit", selection: $criteria.dateUnit) {
                        ForEach(DateUnit.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if let cutoff = criteria.cutoffDate() {
                        LabeledContent(
                            criteria.dateComparison == .olderThan ? "Created before" : "Created on or after",
                            value: cutoff.formatted(date: .abbreviated, time: .omitted)
                        )
                        .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button(action: startSearch) {
                    Label("Search", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(criteria.minimumSize < 0 || isSearching)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text(criteria.summary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .navigationTitle("Elvee")
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if isSearching { progressOverlay }
        }
        .navigationDestination(item: $outcome) { outcome in
            SearchResultsView(criteria: outcome.criteria, items: outcome.items)
        }
        .alert("Search Failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            if !library.hasAccess {
                Button("Open Settings") { library.openSettings() }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var progressOverlay: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView(value: progress) {
                    Text("Searching Videos…")
                } currentValueLabel: {
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                }
                Button("Cancel", role: .cancel) { searchTask?.cancel() }
                    .buttonStyle(.bordered)
            }
            .padding(24)
            .frame(maxWidth: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func startSearch() {
        let criteria = criteria
        progress = 0
        isSearching = true
        searchTask = Task {
            defer { isSearching = false }
            do {
                let items = try await library.search(criteria) { progress = $0 }
                outcome = SearchOutcome(criteria: criteria, items: ResultSort.largestFirst.sorted(items))
            } catch is CancellationError {
                // The user cancelled; stay on this screen.
            } catch {
                errorMessage = PhotoLibraryError.message(for: error)
            }
        }
    }
}
