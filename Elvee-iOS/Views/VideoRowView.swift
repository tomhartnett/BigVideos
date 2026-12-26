import SwiftUI

struct VideoRowView: View {
    let item: VideoItem

    var body: some View {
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
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
