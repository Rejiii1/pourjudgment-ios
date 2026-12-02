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

    static func encodeInBackground(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) { ImageTools.encode(data) }.value
    }
}
