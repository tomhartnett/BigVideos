import SwiftUI

/// Adds videos to an album in the Photos app. Opens with the album last used,
/// so repeated searches can keep adding to the same album with one tap.
struct AlbumPickerView: View {
    let items: [VideoItem]
    /// Called with the album's title after the videos are added.
    var onComplete: (String) -> Void

    @Environment(PhotoLibraryService.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var albums: [AlbumInfo] = []
    @State private var destination: AlbumInfo?
    @State private var hasLoaded = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var videoCount: String { items.count == 1 ? "1 Video" : "\(items.count) Videos" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        AlbumListView(albums: albums, selection: $destination, videoCount: videoCount, onCreate: createAlbum)
                    } label: {
                        if let destination {
                            LabeledContent {
                                Text(destination.assetCount.formatted())
                            } label: {
                                Label(destination.title, systemImage: "rectangle.stack")
                            }
                        } else if hasLoaded {
                            Label("Choose an Album", systemImage: "rectangle.stack.badge.plus")
                                .foregroundStyle(.tint)
                        } else {
                            ProgressView()
                        }
                    }
                } header: {
                    Text("Album")
                } footer: {
                    if destination != nil, destination?.id == library.lastAlbum?.id {
                        Text("The album you used last time. Tap to choose a different album or create a new one.")
                    } else {
                        Text("Videos stay in your library; adding them to an album just groups them so they're easy to find in Photos.")
                    }
                }

                Section {
                    Button {
                        if let destination { add(to: destination) }
                    } label: {
                        Text(destination.map { "Add \(videoCount) to \u{201C}\($0.title)\u{201D}" } ?? "Add \(videoCount)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(destination == nil || isWorking)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Add \(videoCount)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                // This runs again each time the user comes back from Choose Album
                // (pushing a screen counts as this one disappearing). Only pick
                // the default once, so it doesn't replace the user's choice.
                guard !hasLoaded else { return }
                albums = library.fetchAlbums()
                destination = library.resolveLastAlbum(in: albums)
                hasLoaded = true
            }
            .alert("Couldn't Add Videos", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .overlay {
            if isWorking {
                ZStack {
                    Color.black.opacity(0.1).ignoresSafeArea()
                    ProgressView().controlSize(.large)
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
    }

    private func add(to album: AlbumInfo) {
        perform(title: album.title) { try await library.add(items, to: album) }
    }

    private func createAlbum(named name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        perform(title: title) { try await library.createAlbum(named: title, adding: items) }
    }

    private func perform(title: String, _ operation: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await operation()
                dismiss()
                onComplete(title)
            } catch {
                errorMessage = PhotoLibraryError.message(for: error)
            }
        }
    }
}

/// Lists existing albums to choose from, with an option to create a new one.
private struct AlbumListView: View {
    let albums: [AlbumInfo]
    @Binding var selection: AlbumInfo?
    let videoCount: String
    let onCreate: (String) -> Void

    @Environment(PhotoLibraryService.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filteredAlbums: [AlbumInfo] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return albums }
        return albums.filter { $0.title.localizedStandardContains(query) }
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    NewAlbumView(videoCount: videoCount, onCreate: onCreate)
                } label: {
                    Label("New Album…", systemImage: "plus")
                }
            }

            Section {
                if albums.isEmpty {
                    Text(library.isLimited
                         ? "With limited access, Big Videos can only see albums it created."
                         : "You don't have any albums yet.")
                        .foregroundStyle(.secondary)
                } else if filteredAlbums.isEmpty {
                    Text("No albums match \u{201C}\(searchText)\u{201D}.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredAlbums) { album in
                        Button {
                            selection = album
                            dismiss()
                        } label: {
                            HStack {
                                Text(album.title)
                                Spacer()
                                Text(album.assetCount.formatted())
                                    .foregroundStyle(.secondary)
                                if selection?.id == album.id {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                }
            } header: {
                Text("Existing Albums")
            } footer: {
                // PhotoKit can't add to iCloud Shared Albums, so they're never listed.
                Text("Shared albums aren't listed because apps can't add videos to them. To add videos to a shared album, use the Photos app.")
            }
        }
        .navigationTitle("Choose Album")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search Albums")
    }
}

/// Names a new album, then creates it with the videos in one step.
private struct NewAlbumView: View {
    let videoCount: String
    let onCreate: (String) -> Void

    @State private var name = "Big Videos"
    @FocusState private var isFocused: Bool

    private var canCreate: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("Album Name", text: $name)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit { if canCreate { onCreate(name) } }
            } header: {
                Text("Album Name")
            }

            Section {
                Button {
                    isFocused = false
                    onCreate(name)
                } label: {
                    Text("Create Album and Add \(videoCount)")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canCreate)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("New Album")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isFocused = true }
    }
}

#Preview("Last Album") {
    AlbumPickerView(items: Array(VideoItem.samples.prefix(3))) { _ in }
        .environment(PhotoLibraryService.preview())
}

#Preview("No Last Album") {
    AlbumPickerView(items: [VideoItem.samples[0]]) { _ in }
        .environment(PhotoLibraryService.preview(lastAlbum: nil))
}

#Preview("No Albums") {
    AlbumPickerView(items: [VideoItem.samples[0]]) { _ in }
        .environment(PhotoLibraryService.preview(albums: [], lastAlbum: nil))
}

#Preview("Choose Album") {
    @Previewable @State var selection = AlbumInfo.samples.first
    NavigationStack {
        AlbumListView(albums: AlbumInfo.samples, selection: $selection, videoCount: "3 Videos") { _ in }
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("New Album") {
    NavigationStack {
        NewAlbumView(videoCount: "3 Videos") { _ in }
    }
}
