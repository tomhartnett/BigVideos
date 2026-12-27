import Photos
import SwiftUI

struct SearchResultsView: View {
    let criteria: SearchCriteria
    @State var items: [VideoItem]

    @Environment(PhotoLibraryService.self) private var library

    @State private var sort: ResultSort = .largestFirst
    @State private var selection = Set<VideoItem.ID>()
    @State private var editMode: EditMode = .inactive
    @State private var albumTarget: AlbumTarget?
    @State private var addedToAlbum: String?
    @State private var errorMessage: String?

    /// The videos the album sheet will add.
    private struct AlbumTarget: Identifiable {
        let id = UUID()
        let items: [VideoItem]
    }

    private var results: VideoResults { VideoResults(items: items, sort: sort) }
    private var selectedItems: [VideoItem] { results.selected(selection) }
    private var changeableItems: [VideoItem] { results.changeable }
    private var isSelecting: Bool { editMode.isEditing }

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No Matching Videos",
                    systemImage: "video.slash",
                    description: Text("\(criteria.summary).\(library.isLimited ? " Big Videos only has access to the videos you selected." : "")")
                )
            } else {
                list
            }
        }
        .navigationTitle("Results")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .environment(\.editMode, $editMode)
        .navigationDestination(for: VideoItem.self) { item in
            VideoDetailView(item: item) { removeDeleted([item]) }
        }
        .sheet(item: $albumTarget) { target in
            AlbumPickerView(items: target.items) { albumTitle in
                addedToAlbum = albumTitle
                selection.removeAll()
                editMode = .inactive
            }
        }
        .alert("Added to \u{201C}\(addedToAlbum ?? "")\u{201D}", isPresented: Binding(
            get: { addedToAlbum != nil },
            set: { if !$0 { addedToAlbum = nil } }
        )) {
            Button("Open Photos") { library.openPhotosApp() }
            Button("Done", role: .cancel) {}
        } message: {
            Text("Find the album under Albums in the Photos app.")
        }
        .alert("Something Went Wrong", isPresented: Binding(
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

    private var list: some View {
        List(selection: $selection) {
            Section {
                ForEach(results.sorted) { item in
                    NavigationLink(value: item) {
                        VideoRowView(item: item)
                    }
                    .selectionDisabled(item.isInSharedAlbum)
                }
            } header: {
                Text(results.summary(selection: selection, isSelecting: isSelecting))
                    .textCase(nil)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !items.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isSelecting ? "Done" : "Select") {
                    withAnimation {
                        editMode = isSelecting ? .inactive : .active
                        if !isSelecting { selection.removeAll() }
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(ResultSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }

            ToolbarItemGroup(placement: .bottomBar) {
                if isSelecting {
                    Button(results.allChangeableSelected(selection) ? "Deselect All" : "Select All") {
                        selection = results.toggledSelectAll(selection)
                    }
                    .disabled(changeableItems.isEmpty)
                    Spacer()
                    Button("Add to Album", systemImage: "rectangle.stack.badge.plus") {
                        albumTarget = AlbumTarget(items: selectedItems)
                    }
                    .disabled(selection.isEmpty)
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await delete(selectedItems) }
                    }
                    .disabled(selection.isEmpty)
                } else {
                    Button("Open Photos", systemImage: "photo.on.rectangle") {
                        library.openPhotosApp()
                    }
                    Spacer()
                    Button {
                        albumTarget = AlbumTarget(items: changeableItems)
                    } label: {
                        Label("Add All to Album", systemImage: "rectangle.stack.badge.plus")
                            .labelStyle(.titleAndIcon)
                    }
                    .disabled(changeableItems.isEmpty)
                }
            }
        }
    }

    private func delete(_ toDelete: [VideoItem]) async {
        do {
            try await library.delete(toDelete)
            removeDeleted(toDelete)
            editMode = .inactive
        } catch where PhotoLibraryError.isUserCancellation(error) {
            // The user declined the system's delete confirmation.
        } catch {
            errorMessage = PhotoLibraryError.message(for: error)
        }
    }

    private func removeDeleted(_ deleted: [VideoItem]) {
        let ids = Set(deleted.map(\.id))
        items.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
    }
}

#Preview("Results") {
    NavigationStack {
        SearchResultsView(criteria: SearchCriteria(), items: VideoItem.samples)
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("No Results") {
    NavigationStack {
        SearchResultsView(criteria: SearchCriteria(), items: [])
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("No Results, Limited Access") {
    NavigationStack {
        SearchResultsView(criteria: SearchCriteria(), items: [])
    }
    .environment(PhotoLibraryService.preview(.limited))
}
