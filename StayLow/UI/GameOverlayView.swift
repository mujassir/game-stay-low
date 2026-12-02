import SwiftUI
import UIKit

private enum MenuScreen: Equatable {
    case root
    case settings
    case leaderboard
    case challenges
    case forge
}

struct GameOverlayView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var challenges = ChallengeStore.shared
    @Environment(\.appTheme) private var theme

    @State private var menuScreen: MenuScreen = .root
    /// Gift shown in the Welcome Back popup; nil hides it.
    @State private var welcomeBackOffer: DailyStreak.Claim?
    @State private var showTutorial = false
    @State private var tutorialStartsGame = false
    /// Welcome bonus shown on this tutorial run; fixed when it opens so the badge
    /// doesn't vanish mid-fade after the rings are granted.
    @State private var tutorialBonus: Int?

    var body: some View {
        ZStack {
            dangerGradient

            if session.state == .play {
                MovePadView(
                    enabled: true,
                    onMove: { left, right in
                        session.setMove(left: left, right: right)
                    },
                    onRelease: {
                        session.clearMove()
                    }
                )
                .ignoresSafeArea()
            }

            VStack {
                HStack(alignment: .top) {
                    // Reserve space for pause + rings on the left during play.
                    Color.clear.frame(width: session.state == .play ? 110 : 44, height: 44)
                    Spacer(minLength: 0)
                    levelHeader
                    Spacer(minLength: 0)
                    scoreHeader
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .allowsHitTesting(false)

            if session.state == .play {
                pauseAndBlastControls
                doubleSpeedControl
            } else if session.isInRun {
                // Keep ring count visible while paused / countdown.
                bankHeader
                    .padding(.top, 18)
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .allowsHitTesting(false)
            }

            if session.state == .countdown {
                countdownOverlay
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if showsMenuChrome {
                menuScrim
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                Group {
                    switch session.state {
                    case .title:
                        mainMenu
                            .padding(.horizontal, 28)
                    case .paused:
                        pauseMenu
                            .padding(.horizontal, 22)
                            .padding(.vertical, 28)
                            .frame(maxWidth: .infinity)
                            .background { pausePanelBackground }
                    case .dead:
                        gameOverMenu
                            .padding(.horizontal, 22)
                            .padding(.vertical, 28)
                            .frame(maxWidth: .infinity)
                            .background { gameOverPanelBackground }
                    default:
                        EmptyView()
                    }
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, session.state == .title ? 0 : 24)
                .contentShape(Rectangle())
            }

            if let welcomeBackOffer {
                welcomeBackOverlay(offer: welcomeBackOffer)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(40)
            }

            if showTutorial {
                TutorialView(
                    welcomeBonus: tutorialBonus,
                    finishTitle: tutorialStartsGame ? "Let’s Begin" : "Back",
                    onSkip: { finishTutorial(startGame: tutorialStartsGame) },
                    onBegin: { finishTutorial(startGame: tutorialStartsGame) }
                )
                    .transition(.opacity)
                    .zIndex(50)
            }
        }
        .onAppear {
            if !settings.hasSeenTutorial && session.state == .title {
                // First launch opens on the tutorial; finishing or skipping it starts the first run.
                presentTutorial(startsGame: true)
            } else {
                presentWelcomeBackIfNeeded()
            }
        }
        .onChange(of: session.state) { _, newState in
            if newState != .play {
                session.clearMove()
            }
            if newState == .title {
                challenges.refresh()
                presentWelcomeBackIfNeeded()
            }
            // Keep menuScreen as-is so Game Over → Leaderboard can land on that page.
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            leaderboard.refreshDailyBonusAvailability()
            challenges.refresh()
            if session.state == .title {
                presentWelcomeBackIfNeeded()
            }
        }
    }

    private func presentWelcomeBackIfNeeded() {
        leaderboard.refreshDailyBonusAvailability()
        guard session.state == .title,
              let claim = leaderboard.nextDailyClaim,
              welcomeBackOffer == nil,
              !showTutorial else { return }
        withAnimation(.easeOut(duration: 0.22)) {
            welcomeBackOffer = claim
        }
    }

    /// Opens the tutorial. From the first Play tap, skipping it still starts the run;
    /// from How to Play, skipping just closes it.
    private func presentTutorial(startsGame: Bool) {
        tutorialStartsGame = startsGame
        tutorialBonus = startsGame && leaderboard.welcomeBonusAvailable
            ? LocalLeaderboard.welcomeBonusRings
            : nil
        withAnimation(.easeOut(duration: 0.2)) {
            showTutorial = true
        }
    }

    private func finishTutorial(startGame: Bool) {
        settings.hasSeenTutorial = true
        if tutorialBonus != nil {
            leaderboard.claimWelcomeBonus()
        }
        withAnimation(.easeOut(duration: 0.2)) {
            showTutorial = false
        }
        if startGame {
            menuScreen = .root
            session.requestStart()
        } else {
            presentWelcomeBackIfNeeded()
        }
    }

    private func welcomeBackOverlay(offer: DailyStreak.Claim) -> some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .allowsHitTesting(true)

            DailyGiftView(
                offer: offer,
                onClaim: { leaderboard.claimDailyBonus() },
                onClose: {
                    withAnimation(.easeOut(duration: 0.18)) {
                        welcomeBackOffer = nil
                    }
                }
            )
            .padding(.horizontal, 28)
            .padding(.vertical, 30)
            .frame(maxWidth: 340)
            .background { pausePanelBackground }
            .padding(.horizontal, 28)
        }
    }

    private var showsMenuChrome: Bool {
        switch session.state {
        case .title, .paused, .dead: return true
        default: return false
        }
    }

    private static let leaderboardDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static func leaderboardDateString(_ date: Date) -> String {
        leaderboardDateFormatter.string(from: date).uppercased()
    }

    private var pauseAndBlastControls: some View {
        Color.clear
            .allowsHitTesting(false)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 4) {
                        Button {
                            Haptics.ui()
                            session.requestPause()
                        } label: {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(theme.pauseIcon)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Pause")

                        bankHeader
                    }

                    if session.magnetActive {
                        MagnetTimerBadge(
                            remaining: session.magnetRemaining,
                            duration: session.magnetDuration
                        )
                        .padding(.leading, 2)
                        .transition(.scale.combined(with: .opacity))
                    }

                    if session.slowdownActive {
                        SlowdownTimerBadge(
                            remaining: session.slowdownRemaining,
                            duration: session.slowdownDuration
                        )
                        .padding(.leading, 2)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.top, 8)
                .padding(.leading, 8)
                .animation(.easeOut(duration: 0.2), value: session.magnetActive)
                .animation(.easeOut(duration: 0.2), value: session.slowdownActive)
            }
    }

    private var doubleSpeedControl: some View {
        VStack {
            Spacer(minLength: 0)
            HStack {
                VStack(spacing: 8) {
                    BlastPipButton(
                        charge: session.blastCharge,
                        capacity: session.blastCapacity,
                        isLight: theme.isLight
                    ) {
                        session.requestBlast()
                    }

                    DoubleSpeedButton(mode: session.doubleSpeedMode) {
                        session.requestDoubleSpeedSingleTap()
                    } onAuto: {
                        session.requestDoubleSpeedAuto()
                    }
                }
                .padding(.leading, 14)
                .padding(.bottom, 22)
                Spacer(minLength: 0)
            }
        }
        .allowsHitTesting(true)
    }

    private var levelHeader: some View {
        Text(session.isInRun ? "Level \(session.level)" : "")
            .font(.system(size: 14, weight: .semibold, design: .monospaced))
            .tracking(1.5)
            .foregroundStyle(theme.hudLevel)
            .padding(.top, 18)
            .opacity(session.isInRun ? 1 : 0)
            .accessibilityLabel("Level \(session.level)")
    }

    private var ringHeader: some View {
        HStack(spacing: 6) {
            RingStyle.Icon()
            Text("\(session.rings)")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(RingStyle.gold)
        }
        .frame(minHeight: 44, alignment: .center)
        .accessibilityLabel("Rings \(session.rings)")
    }

    private var gemHeader: some View {
        HStack(spacing: 5) {
            GemStyle.Icon(size: 14)
            Text("\(leaderboard.totalGems)")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(GemStyle.purple)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gems \(leaderboard.totalGems)")
    }

    /// Top-left counts: the gem bank, then this run's rings.
    private var bankHeader: some View {
        HStack(spacing: 10) {
            gemHeader
            ringHeader
        }
    }

    private var scoreHeader: some View {
        Text(session.isInRun ? "\(session.score)" : "")
            .font(.system(size: 16, weight: .medium, design: .monospaced))
            .tracking(2.5)
            .foregroundStyle(theme.hudScore)
            .padding(.top, 18)
            .padding(.trailing, 4)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .opacity(session.isInRun ? 1 : 0)
            .accessibilityLabel("Score \(session.score)")
    }

    private var countdownOverlay: some View {
        let secondsLeft = max(1, Int(ceil(session.countdownRemaining)))
        return ZStack {
            theme.canvas.opacity(theme.isLight ? 0.55 : 0.58)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                Text("\(secondsLeft)")
                    .font(.system(size: 140, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.countdown)
                    .shadow(color: theme.countdownShadow, radius: 0, x: 0, y: 0)
                    .shadow(color: theme.isLight ? .white : .black, radius: 0, x: 4, y: 4)
                    .shadow(color: theme.isLight ? Color.black.opacity(0.25) : Color.white.opacity(0.35), radius: 18, y: 0)
                    .scaleEffect(1.0)
                    .id(secondsLeft)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 1.35).combined(with: .opacity),
                        removal: .opacity
                    ))

                Text("GET READY")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(theme.softText)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: secondsLeft)
        }
    }

    // MARK: - Main menu

    @ViewBuilder
    private var mainMenu: some View {
        switch menuScreen {
        case .root:
            mainMenuRoot
        case .settings:
            settingsMenu
        case .leaderboard:
            leaderboardMenu
        case .challenges:
            ChallengesView {
                menuScreen = .root
            }
        case .forge:
            ForgeView {
                menuScreen = .root
            }
        }
    }

    private var mainMenuRoot: some View {
        VStack(spacing: 22) {
            VStack(spacing: 10) {
                Text("Stay Low")
                    .font(.system(size: 40, weight: .semibold, design: .monospaced))
                    .tracking(4)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.primaryText)

                Text("Stay down. Don’t hit the top.")
                    .font(.system(size: 13, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.dimText)
                    .multilineTextAlignment(.center)

                if leaderboard.bestScore > 0 {
                    Text("BEST \(leaderboard.bestScore)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.mutedText)
                        .padding(.top, 4)
                }
            }
            .padding(.bottom, 8)

            VStack(spacing: 12) {
                MenuButton(title: "Play", icon: "play.fill", style: .primary) {
                    Haptics.ui()
                    if settings.hasSeenTutorial {
                        session.requestStart()
                    } else {
                        presentTutorial(startsGame: true)
                    }
                }
                MenuButton(title: "Missions", icon: "target", badge: challenges.claimableCount) {
                    Haptics.ui()
                    menuScreen = .challenges
                }
                MenuButton(title: "Forge", icon: "flame.fill") {
                    Haptics.ui()
                    menuScreen = .forge
                }
                MenuButton(title: "Leaderboard", icon: "trophy.fill") {
                    Haptics.ui()
                    menuScreen = .leaderboard
                }
                MenuButton(title: "How to Play", icon: "questionmark.circle.fill") {
                    Haptics.ui()
                    presentTutorial(startsGame: false)
                }
                MenuButton(title: "Settings", icon: "gearshape.fill") {
                    Haptics.ui()
                    menuScreen = .settings
                }
            }
        }
    }

    private var leaderboardMenu: some View {
        VStack(spacing: 18) {
            menuTitle("Leaderboard")

            HStack(spacing: 8) {
                RingStyle.Icon(size: 14)
                Text("TOTAL RINGS \(leaderboard.totalRings)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(RingStyle.gold)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                GemStyle.Icon(size: 16)
                Text("TOTAL GEMS \(leaderboard.totalGems)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(GemStyle.purple)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .padding(.top, -8)

            if leaderboard.entries.isEmpty {
                Text("No scores yet.\nPlay a run to set a record.")
                    .font(.system(size: 13, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text("#")
                            .frame(width: 28, alignment: .leading)
                        Text("SCORE")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("DATE")
                            .frame(width: 72, alignment: .trailing)
                        Text("LV")
                            .frame(width: 32, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(theme.dimText)
                    .padding(.bottom, 10)

                    ForEach(Array(leaderboard.entries.enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .frame(width: 28, alignment: .leading)
                                .foregroundStyle(index == 0 ? theme.leaderboardTop : theme.mutedText)
                            Text("\(entry.score)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(index == 0 ? theme.leaderboardTop : theme.secondaryText)
                            Text(Self.leaderboardDateString(entry.date))
                                .frame(width: 72, alignment: .trailing)
                                .foregroundStyle(theme.mutedText)
                            Text("\(entry.level)")
                                .frame(width: 32, alignment: .trailing)
                                .foregroundStyle(theme.softText)
                        }
                        .font(.system(size: 14, weight: index == 0 ? .bold : .medium, design: .monospaced))
                        .padding(.vertical, 8)

                        if index < leaderboard.entries.count - 1 {
                            Rectangle()
                                .fill(theme.divider)
                                .frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }

            VStack(spacing: 12) {
                MenuButton(title: "Game Center Boards", style: .secondaryStrong) {
                    Haptics.ui()
                    session.openGameCenterLeaderboards()
                }
                MenuButton(title: "Back") {
                    Haptics.ui()
                    menuScreen = .root
                }
            }
        }
    }

    private var settingsMenu: some View {
        VStack(spacing: 22) {
            menuTitle("Settings")

            VStack(spacing: 14) {
                SettingsAppearanceRow(selection: $settings.appearance)
                SettingsToggleRow(
                    title: "Music",
                    isOn: $settings.musicEnabled
                )
                SettingsToggleRow(
                    title: "Haptics",
                    isOn: $settings.hapticsEnabled
                )
            }
            .padding(.vertical, 4)

            VStack(spacing: 12) {
                MenuButton(title: "Game Center", style: .secondaryStrong) {
                    Haptics.ui()
                    session.openGameCenter()
                }
                MenuButton(title: "Back") {
                    Haptics.ui()
                    menuScreen = .root
                }
            }
        }
    }

    // MARK: - Pause

    private var pauseMenu: some View {
        VStack(spacing: 20) {
            Text("Paused")
                .font(.system(size: 30, weight: .bold, design: .monospaced))
                .tracking(4)
                .textCase(.uppercase)
                .foregroundStyle(theme.primaryText)

            HStack(spacing: 24) {
                VStack(spacing: 4) {
                    Text("LEVEL")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.mutedText)
                    Text("\(session.level)")
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                }
                VStack(spacing: 4) {
                    Text("RINGS")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.mutedText)
                    Text("\(session.rings)")
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.18))
                }
                VStack(spacing: 4) {
                    Text("SCORE")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.mutedText)
                    Text("\(session.score)")
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                }
            }
            .padding(.bottom, 8)

            VStack(spacing: 12) {
                MenuButton(title: "Resume", style: .primary) {
                    Haptics.ui()
                    session.requestResume()
                }
                MenuButton(title: "Main Menu", style: .secondaryStrong) {
                    Haptics.ui()
                    menuScreen = .root
                    session.requestMenu()
                }
            }
        }
    }

    // MARK: - Game over

    private var gameOverMenu: some View {
        VStack(spacing: 18) {
            Text("Game Over")
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .tracking(3)
                .textCase(.uppercase)
                .foregroundStyle(Color(red: 0.86, green: 0.22, blue: 0.22))

            VStack(spacing: 6) {
                HStack(spacing: 16) {
                    Text("LEVEL \(session.level)")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.softText)
                    Text("RINGS \(session.rings)")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.18))
                }

                Text("SCORE")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(theme.mutedText)

                Text("\(session.finalScore)")
                    .font(.system(size: 64, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.primaryText)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .padding(.bottom, 10)

            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    Text("Ring Bank:")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(1.5)
                        .textCase(.uppercase)
                        .foregroundStyle(theme.mutedText)
                    RingStyle.Icon()
                    Text("\(leaderboard.totalRings)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.18))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityLabel("Ring bank \(leaderboard.totalRings)")

                HStack(spacing: 6) {
                    Text("Gem Bank:")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(1.5)
                        .textCase(.uppercase)
                        .foregroundStyle(theme.mutedText)
                    GemStyle.Icon(size: 14)
                    Text("\(leaderboard.totalGems)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(GemStyle.purple)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityLabel("Gem bank \(leaderboard.totalGems)")

                ResumeButton(
                    price: session.resumePrice,
                    isEnabled: session.canContinueFromDeath
                ) {
                    Haptics.ui()
                    session.requestContinueFromDeath()
                }

                MenuButton(title: "Play Again", style: .secondaryStrong) {
                    Haptics.ui()
                    session.requestStart()
                }
                MenuButton(title: "Leaderboard", style: .secondaryStrong) {
                    Haptics.ui()
                    menuScreen = .leaderboard
                    session.requestMenu()
                }
                MenuButton(title: "Main Menu", style: .secondaryStrong) {
                    Haptics.ui()
                    menuScreen = .root
                    session.requestMenu()
                }
            }
        }
    }

    // MARK: - Shared chrome

    private var menuScrim: some View {
        ZStack {
            (session.state == .title ? theme.scrimTitle : theme.scrimModal)
            if session.state == .paused || session.state == .dead {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, theme.materialScheme)
                    .opacity(0.55)
            }
        }
    }

    private func menuTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 28, weight: .semibold, design: .monospaced))
            .tracking(3)
            .textCase(.uppercase)
            .foregroundStyle(theme.primaryText)
    }

    private var pausePanelBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(theme.panelFill)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(theme.panelStroke, lineWidth: 1)
            }
            .shadow(color: theme.panelShadow, radius: 24, y: 10)
    }

    private var gameOverPanelBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(theme.gameOverPanelFill)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(red: 0.75, green: 0.22, blue: 0.22).opacity(0.85), lineWidth: 1.5)
            }
            .shadow(color: theme.panelShadow, radius: 28, y: 12)
    }

    private var dangerGradient: some View {
        VStack {
            LinearGradient(
                colors: [
                    Color(red: 0.7, green: 0.16, blue: 0.16).opacity(session.dangerHot ? 0.35 : 0),
                    .clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 48)
            .animation(.easeInOut(duration: 0.2), value: session.dangerHot)
            Spacer()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Menu controls

enum MenuButtonStyle {
    case primary
    case secondary
    case secondaryStrong
}

private struct ResumeButton: View {
    @Environment(\.appTheme) private var theme

    let price: RingEconomy.ResumePrice
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text("Resume")
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .tracking(2)
                    .textCase(.uppercase)

                if price.usesRings {
                    RingStyle.Icon(size: 14)
                } else {
                    GemStyle.Icon(size: 16)
                }

                Text("\(price.cost)")
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .tracking(1)
                    .monospacedDigit()
            }
            .foregroundStyle(theme.secondaryButtonText)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(theme.secondaryStrongFill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(
                        theme.secondaryStrongStroke,
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                    )
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.38)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel("Resume for \(price.cost) \(price.usesRings ? "rings" : "gems")")
    }
}

struct MenuButton: View {
    @Environment(\.appTheme) private var theme

    let title: String
    /// SF Symbol on the left edge.
    var icon: String?
    var style: MenuButtonStyle = .secondary
    var isEnabled: Bool = true
    /// Red count on the right edge; hidden at zero.
    var badge: Int = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .tracking(2)
                .textCase(.uppercase)
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(fill)
                }
                .overlay {
                    if showsStroke {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(strokeColor, lineWidth: style == .secondaryStrong ? 1.5 : 1)
                    }
                }
                .overlay(alignment: .leading) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(foreground)
                            .frame(width: 26)
                            .padding(.leading, 16)
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .trailing) {
                    NotificationBadge(count: badge)
                        .padding(.trailing, 14)
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.38)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .contentShape(Rectangle())
    }

    private var foreground: Color {
        switch style {
        case .primary: return theme.primaryButtonText
        case .secondary, .secondaryStrong: return theme.secondaryButtonText
        }
    }

    private var fill: Color {
        switch style {
        case .primary: return theme.primaryButtonFill
        case .secondary: return Color.clear
        case .secondaryStrong: return theme.secondaryStrongFill
        }
    }

    private var showsStroke: Bool {
        style == .secondary || style == .secondaryStrong
    }

    private var strokeColor: Color {
        style == .secondaryStrong ? theme.secondaryStrongStroke : theme.secondaryStroke
    }
}

private struct SettingsToggleRow: View {
    @Environment(\.appTheme) private var theme

    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
            Haptics.ui()
        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .tracking(1.5)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.controlLabel)
                Spacer()
                Toggle("", isOn: $isOn)
                    .labelsHidden()
                    .tint(theme.controlTint)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SettingsAppearanceRow: View {
    @Environment(\.appTheme) private var theme
    @Binding var selection: AppearanceMode

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appearance")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .tracking(1.5)
                .textCase(.uppercase)
                .foregroundStyle(theme.controlLabel)

            HStack(spacing: 6) {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        guard selection != mode else { return }
                        selection = mode
                        Haptics.ui()
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .tracking(1)
                            .textCase(.uppercase)
                            .foregroundStyle(
                                selection == mode
                                    ? theme.appearanceSelectedText
                                    : theme.appearanceIdleText
                            )
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(
                                        selection == mode
                                            ? theme.appearanceSelectedFill
                                            : theme.appearanceIdleFill
                                    )
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(
                                        selection == mode ? Color.clear : theme.appearanceIdleStroke,
                                        lineWidth: 1
                                    )
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }
}

private struct MagnetTimerBadge: View {
    let remaining: TimeInterval
    let duration: TimeInterval

    private var progress: CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(max(0, min(1, remaining / duration)))
    }

    private var ringColor: Color { Color(red: 0.90, green: 0.18, blue: 0.20) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.22), lineWidth: 3)
                .frame(width: 36, height: 36)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                )
                .frame(width: 36, height: 36)
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.05), value: remaining)

            MagnetStyle.Icon(size: 18)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Magnet \(Int(ceil(remaining))) seconds")
    }
}

private struct DoubleSpeedButton: View {
    let mode: DoubleSpeedMode
    let onSingleTap: () -> Void
    let onAuto: () -> Void

    private var green: Color { Color(red: 0.18, green: 0.82, blue: 0.38) }
    private var autoAccent: Color { Color(red: 0.20, green: 0.92, blue: 0.72) }
    private var idle: Color { Color(red: 0.55, green: 0.58, blue: 0.62) }

    private var isArmed: Bool { mode != .off }
    private var isAuto: Bool { mode == .auto }

    var body: some View {
        ZStack {
            Circle()
                .fill(fillColor)
                .frame(width: 34, height: 34)

            Circle()
                .stroke(ringColor, lineWidth: isArmed ? 3.2 : 2)
                .frame(width: 34, height: 34)

            if isAuto {
                Circle()
                    .stroke(autoAccent.opacity(0.85), style: StrokeStyle(lineWidth: 1.6, dash: [3, 2.5]))
                    .frame(width: 42, height: 42)
            }

            Text("2×")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(labelColor)
        }
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .onTapGesture(count: 2) { onAuto() }
        .onTapGesture(count: 1) { onSingleTap() }
        .onLongPressGesture(minimumDuration: 0.45) { onAuto() }
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint("Single tap for manual 2x in the lower 75%. Double tap or long press for auto re-enable.")
        .animation(.easeOut(duration: 0.15), value: mode)
    }

    private var fillColor: Color {
        switch mode {
        case .off: return Color.black.opacity(0.28)
        case .manual: return green.opacity(0.18)
        case .auto: return autoAccent.opacity(0.20)
        }
    }

    private var ringColor: Color {
        switch mode {
        case .off: return idle.opacity(0.55)
        case .manual: return green
        case .auto: return autoAccent
        }
    }

    private var labelColor: Color {
        switch mode {
        case .off: return Color.white.opacity(0.85)
        case .manual: return green
        case .auto: return autoAccent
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

private struct SlowdownTimerBadge: View {
    let remaining: TimeInterval
    let duration: TimeInterval

    private var progress: CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(max(0, min(1, remaining / duration)))
    }

    private var ringColor: Color { Color(red: 0.15, green: 0.72, blue: 0.78) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.22), lineWidth: 3)
                .frame(width: 36, height: 36)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                )
                .frame(width: 36, height: 36)
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.05), value: remaining)

            SlowdownStyle.Icon(size: 18)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Slowdown \(Int(ceil(remaining))) seconds")
    }
}

private struct BlastPipButton: View {
    let charge: Int
    let capacity: Int
    let isLight: Bool
    let action: () -> Void

    @State private var blinkBright = true

    private var progress: CGFloat {
        guard capacity > 0 else { return 0 }
        return min(1, CGFloat(charge) / CGFloat(capacity))
    }

    private var ready: Bool { charge >= capacity }

    private var gold: Color { Color(red: 1.0, green: 0.84, blue: 0.18) }

    var body: some View {
        Button {
            guard ready else { return }
            action()
        } label: {
            ZStack {
                Circle()
                    .stroke(isLight ? Color.black.opacity(0.12) : Color.white.opacity(0.18), lineWidth: 3)
                    .frame(width: 34, height: 34)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        gold,
                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                    )
                    .frame(width: 34, height: 34)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.2), value: charge)

                if ready {
                    Image(systemName: "burst.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(gold)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .opacity(ready ? (blinkBright ? 1 : 0.22) : 0.92)
            .scaleEffect(ready ? 1.06 : 1)
            .animation(
                ready
                    ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true)
                    : .spring(response: 0.3, dampingFraction: 0.7),
                value: ready ? blinkBright : ready
            )
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityLabel(ready ? "Burst ready" : "Burst charge \(charge) of \(capacity)")
        .onChange(of: ready) { _, isReady in
            if isReady {
                blinkBright = false
                withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) {
                    blinkBright = true
                }
            } else {
                blinkBright = true
            }
        }
        .onAppear {
            guard ready else { return }
            blinkBright = false
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) {
                blinkBright = true
            }
        }
    }
}
