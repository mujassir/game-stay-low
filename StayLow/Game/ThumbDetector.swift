import UIKit

/// Spots a Two thumbs player trying to drag, to suggest the One thumb (slide) controls.
///
/// Two thumbs only needs taps and holds; a finger that slides sideways while down is
/// someone expecting to steer by dragging. After a couple of clear drags the run pauses
/// and the Controls choice is shown, once.
@MainActor
final class ThumbDetector {
    static let shared = ThumbDetector()

    /// Sideways travel, in points, that makes a held finger a drag.
    static let dragDistance: CGFloat = 44
    /// Separate drags needed before suggesting.
    static let dragsNeeded = 2

    private enum Keys {
        static let asked = "thumbDetector.asked.v2"
    }

    /// Where each finger on the pad first touched.
    private var startX: [ObjectIdentifier: CGFloat] = [:]
    /// Fingers already counted as a drag.
    private var counted: Set<ObjectIdentifier> = []
    /// Drags seen since the app opened.
    private var drags = 0

    private init() {}

    /// The suggestion was shown; it is never shown again.
    private(set) var hasAsked: Bool {
        get { UserDefaults.standard.bool(forKey: Keys.asked) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.asked) }
    }

    func began(_ touch: UITouch, x: CGFloat) {
        startX[ObjectIdentifier(touch)] = x
    }

    /// A finger on the Two thumbs pad moved. True when this move makes the drag that
    /// should bring up the suggestion.
    func moved(_ touch: UITouch, x: CGFloat) -> Bool {
        let id = ObjectIdentifier(touch)
        guard !hasAsked,
              !counted.contains(id),
              let start = startX[id],
              abs(x - start) >= Self.dragDistance else { return false }
        counted.insert(id)
        drags += 1
        guard drags >= Self.dragsNeeded else { return false }
        hasAsked = true
        return true
    }

    func ended(_ touch: UITouch) {
        let id = ObjectIdentifier(touch)
        startX[id] = nil
        counted.remove(id)
    }

    /// The pad let go of every finger.
    func reset() {
        startX.removeAll()
        counted.removeAll()
    }
}
