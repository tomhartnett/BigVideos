import Foundation

/// The rules behind the results screen: sorting, which videos can be selected,
/// and the summary above the list. Kept out of the view so it can be tested.
nonisolated struct VideoResults: Sendable {
    let items: [VideoItem]
    var sort: ResultSort = .largestFirst

    var sorted: [VideoItem] { sort.sorted(items) }

    /// Videos that can be added to albums or deleted: all but those in shared albums.
    var changeable: [VideoItem] { sorted.filter { !$0.isInSharedAlbum } }

    /// The selected videos, in the current sort order.
    func selected(_ selection: Set<VideoItem.ID>) -> [VideoItem] {
        sorted.filter { selection.contains($0.id) }
    }

    /// Whether every video that can be selected is.
    func allChangeableSelected(_ selection: Set<VideoItem.ID>) -> Bool {
        let changeableIDs = Set(changeable.map(\.id))
        return !changeableIDs.isEmpty && changeableIDs.isSubset(of: selection)
    }

    /// The selection after tapping Select All or Deselect All.
    func toggledSelectAll(_ selection: Set<VideoItem.ID>) -> Set<VideoItem.ID> {
        allChangeableSelected(selection) ? [] : Set(changeable.map(\.id))
    }

    /// For example "8 videos · 26.5 GB · 2 in shared albums", or while selecting,
    /// "3 of 8 videos selected · 16.4 GB".
    func summary(selection: Set<VideoItem.ID>, isSelecting: Bool) -> String {
        let count = items.count == 1 ? "1 video" : "\(items.count) videos"
        if isSelecting, !selection.isEmpty {
            let chosen = selected(selection)
            return "\(chosen.count) of \(count) selected · \(Self.totalSize(of: chosen))"
        }
        let total = Self.totalSize(of: items)
        let shared = items.count - changeable.count
        return shared > 0 ? "\(count) · \(total) · \(shared) in shared albums" : "\(count) · \(total)"
    }

    static func totalSize(of items: [VideoItem]) -> String {
        ByteCountFormatter.string(fromByteCount: items.reduce(0) { $0 + $1.fileSize }, countStyle: .file)
    }
}
