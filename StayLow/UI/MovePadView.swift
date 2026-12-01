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
        view.isMultipleTouchEnabled = false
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

    private var activeTouch: UITouch?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isUserInteractionEnabled else { return false }
        return super.point(inside: point, with: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        activeTouch = touch
        report(touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        report(activeTouch)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        self.activeTouch = nil
        onRelease?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        self.activeTouch = nil
        onRelease?()
    }

    func forceRelease() {
        activeTouch = nil
        onRelease?()
    }

    private func report(_ touch: UITouch) {
        let x = touch.location(in: self).x
        let goLeft = x < bounds.width * 0.5
        onMove?(goLeft, !goLeft)
    }
}
