import ImageIO
import SwiftUI
import UIKit

/// The first of `urls` that has an image
struct RemoteImage<Placeholder: View>: View {
    let urls: [URL]
    /// Longest side, in points
    let maxSize: CGFloat
    var contentMode = ContentMode.fit
    /// Its argument is whether an image can still come.
    @ViewBuilder let placeholder: (Bool) -> Placeholder

    @State private var loaded: UIImage?
    @State private var hasFailed = false

    var body: some View {
        ZStack {
            if let image = loaded ?? urls.first.flatMap({ ImageStore.cached($0, maxSize: maxSize) }) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder(!urls.isEmpty && !hasFailed)
            }
        }
        .task(id: urls) {
            hasFailed = false
            for url in urls {
                if let image = await ImageStore.image(url, maxSize: maxSize) {
                    loaded = image
                    return
                }
            }
            if !Task.isCancelled {
                loaded = nil
                hasFailed = true
            }
        }
    }
}

private enum ImageStore {
    private static let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 200
        return cache
    }()

    private static func key(_ url: URL, _ maxSize: CGFloat) -> NSString {
        "\(maxSize) \(url.absoluteString)" as NSString
    }

    static func cached(_ url: URL, maxSize: CGFloat) -> UIImage? {
        memory.object(forKey: key(url, maxSize))
    }

    static func image(_ url: URL, maxSize: CGFloat) async -> UIImage? {
        if let image = cached(url, maxSize: maxSize) { return image }
        let scale = await UIScreen.main.scale
        let data: Data
        if url.isFileURL {
            guard let contents = try? Data(contentsOf: url) else { return nil }
            data = contents
        } else {
            guard let (contents, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { return nil }
            data = contents
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSize * scale,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: thumbnail)
        // An update can change the icon in a file
        if !url.isFileURL { memory.setObject(image, forKey: key(url, maxSize)) }
        return image
    }
}
