import Photos
import AVKit
import Combine
import SwiftUI

struct VideoDetailView: View {
    let item: VideoItem
    /// Called after the video is deleted from the library.
    var onDelete: () -> Void

    @Environment(PhotoLibraryService.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer?
    @State private var playerError: String?
    @State private var albumTitles: [String] = []
    @State private var showingAlbumPicker = false
    @State private var addedToAlbum: String?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                playerView
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
            }

            Section("Details") {
                LabeledContent("Size", value: item.formattedSize)
                LabeledContent("File Name") {
                    Text(item.filename).textSelection(.enabled)
                }
                if let date = item.creationDate {
                    LabeledContent("Created", value: date.formatted(date: .long, time: .shortened))
                }
                LabeledContent("Duration", value: item.formattedDuration)
                LabeledContent("Resolution", value: item.pixelSize)
                if item.isFavorite {
                    LabeledContent("Favorite") { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                }
            }

            Section {
                if albumTitles.isEmpty {
                    Text("Not in any album. Find it in Library or Recents in Photos.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(albumTitles, id: \.self) { title in
                        Label(title, systemImage: "rectangle.stack")
                    }
                }
            } header: {
                Text("Location in Photos")
            }

            if item.isInSharedAlbum {
                Section {
                    Label {
                        Text(VideoItem.sharedAlbumExplanation)
                    } icon: {
                        Image(systemName: "person.2.fill").foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                } header: {
                    Text("Shared Album")
                }
            }

            Section {
                Button("Open Photos", systemImage: "photo.on.rectangle") {
                    library.openPhotosApp()
                }
                Button("Add to Album…", systemImage: "rectangle.stack.badge.plus") {
                    showingAlbumPicker = true
                }
                .disabled(item.isInSharedAlbum)
                Button("Delete Video", systemImage: "trash", role: .destructive) {
                    Task { await delete() }
                }
                .disabled(item.isInSharedAlbum)
            } footer: {
                Text("iOS doesn't let apps open Photos at a specific video. To find it quickly, add it to an album, then open that album in Photos. Deleted videos stay in Recently Deleted for 30 days.")
            }
        }
        .navigationTitle(item.formattedSize)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: item.id) {
            albumTitles = library.albumTitles(containing: item)
            guard let asset = item.asset else { return }
            do {
                let playerItem = try await PhotoKit.playerItem(for: asset)
                player = AVPlayer(playerItem: playerItem)
                await watchForPlaybackFailure(of: playerItem)
            } catch {
                playerError = PhotoLibraryError.message(for: error)
            }
        }
        .onDisappear { player?.pause() }
        .sheet(isPresented: $showingAlbumPicker) {
            AlbumPickerView(items: [item]) { title in
                addedToAlbum = title
                albumTitles = library.albumTitles(containing: item)
            }
        }
        .alert("Added to \u{201C}\(addedToAlbum ?? "")\u{201D}", isPresented: Binding(
            get: { addedToAlbum != nil },
            set: { if !$0 { addedToAlbum = nil } }
        )) {
            Button("Open Photos") { library.openPhotosApp() }
            Button("Done", role: .cancel) {}
        }
        .alert("Something Went Wrong", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var aspectRatio: CGFloat {
        guard item.pixelHeight > 0 else { return 16 / 9 }
        return min(max(CGFloat(item.pixelWidth) / CGFloat(item.pixelHeight), 9 / 16), 16 / 9)
    }

    @ViewBuilder
    private var playerView: some View {
        if let player {
            VideoPlayer(player: player)
        } else if let playerError {
            ZStack {
                Color.black
                Label(playerError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.white)
                    .padding()
            }
        } else if item.asset == nil {
            // A sample video in a preview: there's nothing to play.
            ZStack {
                Color.black
                Image(systemName: "film")
                    .font(.largeTitle)
                    .foregroundStyle(.white.opacity(0.6))
            }
        } else {
            ZStack {
                Color.black
                ProgressView().tint(.white)
            }
        }
    }

    /// Photos can hand back a player item it can't decode, such as ProRes on
    /// some devices. Swap the black player for an explanation when that happens.
    private func watchForPlaybackFailure(of playerItem: AVPlayerItem) async {
        for await status in playerItem.publisher(for: \.status).values {
            switch status {
            case .failed:
                player = nil
                playerError = "This video can't be played on this device. It may use a format the device can't decode."
                return
            case .readyToPlay:
                return
            default:
                continue
            }
        }
    }

    private func delete() async {
        player?.pause()
        do {
            try await library.delete([item])
            onDelete()
            dismiss()
        } catch where PhotoLibraryError.isUserCancellation(error) {
            // The user declined the system's delete confirmation.
        } catch {
            errorMessage = PhotoLibraryError.message(for: error)
        }
    }
}

#Preview("Video") {
    NavigationStack {
        VideoDetailView(item: VideoItem.samples[0]) {}
    }
    .environment(PhotoLibraryService.preview())
}

#Preview("Shared Album Video") {
    NavigationStack {
        VideoDetailView(item: VideoItem.samples[2]) {}
    }
    .environment(PhotoLibraryService.preview())
}
