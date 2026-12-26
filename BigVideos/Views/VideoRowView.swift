import SwiftUI

struct VideoRowView: View {
    let item: VideoItem

    @State private var showingSharedInfo = false

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                AssetThumbnailView(asset: item.asset)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.formattedSize)
                        .font(.headline)
                    Text(item.filename)
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 8) {
                        if let date = item.creationDate {
                            Text(date, format: .dateTime.year().month(.abbreviated).day())
                        }
                        Text(item.formattedDuration)
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if item.isInSharedAlbum {
                        Label("Shared Album", systemImage: "person.2.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            // Read the details as one element, but keep the info button separate.
            .accessibilityElement(children: .combine)

            if item.isInSharedAlbum {
                Spacer(minLength: 0)
                Button {
                    showingSharedInfo = true
                } label: {
                    Image(systemName: "info.circle")
                        .imageScale(.large)
                }
                // Borderless so tapping it doesn't also open the video.
                .buttonStyle(.borderless)
                .accessibilityLabel("Why can't this video be selected?")
            }
        }
        .padding(.vertical, 2)
        .alert("Shared Album Video", isPresented: $showingSharedInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(VideoItem.sharedAlbumExplanation)
        }
    }
}

#Preview {
    List {
        VideoRowView(item: VideoItem.samples[0])
        // From a shared album: shows the tag and the info button.
        VideoRowView(item: VideoItem.samples[2])
        VideoRowView(item: VideoItem.samples[5])
    }
}
