import Photos
import SwiftUI

struct AssetThumbnailView: View {
    let asset: PHAsset
    var side: CGFloat = 64

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "video")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: asset.localIdentifier) {
            let pixels = side * displayScale
            image = await PhotoKit.thumbnail(for: asset, size: CGSize(width: pixels, height: pixels))
        }
        .accessibilityHidden(true)
    }
}
