import SwiftUI
import UIKit

/// UIKit touch pad — began/moved/ended/cancelled are reliable; SwiftUI DragGesture often
/// misses onEnded (input sticks) or re-fires oddly (feels like speed spikes).
struct MovePadView: UIViewRepresentable {
    var enabled: Bool
    var style: ControlStyle = .tapSides
    var onMove: (_ left: Bool, _ right: Bool) -> Void
    /// Slide: a finger took over steering.
    var onSlideBegin: () -> Void = {}
    /// Slide: the steering finger moved this many points sideways.
    var onSlide: (_ dx: CGFloat) -> Void = { _ in }
    var onRelease: () -> Void
    /// Two thumbs: the player keeps dragging, as if expecting to slide.
    var onDragNoticed: () -> Void = {}

    func makeUIView(context: Context) -> MovePadUIView {
        let view = MovePadUIView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        apply(to: view)
        view.isUserInteractionEnabled = enabled
        return view
    }

    func updateUIView(_ uiView: MovePadUIView, context: Context) {
        apply(to: uiView)
        if uiView.isUserInteractionEnabled != enabled {
            uiView.isUserInteractionEnabled = enabled
            if !enabled {
                uiView.forceRelease()
            }
        }
    }

    private func apply(to view: MovePadUIView) {
        view.onMove = onMove
        view.onSlideBegin = onSlideBegin
        view.onSlide = onSlide
        view.onRelease = onRelease
        view.onDragNoticed = onDragNoticed
        view.style = style
    }
}

final class MovePadUIView: UIView {
    var onMove: ((Bool, Bool) -> Void)?
    var onSlideBegin: (() -> Void)?
    var onSlide: ((CGFloat) -> Void)?
    var onRelease: (() -> Void)?
    var onDragNoticed: (() -> Void)?

    var style: ControlStyle = .tapSides {
        didSet {
            guard style != oldValue else { return }
            // Start the new style cleanly from the fingers still down.
            steeringTouch = nil
            steer()
        }
    }

    /// Fingers on the pad, oldest first. The newest one steers; lifting it hands
    /// control back to the one still held.
    private var activeTouches: [UITouch] = []
    /// Slide: the finger steering now and where it was last seen.
    private var steeringTouch: UITouch?
    private var lastSlideX: CGFloat = 0

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isUserInteractionEnabled else { return false }
        return super.point(inside: point, with: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouches += touches.sorted { $0.timestamp < $1.timestamp }
        for touch in touches {
            ThumbDetector.shared.began(touch, x: touch.location(in: self).x)
        }
        steer()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if style == .tapSides,
           touches.contains(where: { ThumbDetector.shared.moved($0, x: $0.location(in: self).x) }) {
            onDragNoticed?()
        }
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
        ThumbDetector.shared.reset()
        activeTouches.removeAll()
        steeringTouch = nil
        onRelease?()
    }

    private func lift(_ touches: Set<UITouch>) {
        touches.forEach(ThumbDetector.shared.ended)
        guard activeTouches.contains(where: touches.contains) else { return }
        activeTouches.removeAll(where: touches.contains)
        steer()
    }

    private func steer() {
        guard let newest = activeTouches.last else {
            steeringTouch = nil
            onRelease?()
            return
        }
        let x = newest.location(in: self).x
        switch style {
        case .tapSides:
            let goLeft = x < bounds.width * 0.5
            onMove?(goLeft, !goLeft)
        case .slide:
            if newest !== steeringTouch {
                // A new finger steers: the ball's target starts again from the ball.
                steeringTouch = newest
                lastSlideX = x
                onSlideBegin?()
            } else {
                let dx = x - lastSlideX
                lastSlideX = x
                if dx != 0 {
                    onSlide?(dx)
                }
            }
        }
    }
}
