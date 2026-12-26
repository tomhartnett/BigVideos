import SwiftUI

/// Adds videos to a new or existing album in the Photos app.
struct AlbumPickerView: View {
    let items: [VideoItem]
    /// Called with the album's title after the videos are added.
    var onComplete: (String) -> Void

    @Environment(PhotoLibraryService.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var newAlbumName = "Large Videos"
    @State private var albums: [AlbumInfo] = []
    @State private var hasLoaded = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @FocusState private var nameFieldFocused: Bool

    private var videoCount: String { items.count == 1 ? "1 video" : "\(items.count) videos" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Album Name", text: $newAlbumName)
                        .focused($nameFieldFocused)
                        .submitLabel(.done)
                        .onSubmit(createAlbum)
                    Button("Create Album and Add \(videoCount)", action: createAlbum)
                        .disabled(newAlbumName.trimmingCharacters(in: .whitespaces).isEmpty || isWorking)
                } header: {
                    Text("New Album")
                }

                Section {
                    if !hasLoaded {
                        ProgressView()
                    } else if albums.isEmpty {
                        Text(library.isLimited
                             ? "With limited access, Big Video Search can only see albums it created."
                             : "You don't have any albums yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(albums) { album in
                            Button {
                                add(to: album)
                            } label: {
                                LabeledContent(album.title, value: album.assetCount.formatted())
                            }
                            .tint(.primary)
                            .disabled(isWorking)
                        }
                    }
                } header: {
                    Text("Existing Albums")
                } footer: {
                    Text("Videos stay in your library; adding them to an album just groups them so they're easy to find in Photos.")
                }
            }
            .navigationTitle("Add \(videoCount)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .overlay {
                if isWorking { ProgressView().controlSize(.large) }
            }
            .task {
                albums = library.fetchAlbums()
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
        .interactiveDismissDisabled(isWorking)
    }

    private func createAlbum() {
        let title = newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines)
        perform(title: title) { try await library.createAlbum(named: title, adding: items) }
    }

    private func add(to album: AlbumInfo) {
        perform(title: album.title) { try await library.add(items, to: album) }
    }

    private func perform(title: String, _ operation: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        nameFieldFocused = false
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
