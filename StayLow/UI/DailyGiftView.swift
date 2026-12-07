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
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                GameTitle(text: "Welcome Back", size: 28)

                Text("Day \(shown.day) of \(DailyStreak.length)")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.softText)
            }

            HStack(alignment: .top, spacing: 6) {
                ForEach(1...DailyStreak.length, id: \.self) { day in
                    dayMark(day)
                }
            }
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                RingStyle.Icon(size: 22)
                Text(shown.rings.formatted())
                    .font(.gameDisplay(36))
                    .monospacedDigit()
                    .foregroundStyle(theme.game.gold)
            }
            .overlay { ringBurst }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(shown.rings) rings")

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.dimText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if choosing {
                recoveryChoice
            } else {
                MenuButton(title: claimed == nil ? "Claim" : "Continue", style: .primary) {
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
                        GemStyle.Icon(size: 14)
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
                    .foregroundStyle(theme.dimText)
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

    private func dayMark(_ day: Int) -> some View {
        let isFinal = day == DailyStreak.length
        let isToday = day == shown.day
        let isDone = day < shown.day || (isToday && claimed != nil)
        let size: CGFloat = isFinal ? 38 : 27

        return VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isDone ? RingStyle.gold : Color.clear)
                Circle()
                    .strokeBorder(
                        isToday || isDone ? RingStyle.gold : theme.panelStroke,
                        lineWidth: isToday ? 3 : 1.5
                    )
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(.black)
                } else {
                    Text("\(day)")
                        .font(.gameLabel(size * 0.42))
                        .foregroundStyle(isToday ? theme.primaryText : theme.mutedText)
                }
            }
            .frame(width: size, height: size)
            // Line the small marks up with the centre of the bigger day 7.
            .frame(height: 38)

            if isFinal {
                Text("+\(DailyStreak.finalDayBonus.formatted())")
                    .font(.gameLabel(10))
                    .foregroundStyle(theme.softText)
                    .fixedSize()
                    .frame(width: size)
            }
        }
    }

    /// Day 7 only: rings fly outward from the amount.
    @ViewBuilder
    private var ringBurst: some View {
        if claimed?.isFinalDay == true {
            ForEach(0..<14, id: \.self) { index in
                let angle = Double(index) / 14 * 2 * .pi
                RingStyle.Icon(size: 12)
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
