import ImageIO
import UIKit

/// The player's own photo, instead of their avatar. It stays on this phone: only its player sees it,
/// and the relay and the other players know the avatar.
struct OwnPhoto {
    let image: UIImage
    /// From their Google account, not from the photos on this phone.
    var isGoogle = false

    /// Among the player's things (`PlayerPlace`), so it goes when they do.
    static let key = "profile.photo"
    static let googleKey = "profile.photoGoogle"
    /// The Google account's photo, for the list of accounts, whichever one the player shows.
    static let accountKey = "profile.googlePhoto"
    /// Sharp at the largest it's shown.
    static let side = 512

    static func read(from place: UserDefaults) -> OwnPhoto? {
        place.data(forKey: key).flatMap(UIImage.init(data:)).map { OwnPhoto(image: $0, isGoogle: isGoogle(in: place)) }
    }

    /// The first ones came from Google only, and don't say.
    private static func isGoogle(in place: UserDefaults) -> Bool { place.object(forKey: googleKey) as? Bool ?? true }

    static func readGoogle(from place: UserDefaults) -> UIImage? {
        if let data = place.data(forKey: accountKey) { return UIImage(data: data) }
        guard let photo = read(from: place), photo.isGoogle else { return nil }
        writeGoogle(photo.image, to: place)
        return photo.image
    }

    static func writeGoogle(_ image: UIImage?, to place: UserDefaults) {
        place.set(image?.jpegData(compressionQuality: 0.85), forKey: accountKey)
    }

    static func write(_ photo: OwnPhoto?, to place: UserDefaults) {
        place.set(photo?.image.jpegData(compressionQuality: 0.85), forKey: key)
        place.set(photo?.isGoogle, forKey: googleKey)
    }

    /// The middle of any picture, no larger than `side`; nil when it isn't one.
    static func square(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = about[kCGImagePropertyPixelWidth] as? Int, let height = about[kCGImagePropertyPixelHeight] as? Int,
              min(width, height) > 0 else { return nil }
        // Its short side is what's left of it. A very long one stays within bounds.
        let long = min(side * max(width, height) / min(width, height), side * 4)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: long,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let edge = min(image.width, image.height, side)
        let middle = CGRect(x: (image.width - edge) / 2, y: (image.height - edge) / 2, width: edge, height: edge)
        return image.cropping(to: middle).map { UIImage(cgImage: $0) }
    }
}
