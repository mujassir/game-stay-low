import SwiftUI

// In-run controls: pause, Burst meter and 2× toggle.

/// Eleven-point star used for Burst.
struct BurstShape: Shape {
    var points = 11

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<(points * 2) {
            let radius = index.isMultiple(of: 2) ? outer : outer * 0.62
            let angle = Double(index) / Double(points * 2) * 2 * .pi - .pi / 2
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Round raised face shared by the in-run controls.
private struct RoundKey: View {
    let fill: AnyShapeStyle
    let edge: Color
    var depth: CGFloat = 4

    var body: some View {
        Circle()
            .fill(fill)
            .background { Circle().fill(edge).offset(y: depth) }
    }
}

struct PauseButton: View {
    @Environment(\.appTheme) private var theme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Capsule().frame(width: 5, height: 16)
                Capsule().frame(width: 5, height: 16)
            }
            .foregroundStyle(theme.game.text)
            .frame(width: 40, height: 38)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 13, depth: 3))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .accessibilityLabel("Pause")
    }
}

/// Fills with gold from the bottom as rings are collected; pulses when ready.
struct BurstButton: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let charge: Int
    let capacity: Int
    let action: () -> Void

    static let size: CGFloat = 52

    private static let gold = LinearGradient(
        colors: [Color(red: 1.0, green: 0.90, blue: 0.36), Color(red: 1.0, green: 0.56, blue: 0.06)],
        startPoint: .top,
        endPoint: .bottom
    )

    private var progress: CGFloat {
        guard capacity > 0 else { return 0 }
        return min(1, CGFloat(charge) / CGFloat(capacity))
    }

    private var ready: Bool { charge >= capacity }

    var body: some View {
        Button {
            guard ready else { return }
            action()
        } label: {
            ZStack {
                if ready, !reduceMotion {
                    halo
                }

                RoundKey(
                    fill: AnyShapeStyle(theme.game.key),
                    edge: ready ? Color(red: 0.70, green: 0.34, blue: 0.0) : theme.game.keyEdge
                )

                // Gold rising from the bottom.
                Rectangle()
                    .fill(Self.gold)
                    .frame(height: Self.size * progress)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .clipShape(Circle())
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: charge)

                Circle()
                    .strokeBorder(
                        ready ? Color.white.opacity(0.85) : theme.game.keyEdge,
                        lineWidth: 2.5
                    )

                BurstShape()
                    .fill(ready ? Color.white : theme.game.text.opacity(0.30 + 0.35 * progress))
                    .frame(width: 26, height: 26)
                    .shadow(color: ready ? Color(red: 0.62, green: 0.26, blue: 0).opacity(0.7) : .clear, radius: 0, y: 1.5)
                    .modifier(ReadyPulse(active: ready && !reduceMotion))
            }
            .frame(width: Self.size, height: Self.size)
            .padding(.bottom, 4)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityLabel(ready ? "Burst ready" : "Burst charge \(charge) of \(capacity)")
    }

    private var halo: some View {
        Circle()
            .stroke(Color(red: 1.0, green: 0.62, blue: 0.08), lineWidth: 4)
            .phaseAnimator([false, true]) { ring, grown in
                ring
                    .scaleEffect(grown ? 1.5 : 1)
                    .opacity(grown ? 0 : 0.9)
            } animation: { grown in
                grown ? .easeOut(duration: 0.8) : .linear(duration: 0.01)
            }
    }
}

private struct ReadyPulse: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { icon, big in
                icon.scaleEffect(big ? 1.22 : 0.95)
            } animation: { _ in
                .easeInOut(duration: 0.4)
            }
        } else {
            content
        }
    }
}

/// 2× toggle. Off is a plain key, manual is lime, auto is blue with an AUTO tag.
struct DoubleSpeedButton: View {
    @Environment(\.appTheme) private var theme

    let mode: DoubleSpeedMode
    let onSingleTap: () -> Void
    let onAuto: () -> Void

    private static let autoBlue = Color(red: 0.06, green: 0.46, blue: 0.86)
    private static let autoEdge = Color(red: 0.02, green: 0.26, blue: 0.56)

    var body: some View {
        ZStack {
            RoundKey(fill: AnyShapeStyle(fill), edge: edge)

            Circle()
                .strokeBorder(mode == .off ? theme.game.keyEdge : Color.white.opacity(0.75), lineWidth: 2.5)

            VStack(spacing: 1) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 12, weight: .black))
                Text("2×")
                    .font(.gameLabel(16))
            }
            .foregroundStyle(ink)
        }
        .frame(width: BurstButton.size, height: BurstButton.size)
        .overlay(alignment: .bottom) {
            if mode != .off {
                Text(mode == .auto ? "AUTO" : "ON")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background { Capsule().fill(edge) }
                    .fixedSize()
                    .offset(y: 10)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.bottom, 4)
        .contentShape(Circle())
        .onTapGesture(count: 2) { onAuto() }
        .onTapGesture(count: 1) { onSingleTap() }
        .onLongPressGesture(minimumDuration: 0.45) { onAuto() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint("Single tap for manual 2x in the lower 75%. Double tap or long press for auto re-enable.")
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: mode)
    }

    private var fill: Color {
        switch mode {
        case .off: return theme.game.key
        case .manual: return theme.game.accent
        case .auto: return Self.autoBlue
        }
    }

    private var edge: Color {
        switch mode {
        case .off: return theme.game.keyEdge
        case .manual: return theme.game.accentEdge
        case .auto: return Self.autoEdge
        }
    }

    private var ink: Color {
        switch mode {
        case .off: return theme.game.softText
        case .manual: return theme.game.onAccent
        case .auto: return .white
        }
    }

    private var accessibilityTitle: String {
        switch mode {
        case .off: return "2x speed off"
        case .manual: return "2x speed manual"
        case .auto: return "2x speed auto"
        }
    }
}
