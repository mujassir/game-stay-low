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

            stairs
                .frame(minHeight: 230, maxHeight: 430)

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

    private static let barWidth: CGFloat = 80

    /// One bar a day, stepping down to the present, with the ball on today's.
    private var stairs: some View {
        GeometryReader { geo in
            let count = DailyStreak.length
            let step = (geo.size.height - 74) / CGFloat(count - 1)
            ForEach(1...count, id: \.self) { day in
                let share = CGFloat(day - 1) / CGFloat(count - 1)
                let x = Self.barWidth / 2 + share * (geo.size.width - Self.barWidth)
                let y = 58 + CGFloat(day - 1) * step
                bar(day)
                    .position(x: x, y: y)
                reward(day)
                    .fixedSize()
                    .frame(width: 120, alignment: day <= 4 ? .leading : .trailing)
                    .position(x: x + (day <= 4 ? 1 : -1) * (Self.barWidth / 2 + 68), y: y)
                if day == count, shown.day != count || claimed == nil {
                    MenuIcon("gift", size: 50)
                        .position(x: x, y: y - 36)
                }
            }
            let share = CGFloat(shown.day - 1) / CGFloat(count - 1)
            MenuIcon("ball", size: 32)
                .position(
                    x: Self.barWidth / 2 + share * (geo.size.width - Self.barWidth) - (shown.isFinalDay ? 40 : 0),
                    y: 58 + CGFloat(shown.day - 1) * step - (shown.isFinalDay ? 0 : 29)
                )
                .opacity(shown.isFinalDay ? 0 : 1)
        }
        .accessibilityElement()
        .accessibilityLabel("\(shown.rings) rings")
    }

    private func bar(_ day: Int) -> some View {
        let isToday = day == shown.day, isDone = day < shown.day || (isToday && claimed != nil)
        let colors: (UInt32, UInt32) = isDone ? (0x7FDB4B, 0x3E8F1C) : isToday ? (0xFFD21F, 0xB87700)
            : day == DailyStreak.length ? (0xE7A6FF, 0x9B4DCC) : (0x8CC6E4, 0x5E9FC4)
        return Text("Day \(day)")
            .font(.gameLabel(14))
            .foregroundStyle(MenuInk.text)
            .padding(.bottom, 3)
            .frame(width: Self.barWidth, height: 28)
            .background { MenuBox(fill: Color(hex: colors.0), edge: Color(hex: colors.1), radius: 14, depth: 3) }
    }

    @ViewBuilder
    private func reward(_ day: Int) -> some View {
        let isToday = day == shown.day
        let rings = isToday ? shown.rings : DailyStreak.rings(forDay: day)
        if isToday {
            HStack(spacing: 6) {
                MenuIcon("home-ring", size: 26)
                Text("+\(rings.formatted())")
                    .font(.gameDisplay(20))
                    .monospacedDigit()
            }
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background { MenuBox(fill: .white, edge: .white, radius: 21, depth: 0, shine: 0) }
            .overlay { ringBurst }
        } else {
            HStack(spacing: 5) {
                MenuIcon(day < shown.day ? "check" : "home-ring", size: 20)
                Text(rings.formatted())
                    .font(.gameLabel(15))
                    .monospacedDigit()
            }
            .foregroundStyle(theme.primaryText)
        }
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
