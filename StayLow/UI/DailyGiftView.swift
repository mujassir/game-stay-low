import SwiftUI

/// Welcome Back popup: today's gift and progress through the 7-day streak.
struct DailyGiftView: View {
    @Environment(\.appTheme) private var theme

    /// Claim on offer when the popup opened.
    let offer: DailyStreak.Claim
    /// Gems the player has, for keeping a streak after missed days.
    let gems: Int
    /// Grants the rings; returns what was actually claimed (nil if none was available).
    /// `keepStreak` pays gems to continue after missed days instead of starting over.
    let onClaim: (_ keepStreak: Bool) -> DailyStreak.Claim?
    /// Not enough gems to keep the streak: opens the Forge.
    let onOpenForge: () -> Void
    let onClose: () -> Void

    @State private var claimed: DailyStreak.Claim?
    @State private var burst = false

    private var shown: DailyStreak.Claim { claimed ?? offer }

    /// Missed days and the choice still open.
    private var choosing: Bool { claimed == nil && offer.isRecovery }
    private var canKeepStreak: Bool { gems >= offer.recoveryGems }

    private var message: String {
        guard claimed != nil else {
            guard offer.isRecovery else { return "Your daily gift is ready." }
            let missed = offer.missedDays == 1 ? "a day" : "\(offer.missedDays) days"
            return "You missed \(missed). Keep your streak for \(offer.recoveryGems) gems?"
        }
        let tomorrow = shown.isFinalDay ? 1 : shown.day + 1
        return "Come back tomorrow for \(DailyStreak.rings(forDay: tomorrow).formatted()) rings."
    }

    var body: some View {
        VStack(spacing: 14) {
            GameTitle(text: "Welcome Back", size: 32, tint: .blue)

            road
                .frame(minHeight: 250, maxHeight: 480)

            VStack(spacing: 4) {
                Text("Day \(shown.day) of \(DailyStreak.length)")
                    .font(.gameDisplay(18))
                    .foregroundStyle(theme.primaryText)
                Text(message)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if choosing {
                recoveryChoice
            } else {
                MenuButton(title: claimed == nil ? "Claim" : "Continue", style: .primary, size: 24) {
                    if claimed == nil {
                        claim(keepStreak: false)
                    } else {
                        Haptics.ui()
                        onClose()
                    }
                }
            }
        }
    }

    // MARK: - The seven days

    /// How far across the page each day is.
    private static let places: [CGFloat] = [0.14, 0.33, 0.58, 0.77, 0.53, 0.27, 0.56]

    /// The week as a road like the level map's: paved up to today, where the ball is, and the gift at its end.
    private var road: some View {
        GeometryReader { geo in
            let count = DailyStreak.length
            let top: CGFloat = 48
            let step = (geo.size.height - top - 34) / CGFloat(count - 1)
            // Smaller where a short phone leaves little room.
            let disc = min(52, max(30, step * 0.95))
            let spots = Self.places.enumerated().map { day, place in
                CGPoint(x: 24 + (geo.size.width - 48) * place, y: top + step * CGFloat(day))
            }
            way(spots, width: disc * 0.5, fill: 0xFFF4DC, edge: 0xD2B788, line: 0xD3B682)
            if shown.day > 1 {
                way(Array(spots.prefix(shown.day)), width: disc * 0.5, fill: 0xFFC930, edge: 0xD9950F, line: 0xFFEDB0)
            }
            ForEach(1...count, id: \.self) { day in
                let spot = spots[day - 1]
                let side = day == count ? disc * 1.25 : disc
                let isOnRight = day <= 2 || day >= 6
                place(day, side: side).position(x: spot.x, y: spot.y + 2)
                // On a short phone the ball is where yesterday's would be.
                if day != shown.day - 1 || step >= 58 {
                    reward(day)
                        .fixedSize()
                        .frame(width: 120, alignment: isOnRight ? .leading : .trailing)
                        .position(x: spot.x + (isOnRight ? 1 : -1) * (side / 2 + 70), y: spot.y)
                }
            }
            if !shown.isFinalDay || claimed != nil {
                let spot = spots[shown.day - 1]
                let side = shown.isFinalDay ? disc * 1.25 : disc
                MenuIcon("ball", size: 30).position(x: spot.x, y: spot.y - side / 2 - 10)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(shown.rings) rings")
    }

    private func way(_ spots: [CGPoint], width: CGFloat, fill: UInt32, edge: UInt32, line: UInt32) -> some View {
        let path = Path { $0.addLines(spots) }
        let whole = StrokeStyle(lineWidth: width, lineJoin: .round)
        return ZStack {
            path.stroke(Color(hex: edge), style: whole).offset(y: 4)
            path.stroke(Color(hex: fill), style: whole)
            path.stroke(Color(hex: line), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4, 8]))
        }
    }

    private func place(_ day: Int, side: CGFloat) -> some View {
        let isToday = day == shown.day, isDone = day < shown.day || (isToday && claimed != nil)
        let isGift = day == DailyStreak.length && !isDone
        let colors: (UInt32, UInt32) = isDone ? (0x4FC45E, 0x1F7A34) : isToday ? (0xFFD21F, 0xB87700)
            : isGift ? (0xE64A9F, 0xA82A70) : (0x40B6ED, 0x157FB6)
        return MenuBox(fill: Color(hex: colors.0), edge: Color(hex: colors.1), radius: side / 2, depth: 4)
            .frame(width: side, height: side + 4)
            .overlay {
                Group {
                    if isDone {
                        Image(systemName: "checkmark").font(.system(size: side * 0.42, weight: .black)).foregroundStyle(.white)
                    } else if isGift {
                        MenuIcon("gift", size: side * 0.72)
                    } else {
                        Text("\(day)").font(.gameDisplay(side * 0.44)).foregroundStyle(MenuInk.text)
                    }
                }
                .padding(.bottom, 4)
            }
            .background {
                if isToday { Circle().fill(.white.opacity(0.5)).padding(-6).offset(y: -2) }
            }
    }

    private func reward(_ day: Int) -> some View {
        let isToday = day == shown.day
        let rings = isToday ? shown.rings : DailyStreak.rings(forDay: day)
        return HStack(spacing: 5) {
            MenuIcon("home-ring", size: isToday ? 25 : 20)
            Text(isToday ? "+\(rings.formatted())" : rings.formatted())
                .font(isToday ? .gameDisplay(18) : .gameLabel(15))
                .monospacedDigit()
        }
        .foregroundStyle(MenuInk.text)
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .padding(.bottom, 3)
        .frame(height: isToday ? 40 : 32)
        .background { MenuBox(fill: .white, edge: Color(hex: 0xA3B2CE), radius: 20, depth: 3, shine: 0) }
        .overlay { if isToday { ringBurst } }
    }

    /// Keep streak (gems) or Start over; closing keeps the offer for later today.
    private var recoveryChoice: some View {
        VStack(spacing: 12) {
            MenuButton(title: "Keep streak · \(offer.recoveryGems) gems", style: .primary, isEnabled: canKeepStreak) {
                claim(keepStreak: true)
            }
            if !canKeepStreak {
                Button {
                    Haptics.ui()
                    onOpenForge()
                } label: {
                    HStack(spacing: 6) {
                        MenuIcon("home-gem", size: 18)
                        Text("You have \(gems). Get gems in the Forge")
                            .underline()
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.game.gem)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            MenuButton(title: "Start over") {
                claim(keepStreak: false)
            }
            Button {
                Haptics.ui()
                onClose()
            } label: {
                Text("Decide later")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.primaryText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func claim(keepStreak: Bool) {
        guard let result = onClaim(keepStreak) else {
            onClose()
            return
        }
        if result.isFinalDay {
            Haptics.blast()
        } else {
            Haptics.start()
        }
        withAnimation(.easeOut(duration: 0.2)) {
            claimed = result
        }
        if result.isFinalDay {
            withAnimation(.easeOut(duration: 0.9)) {
                burst = true
            }
        }
    }

    /// Day 7 only: rings fly outward from the amount.
    @ViewBuilder
    private var ringBurst: some View {
        if claimed?.isFinalDay == true {
            ForEach(0..<14, id: \.self) { index in
                let angle = Double(index) / 14 * 2 * .pi
                MenuIcon("home-ring", size: 16)
                    .offset(
                        x: burst ? cos(angle) * 120 : 0,
                        y: burst ? sin(angle) * 90 : 0
                    )
                    .opacity(burst ? 0 : 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
