import AppKit
import ImageIO

/// Loads the images a document links to: beside it on disk, on the web, or
/// written into the markdown as `data:` URLs.
final class ImageAttachmentProvider {

    /// Larger bitmaps are scaled down to this many pixels on their long side.
    /// It is more than the widest column needs, and keeps a camera photo from
    /// holding a hundred megabytes.
    private static let maxPixels = 4096

    /// The document the image paths are relative to, if it is a file.
    private let document: URL?
    private let cache = NSCache<NSString, NSImage>()
    private let queue = DispatchQueue(label: "com.mrkd.images", qos: .utility, attributes: .concurrent)
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 10
        return URLSession(configuration: configuration)
    }()

    init(document: URL?) {
        self.document = document
        cache.totalCostLimit = 200 * 1024 * 1024
    }

    deinit {
        session.invalidateAndCancel()
    }

    /// Calls back on the main thread, or before returning when the image is
    /// in the cache. Nil means there is no image to show.
    func image(for source: String, completion: @escaping (NSImage?) -> Void) {
        guard let url = URL(linked: source, from: document) else { return completion(nil) }
        let key = Self.cacheKey(for: url)
        if let cached = cache.object(forKey: key) { return completion(cached) }

        let finish = { [weak self] (data: Data?) in
            let image = data.flatMap(Self.decode)
            DispatchQueue.main.async {
                if let image { self?.cache.setObject(image, forKey: key, cost: Self.byteCount(of: image)) }
                completion(image)
            }
        }
        if url.isFileURL || url.scheme == "data" {
            queue.async { finish(try? Data(contentsOf: url)) }
        } else {
            session.dataTask(with: url) { data, _, _ in finish(data) }.resume()
        }
    }

    /// A file's key carries when it last changed, so an image an agent draws
    /// again shows its new version.
    private static func cacheKey(for url: URL) -> NSString {
        guard url.isFileURL,
              let modified = try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        else { return url.absoluteString as NSString }
        return "\(modified.timeIntervalSinceReferenceDate)|\(url.path)" as NSString
    }

    private static func decode(_ data: Data) -> NSImage? {
        guard let image = NSImage(data: data), image.isValid, image.size.width > 0, image.size.height > 0
        else { return nil }
        guard longSide(of: image) > maxPixels else { return image }

        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return image }
        // The same size on the page as the full image, with fewer pixels.
        let scale = max(image.size.width, image.size.height) / CGFloat(max(bitmap.width, bitmap.height))
        let smaller = NSBitmapImageRep(cgImage: bitmap)
        smaller.size = NSSize(width: CGFloat(bitmap.width) * scale, height: CGFloat(bitmap.height) * scale)
        let result = NSImage(size: smaller.size)
        result.addRepresentation(smaller)
        return result
    }

    private static func longSide(of image: NSImage) -> Int {
        image.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
    }

    private static func byteCount(of image: NSImage) -> Int {
        image.representations.map { $0.pixelsWide * $0.pixelsHigh * 4 }.max() ?? 0
    }
}
