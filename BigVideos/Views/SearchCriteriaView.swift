import Photos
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
    /// The navigation stack's path. Results are pushed onto it as values, the
    /// same way results push videos: mixing that with a state-driven
    /// destination made SwiftUI push the results screen twice.
    @Binding var path: NavigationPath
    @Environment(PhotoLibraryService.self) private var library

    @State private var criteria = SearchCriteria.loadSaved()
    @State private var isSearching = false
    @State private var progress = 0.0
    @State private var searchTask: Task<Void, Never>?
    @State private var errorMessage: String?
    @State private var albums: [AlbumInfo] = []
    /// The `albumAddCount` already applied to Skip Videos In.
    @State private var handledAlbumAddCount = 0

    var body: some View {
        Form {
            if library.isLimited {
                Section {
                    Label("Big Videos can only see the photos and videos you selected.", systemImage: "exclamationmark.triangle")
                    Button("Select More Videos") { library.presentLimitedLibraryPicker() }
                    Button("Allow Full Access in Settings") { library.openSettings() }
                } footer: {
                    Text("Allow full access to search your entire library.")
                }
            }

            Section {
                NavigationLink {
                    SizeCriteriaView(criteria: $criteria)
                } label: {
                    criteriaRow("File Size", value: criteria.sizeSummary, systemImage: "externaldrive",
                                isInvalid: criteria.validationMessage != nil)
                }
                NavigationLink {
                    DateCriteriaView(criteria: $criteria)
                } label: {
                    criteriaRow("Date", value: criteria.dateSummary, systemImage: "calendar")
                }
            } header: {
                Text("Search For")
            } footer: {
                if let message = criteria.validationMessage {
                    Text(message).foregroundStyle(.red)
                }
            }

            Section {
                Toggle(isOn: $criteria.skipsAlbum.animation()) {
                    Label("Skip Videos Already in an Album", systemImage: "rectangle.stack.badge.minus")
                }
                if criteria.skipsAlbum {
                    Picker("Album", selection: $criteria.excludedAlbum) {
                        if criteria.excludedAlbum == nil {
                            Text("Choose an Album").tag(AlbumInfo?.none)
                        }
                        ForEach(albums) { album in
                            // Plain text: the row shows the selected option's view as
                            // its value, and a LabeledContent there crowds the label.
                            Text(album.title)
                                .tag(Optional(album))
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
            } footer: {
                if criteria.skipsAlbum, criteria.excludedAlbum == nil {
                    Text("Choose the album whose videos to leave out.")
                } else {
                    Text("Leaves out videos already in an album. After you add videos to an album, this turns on and switches to that album, so repeat searches only show new videos.")
                }
            }

            Section {
                Toggle(isOn: $criteria.includesSharedAlbums) {
                    Label("Include Shared Albums", systemImage: "person.2")
                }
            } footer: {
                Text("Includes videos from shared albums other people own. You can watch them, but you can't add them to your albums or delete them.")
            }

            Section {
                Button(action: startSearch) {
                    // Not a Label: inside a Form, Label icons are tinted with the
                    // accent color, which hides them against the prominent button.
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                        Text("Search")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(criteria.validationMessage != nil || isSearching)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text(criteria.summary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .navigationTitle("Big Videos")
        .onAppear(perform: reloadAlbums)
        .onChange(of: criteria.skipsAlbum) { _, isOn in
            // Turning skipping on without an album: start with the last-used one.
            if isOn, criteria.excludedAlbum == nil {
                criteria.excludedAlbum = library.resolveLastAlbum(in: albums)
            }
        }
        .onChange(of: criteria) { _, newValue in newValue.save() }
        .overlay {
            if isSearching { progressOverlay }
        }
        .navigationDestination(for: SearchOutcome.self) { outcome in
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

    private func criteriaRow(_ title: String, value: String, systemImage: String, isInvalid: Bool = false) -> some View {
        LabeledContent {
            HStack(spacing: 4) {
                if isInvalid {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
                Text(value)
            }
        } label: {
            Label(title, systemImage: systemImage)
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

    /// Reloads albums, which may have changed since the last search, for example
    /// by adding results to a new album.
    private func reloadAlbums() {
        albums = library.fetchAlbums()
        if library.albumAddCount != handledAlbumAddCount {
            // Videos were just added to an album: skip that album from now on,
            // until the user chooses otherwise.
            handledAlbumAddCount = library.albumAddCount
            if let lastAlbum = library.resolveLastAlbum(in: albums) {
                criteria.excludedAlbum = lastAlbum
                criteria.skipsAlbum = true
                return
            }
        }
        if let excluded = criteria.excludedAlbum {
            // Pick up a renamed album, or clear the choice if it was deleted.
            criteria.excludedAlbum = albums.first { $0.id == excluded.id }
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
                path.append(SearchOutcome(criteria: criteria, items: ResultSort.largestFirst.sorted(items)))
            } catch is CancellationError {
                // The user cancelled; stay on this screen.
            } catch {
                errorMessage = PhotoLibraryError.message(for: error)
            }
        }
    }
}


#Preview("Full Access") {
    // Search runs on the sample videos and pushes the results screen.
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        SearchCriteriaView(path: $path)
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("Limited Access") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        SearchCriteriaView(path: $path)
    }
    .environment(PhotoLibraryService.preview(.limited))
}
