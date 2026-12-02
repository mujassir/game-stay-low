import SwiftUI
import UIKit

/// UIKit touch pad — began/moved/ended/cancelled are reliable; SwiftUI DragGesture often
/// misses onEnded (input sticks) or re-fires oddly (feels like speed spikes).
struct MovePadView: UIViewRepresentable {
    var enabled: Bool
    var onMove: (_ left: Bool, _ right: Bool) -> Void
    var onRelease: () -> Void

    func makeUIView(context: Context) -> MovePadUIView {
        let view = MovePadUIView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onMove = onMove
        view.onRelease = onRelease
        view.isUserInteractionEnabled = enabled
        return view
    }

    func updateUIView(_ uiView: MovePadUIView, context: Context) {
        uiView.onMove = onMove
        uiView.onRelease = onRelease
        if uiView.isUserInteractionEnabled != enabled {
            uiView.isUserInteractionEnabled = enabled
            if !enabled {
                uiView.forceRelease()
            }
        }
    }
}

final class MovePadUIView: UIView {
    var onMove: ((Bool, Bool) -> Void)?
    var onRelease: (() -> Void)?

    /// Fingers on the pad, oldest first. The newest one steers; lifting it hands
    /// control back to the one still held.
    private var activeTouches: [UITouch] = []

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isUserInteractionEnabled else { return false }
        return super.point(inside: point, with: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouches += touches.sorted { $0.timestamp < $1.timestamp }
        steer()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let newest = activeTouches.last, touches.contains(newest) else { return }
        steer()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    func forceRelease() {
        activeTouches.removeAll()
        onRelease?()
    }

    private func lift(_ touches: Set<UITouch>) {
        guard activeTouches.contains(where: touches.contains) else { return }
        activeTouches.removeAll(where: touches.contains)
        steer()
    }

    private func steer() {
        guard let newest = activeTouches.last else {
            onRelease?()
            return
        }
        let goLeft = newest.location(in: self).x < bounds.width * 0.5
        onMove?(goLeft, !goLeft)
    }
}
