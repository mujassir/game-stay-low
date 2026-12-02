import SwiftUI

/// Welcome Back popup: today's gift and progress through the 7-day streak.
struct DailyGiftView: View {
    @Environment(\.appTheme) private var theme

    /// Claim on offer when the popup opened.
    let offer: DailyStreak.Claim
    /// Grants the rings; returns what was actually claimed (nil if none was available).
    let onClaim: () -> DailyStreak.Claim?
    let onClose: () -> Void

    @State private var claimed: DailyStreak.Claim?
    @State private var burst = false

    private var shown: DailyStreak.Claim { claimed ?? offer }

    private var message: String {
        guard claimed != nil else {
            return offer.usesGrace
                ? "One missed day forgiven."
                : "Your daily gift is ready."
        }
        let tomorrow = shown.isFinalDay ? 1 : shown.day + 1
        return "Come back tomorrow for \(DailyStreak.rings(forDay: tomorrow).formatted()) rings."
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Welcome Back")
                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                    .tracking(3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text("Day \(shown.day) of \(DailyStreak.length)")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .tracking(2)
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
                    .font(.system(size: 36, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(RingStyle.gold)
            }
            .overlay { ringBurst }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(shown.rings) rings")

            Text(message)
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.dimText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            MenuButton(title: claimed == nil ? "Claim" : "Continue", style: .primary) {
                if claimed == nil {
                    claim()
                } else {
                    Haptics.ui()
                    onClose()
                }
            }
        }
    }

    private func claim() {
        guard let result = onClaim() else {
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
                        .font(.system(size: size * 0.42, weight: .bold, design: .monospaced))
                        .foregroundStyle(isToday ? theme.primaryText : theme.mutedText)
                }
            }
            .frame(width: size, height: size)
            // Line the small marks up with the centre of the bigger day 7.
            .frame(height: 38)

            if isFinal {
                Text("+\(DailyStreak.finalDayBonus.formatted())")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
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
