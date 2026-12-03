import Foundation
import ImageIO
import UIKit

enum ImageTools {
    /// Re-encodes any picked image as a small JPEG without decoding the full
    /// bitmap first. Metadata (EXIF, GPS) is dropped on the way.
    static func encode(_ data: Data) -> Data? {
        guard data.count <= Limits.photoInputBytes else { return nil }
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts), CGImageSourceGetCount(src) > 0 else { return nil }
        let thumbOpts = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Limits.photoPixels,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts) else { return nil }
        return UIImage(cgImage: cg).jpegData(compressionQuality: 0.75)
    }

    /// A profile photo: center square, 320 px, small enough to ride along on every tasting.
    static func avatar(_ data: Data) -> Data? {
        guard let full = encode(data), let img = UIImage(data: full), let cg = img.cgImage else { return nil }
        let side = min(cg.width, cg.height)
        let crop = CGRect(x: (cg.width - side) / 2, y: (cg.height - side) / 2, width: side, height: side)
        guard let square = cg.cropping(to: crop) else { return nil }
        let size = CGSize(width: 320, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: square).draw(in: CGRect(origin: .zero, size: size))
        }
        return out.jpegData(compressionQuality: 0.72)
    }

    static func avatarInBackground(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) { ImageTools.avatar(data) }.value
    }

    /// Decoded photos, so badges in long lists don't decode the same JPEG over and over.
    private static let cache = NSCache<NSData, UIImage>()

    static func image(_ data: Data?) -> UIImage? {
        guard let data, !data.isEmpty else { return nil }
        let key = data as NSData
        if let hit = cache.object(forKey: key) { return hit }
        guard let img = UIImage(data: data) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    static func encodeInBackground(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) { ImageTools.encode(data) }.value
    }
}
