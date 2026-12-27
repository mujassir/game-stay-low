import SwiftUI

/// Rings or gems flying from a Claim button into the bank pill, adding to the count as each lands.
struct RewardFlight: Identifiable {
    enum Kind { case rings, gems }

    let id = UUID()
    let kind: Kind
    let from: CGPoint
    /// How much this one piece adds when it lands.
    let amount: Int
    let delay: Double
    /// Sideways bow of the path, so pieces fan out.
    let bow: CGFloat

    /// Splits a reward into a few pieces that together add up to `total`.
    static func burst(_ kind: Kind, total: Int, from: CGPoint) -> [RewardFlight] {
        let pieces = max(1, min(total, kind == .rings ? 8 : 5))
        return (0..<pieces).map { i in
            let share = total / pieces + (i < total % pieces ? 1 : 0)
            let spread = pieces == 1 ? 0 : CGFloat(i) / CGFloat(pieces - 1) - 0.5
            return RewardFlight(
                kind: kind,
                from: from,
                amount: share,
                delay: Double(i) * 0.07,
                bow: spread * 160 + CGFloat.random(in: -20...20)
            )
        }
    }
}

/// One flying piece. Pops out at the button, arcs up to `to`, then calls `onArrive`.
struct RewardFlightView: View {
    let flight: RewardFlight
    let to: CGPoint
    let onArrive: () -> Void

    @State private var popped = false
    @State private var progress: CGFloat = 0

    var body: some View {
        icon
            .modifier(ArcPosition(progress: progress, from: flight.from, to: to, bow: flight.bow))
            .scaleEffect(popped ? 1 - 0.35 * progress : 0.2)
            .opacity(popped ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.55).delay(flight.delay)) {
                    popped = true
                }
                withAnimation(.easeIn(duration: 0.55).delay(flight.delay + 0.12)) {
                    progress = 1
                } completion: {
                    onArrive()
                }
            }
    }

    @ViewBuilder
    private var icon: some View {
        switch flight.kind {
        case .rings: RingStyle.Icon(size: 24)
        case .gems: GemStyle.Icon(size: 25)
        }
    }
}

/// Places a view along a curve from `from` to `to`, bowed sideways by `bow`.
private struct ArcPosition: ViewModifier, Animatable {
    var progress: CGFloat
    let from: CGPoint
    let to: CGPoint
    let bow: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        // Quadratic curve; the control point sits out to the side and a little below the start,
        // so pieces first spill outward, then swoop up into the pill.
        let control = CGPoint(x: from.x + bow, y: from.y + 30)
        let t = progress
        let u = 1 - t
        let x = u * u * from.x + 2 * u * t * control.x + t * t * to.x
        let y = u * u * from.y + 2 * u * t * control.y + t * t * to.y
        return content.position(x: x, y: y)
    }
}
