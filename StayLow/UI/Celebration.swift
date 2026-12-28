import SwiftUI

// Short bursts of light for good moments: a star landing, a boss beaten, a new zone. Each ends by
// itself, takes no touches, and is left out with Reduce Motion by whoever shows it.

/// Dots thrown out of the middle, once.
struct SparkBurst: View {
    var count = 14
    var reach: CGFloat = 90
    var colors: [Color] = [Color(hex: 0xFFD21F), .white, Color(hex: 0xFFA800)]

    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            ForEach(0..<colors.count, id: \.self) { i in
                Sparks(progress: progress, count: count, reach: reach, part: i, parts: colors.count)
                    .fill(colors[i])
            }
        }
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.timingCurve(0.1, 0.7, 0.3, 1, duration: 0.65)) { progress = 1 }
        }
    }

    private struct Sparks: Shape {
        var progress: CGFloat
        let count: Int
        let reach: CGFloat
        let part: Int
        let parts: Int

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func path(in rect: CGRect) -> Path {
            guard progress > 0, progress < 1 else { return Path() }
            return Path { path in
                for i in stride(from: part, to: count, by: parts) {
                    let angle = Double(i) / Double(count) * 2 * .pi
                    // Uneven, but the same each time.
                    let far = reach * (0.65 + 0.35 * CGFloat(abs(sin(Double(i) * 2.4))))
                    let radius = (5 + 3 * CGFloat(i % 3) / 2) * (1 - progress)
                    let x = rect.midX + CGFloat(cos(angle)) * far * progress
                    let y = rect.midY + CGFloat(sin(angle)) * far * progress
                    path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
                }
            }
        }
    }
}

/// Beams of light that open behind something and stay.
struct LightRays: View {
    var color = Color(hex: 0xFFC930)
    var size: CGFloat = 340

    @State private var open = false

    var body: some View {
        Beams()
            .fill(RadialGradient(colors: [color.opacity(0.55), color.opacity(0)], center: .center, startRadius: 10, endRadius: size / 2))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(open ? 24 : -20))
            .scaleEffect(open ? 1 : 0.3)
            .opacity(open ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeOut(duration: 1.1)) { open = true }
            }
    }

    private struct Beams: Shape {
        func path(in rect: CGRect) -> Path {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            return Path { path in
                for i in 0..<14 {
                    let start = Double(i) / 14 * 360
                    path.move(to: center)
                    path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(start), endAngle: .degrees(start + 11), clockwise: false)
                    path.closeSubpath()
                }
            }
        }
    }
}

/// Shakes from side to side each time `count` goes up.
struct Rattle: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(count * .pi * 6), y: 0))
    }
}

/// A new zone: its lock breaks open over the zone's own sky. A tap ends it early.
struct ZoneUnlockMoment: View {
    let zone: MapZone
    let onSkip: () -> Void

    @State private var washed = false
    @State private var rattles: CGFloat = 0
    @State private var opened = false

    var body: some View {
        let look = ZoneLook.of(zone.number)
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [look.top, look.bottom], startPoint: .top, endPoint: .bottom)
                    .mask {
                        Circle()
                            .frame(width: 2.4 * geo.size.height, height: 2.4 * geo.size.height)
                            .scaleEffect(washed ? 1 : 0.001)
                    }
                if opened {
                    LightRays(color: .white, size: 520)
                }
                VStack(spacing: 18) {
                    ZStack {
                        if opened {
                            SparkBurst(count: 24, reach: 170, colors: [.white, Color(hex: 0xFFD21F), look.ground])
                            MenuIcon("home-map", size: 130)
                                .transition(.scale(scale: 0.2).combined(with: .opacity))
                        } else {
                            MenuIcon("lock", size: 110)
                                .modifier(Rattle(count: rattles))
                        }
                    }
                    .frame(height: 140)
                    RaisedTitle(text: "Zone \(zone.number): \(zone.name)", size: 32, tint: .gold)
                        .scaleEffect(opened ? 1 : 0.5)
                        .opacity(opened ? 1 : 0)
                        .padding(.horizontal, 24)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: onSkip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Zone \(zone.number) unlocked: \(zone.name)")
        .accessibilityAddTraits(.isButton)
        .task {
            withAnimation(.easeOut(duration: 0.45)) { washed = true }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.linear(duration: 0.35)) { rattles += 1 }
            Haptics.land()
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { opened = true }
            Haptics.celebrate()
            SoundManager.shared.playWin()
        }
    }
}
