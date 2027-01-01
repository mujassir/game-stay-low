import StoreKit
import SwiftUI
import UIKit

private enum MenuScreen: Equatable {
    case root
    case settings
    case leaderboard
    case challenges
    case forge
    case shop
    case inventory
    case playground
    case friends
    case nearby
    case map
    case arcade
    case ladder
    case notifications
}

/// Builds its content in its own update, and keeps the content's type out of the parent's.
/// The overlay holds every page and panel: as one type it needed more than the iPhone's 1 MB
/// main stack and crashed at launch (the simulator has 8 MB, so it didn't show there). Put new
/// pages and panels in one of these.
private struct Deferred: View {
    private let content: () -> AnyView

    init<Content: View>(@ViewBuilder _ content: @escaping () -> Content) {
        self.content = { AnyView(content()) }
    }

    var body: some View { content() }
}

struct GameOverlayView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var challenges = ChallengeStore.shared
    @ObservedObject private var shop = ShopStore.shared
    @ObservedObject var nearby = NearbyMatch.shared
    @ObservedObject private var profile = PlayerProfile.shared
    @ObservedObject private var accountLinks = AccountLinks.shared
    @ObservedObject private var players = PhonePlayers.shared
    @ObservedObject private var notifications = GameNotifications.shared
    @ObservedObject private var notices = Notices.shared
    @ObservedObject private var mapStore = MapProgressStore.shared
    @StateObject private var updateChecker = UpdateChecker()
    /// The play screen's and the level map's look.
    @Environment(\.appTheme) private var playTheme
    @ObservedObject private var systemLook = SystemLook.shared
    /// Home and the menus are by day or by night: the player's Theme, in Settings.
    private var menuTime: HomeTime { settings.menuTheme.time(systemIsDark: systemLook.isDark) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL

    /// How far the Game Over reveal has got.
    private enum GameOverStage: Int {
        case hidden, panel, results, buttons
    }

    @State private var gameOverStage: GameOverStage = .hidden
    /// Matches: the winner's celebration, shown before the results panel.
    @State private var celebratingWin = false
    @State private var menuScreen: MenuScreen = .root
    @ObservedObject private var ladders = ProgressStore.shared
    /// A new kind of bar, or the day's free ability, noted at the top of a run for a moment.
    @State private var skillNote: RunSkillNote.Kind?
    /// The player's own bar on Home: makes a profile, or edits it.
    @State private var makingProfile = false
    /// The card that greets a player without a profile, the first time on Home.
    @State private var showingWelcome = false
    @State private var gettingBack = false
    @State private var editingPlayer = false
    /// Which part of the ranks opens, and whether Back returns to the player's own page.
    @State private var ladderTab: LadderView.Tab = .rank
    @State private var ladderFromProfile = false
    /// A game invite or friend request that came in a run, shown for a moment at the top.
    @State private var runAlert: RunAlert.Ask?
    @State private var notedAsks: Set<String> = []
    /// Whose invite the player tapped in a notification: asked first, over a paused run too.
    @State private var tappedInvite: String?
    /// That invite was over by then.
    @State private var endedInvite: GameNotifications.Opened?
    /// Where the Forge's Back goes: Inventory, or the Shop when opened from there.
    @State private var forgeReturn: MenuScreen = .inventory
    /// Where Friends' Back goes: Multiplayer, or Settings when opened from there.
    @State private var friendsReturn: MenuScreen = .arcade
    @State private var friendsPage: FriendsView.Page = .friends
    /// Invite or Enter Code tapped on Arcade: Multiplayer does it once open.
    @State private var nearbyOpening: NearbyView.Opening?
    /// Gift shown in the Welcome Back popup; nil hides it.
    @State private var welcomeBackOffer: DailyStreak.Claim?
    /// The Welcome Back popup was closed without choosing: wait until this time to offer it again.
    @State private var dailyGiftDeferredUntil: Date?
    /// Release shown in the What's New panel; nil hides it.
    @State private var whatsNewRelease: WhatsNew.Release?
    /// Playground setup choices; saved when practice starts.
    @State private var playgroundOptions = PlaygroundOptions.load()
    /// The Practice bar whose gem price is being asked about.
    @State private var practiceBarAsk: BarKind?
    @State private var showTutorial = false
    /// What opened the lesson, and so where it leads.
    @State private var lessonOrigin = LessonOrigin.guide
    /// The first launch: covers Home until the lesson is up.
    @State private var openingLesson = false
    /// Welcome bonus shown on this tutorial run; fixed when it opens so the badge
    /// doesn't vanish mid-fade after the rings are granted.
    @State private var tutorialBonus: Int?
    /// The How to Play page that is open, or that a lesson goes back to.
    @State private var tutorialPage = TutorialView.Page.chapters
    /// The run paused because the player dragged on Two thumbs: Pause shows the Controls choice.
    @State private var suggestingControls = false
    /// The level just passed, for the map's pass animation.
    @State private var mapCelebration: LevelResult?
    /// The map opens the next level's card after the animation (the result screen's Next).
    @State private var mapOpensNext = false
    /// A level needed a heart and none were left: the map shows the Out of hearts sheet.
    @State private var showOutOfHearts = false

    private enum LessonOrigin {
        /// Back to the How to Play page it started from.
        case guide
        /// A new player: on to the map, or to the Arcade they asked for.
        case newPlayer(Mode)
        /// Practice on what ended the last runs.
        case gameOver

        enum Mode { case map, arcade }

        var isNewPlayer: Bool { if case .newPlayer = self { true } else { false } }
    }

    /// Told to those whose invites wait here (#98), and again when it changes.
    private struct OwnReport: Equatable {
        let status: PlayerProfile.OwnStatus
        let invites: [String]
    }

    private var ownReport: OwnReport? {
        guard !profile.gameInvites.isEmpty else { return nil }
        let status: PlayerProfile.OwnStatus = session.isInRun || nearby.phase == .playing ? .playing : nearby.canBeInvited ? .free : .team
        return OwnReport(status: status, invites: profile.gameInvites.map { "\($0.id) \($0.code)" })
    }

    /// Told to friends and recent players, and again when it changes or the profile is another.
    private struct TeamReport: Equatable {
        let player: String
        let team: PlayerProfile.TeamState?
    }

    private var teamReport: TeamReport? {
        guard !profile.needsProfile, let me = profile.me else { return nil }
        return TeamReport(player: me.id, team: nearby.teamState)
    }

    /// The yes to our own ask: we join without a question.
    private var acceptedInvite: PlayerProfile.GameInvite? {
        guard session.state == .title, !showTutorial, nearby.canBeInvited, let asking = profile.asking else { return nil }
        return profile.gameInvites.first { $0.id == asking.id }
    }

    /// Someone who wants to join our team, while there is a place. After a match, not during it.
    private var joinAsk: PlayerProfile.JoinAsk? {
        profile.joinAsks.first { nearby.hasPlace(for: $0.id) }
    }

    /// Yes: a place is kept for them, and their phone takes our invite by itself.
    private func letIn(_ ask: PlayerProfile.JoinAsk) {
        Task {
            guard await profile.answer(ask, yes: true) else { return }
            if nearby.hasPlace(for: ask.id) {
                nearby.matchmaker.invite([ask.invitee])
            } else {
                // Started or filled meanwhile.
                _ = await profile.answer(ask, yes: false)
            }
        }
    }

    private var invitePlace: PlayerProfile.InvitePlace {
        if session.isInRun { return .run }
        // Also between matches, with the team still together.
        if nearby.phase != .idle { return .multiplayer }
        guard session.state == .title else { return .menus }
        return [.arcade, .nearby, .friends].contains(menuScreen) ? .multiplayer : .menus
    }

    var body: some View {
        ZStack {
            dangerGradient

            if showsThumbStrip {
                thumbStrip
            }

            if session.state == .play {
                MovePadView(
                    enabled: true,
                    style: settings.controlStyle,
                    onMove: { left, right in
                        session.setMove(left: left, right: right)
                    },
                    onSlideBegin: {
                        session.beginSlide()
                    },
                    onSlide: { dx in
                        session.slide(by: dx)
                    },
                    onRelease: {
                        // One thumb: a quick flick ends before the ball catches up, so it
                        // finishes the move. Two thumbs: letting go stops the ball.
                        if settings.controlStyle == .tapSides {
                            session.clearMove()
                        }
                    },
                    onDragNoticed: {
                        suggestControls()
                    }
                )
                .ignoresSafeArea()
            }

            VStack {
                if session.state != .title {
                    HStack(alignment: .top) {
                        // Reserve space for pause + rings on the left during play.
                        // On a map level the bar takes everything beside the pause key.
                        let isLevel = session.mapLevel != nil && session.isInRun
                        Color.clear.frame(width: isLevel ? 42 : session.state == .play ? 110 : 44, height: 44)
                        if !isLevel { Spacer(minLength: 0) }
                        levelHeader
                        if !isLevel { Spacer(minLength: 0) }
                        // A lesson shows its own.
                        if session.lesson == nil, !isLevel {
                            scoreHeader
                                // Long scores keep their width; the level shrinks first.
                                .layoutPriority(1)
                        }
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .modifier(HUDScale(scale: session.hudScale))
            .allowsHitTesting(false)

            if session.state == .play {
                Group {
                    if let lesson = session.lesson {
                        // Only once there is something to burst.
                        if lesson.step == .burst || lesson.step == .freePlay, lesson.phase == .doing { doubleSpeedControl }
                    } else {
                        pauseAndBlastControls
                        // Map levels: no Burst and no 2×.
                        if session.mapLevel == nil {
                            doubleSpeedControl
                        }
                    }
                }
                .modifier(HUDScale(scale: session.hudScale))
            } else if session.isInRun, session.mapLevel == nil {
                // Keep ring count visible while paused / countdown.
                bankHeader
                    .padding(.top, 18)
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .modifier(HUDScale(scale: session.hudScale))
                    .allowsHitTesting(false)
            }

            if let mode = session.matchMode,
               session.state == .play || session.state == .countdown || (session.state == .dead && watchingMatch) {
                VStack(spacing: 10) {
                    MatchHUD(match: nearby, mode: mode, elapsed: session.elapsed, myProgress: session.matchProgress, myScore: session.score)
                    if let attack = session.incomingAttack {
                        AttackWarning(attack: attack)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if let time = session.lowGroundTime {
                        LowGroundWarning(secondsLeft: MatchRules.lowGroundLimit - time)
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: session.incomingAttack)
                .padding(.top, 58)
                .frame(maxHeight: .infinity, alignment: .top)
                .modifier(HUDScale(scale: session.hudScale))
                .allowsHitTesting(false)

                if mode.isTeam {
                    // Tag Team: a small heart under the score, filling as the partner collects rings.
                    RescueBanner(match: nearby)
                        .padding(.top, 112)
                        .padding(.trailing, 16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .modifier(HUDScale(scale: session.hudScale))
                        .allowsHitTesting(false)
                }
            }

            if session.state == .play, let lesson = session.lesson {
                LessonOverlay(
                    lesson: lesson,
                    bonus: tutorialBonus,
                    finishTitle: lessonFinishTitle,
                    onSkip: { leaveLesson(skipped: true) },
                    onFinish: {
                        HowToPlayStore.shared.markDone(lesson.steps)
                        leaveLesson()
                    },
                    other: lessonOtherKey(lesson)
                )
                .transition(.opacity)
            }

            if session.state == .countdown {
                countdownOverlay
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if showsMenuChrome {
                menuScrim
                    .environment(\.appTheme, theme)
                    .opacity(session.state == .dead && (!gameOverShows(.panel) || watchingMatch) ? 0 : 1)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                if isHome {
                    // The whole screen, at its own scale.
                    Deferred { home }
                }

                Group {
                    switch session.state {
                    case .title:
                        // iPad: every menu page, buttons included, drawn larger.
                        Deferred { mainMenu }
                            .padding(.horizontal, menuScreen == .map ? 0 : 16)
                            .modifier(MenuScale(scale: session.menuScale))
                    case .paused:
                        Group {
                            if suggestingControls {
                                Deferred { controlsSuggestion }
                            } else {
                                Deferred { pauseMenu }
                            }
                        }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 28)
                            .frame(maxWidth: .infinity)
                            .background { pausePanelBackground }
                            .modifier(MenuScale(scale: session.menuScale))
                    case .dead where session.matchMode != nil && nearby.lobbyOpen:
                        // The team over the match, which goes on underneath: Arcade's card, or
                        // Play Nearby's page.
                        Group {
                            if nearby.isOnlineGame {
                                // As wide as on the menus.
                                Deferred { arcadeMenu }.padding(.horizontal, 4)
                            } else {
                                NearbyView(match: nearby) { menuScreen = .root }
                            }
                        }
                        .modifier(MenuScale(scale: session.menuScale))
                        // Put out of the team, that page stays.
                        .onAppear { menuScreen = nearby.isOnlineGame ? .arcade : .nearby }
                    case .dead where session.matchMode != nil:
                        if nearby.myRescue != nil {
                            // Tag Team: down, waiting for the partner (the banner up top says how it goes).
                            EmptyView()
                        } else if nearby.watching {
                            WatchingBar(match: nearby)
                                .modifier(MenuScale(scale: session.menuScale))
                                .frame(maxHeight: .infinity, alignment: .bottom)
                                .padding(.bottom, 24)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            MatchPanel(
                                match: nearby,
                                mode: session.matchMode ?? .survive,
                                myScore: session.finalScore,
                                myElapsed: session.elapsed
                            ) {
                                nearby.exitToHome()
                                menuScreen = .root
                            }
                            .modifier(MenuScale(scale: session.menuScale))
                            // After the ball falls, like Game Over; a winner celebrates first.
                            .opacity(gameOverShows(.panel) && !celebratingWin ? 1 : 0)
                            .scaleEffect(celebratingWin ? 0.9 : 1)
                            .allowsHitTesting(gameOverShows(.panel) && !celebratingWin)
                        }
                    case .cleared:
                        if let result = session.levelResult {
                            LevelCompletePanel(result: result, onNext: {
                                Haptics.ui()
                                openMap(celebrating: result, opensNext: true)
                            }, onReplay: {
                                Haptics.ui()
                                startLevel(result.level)
                            }, onMap: {
                                Haptics.ui()
                                openMap(celebrating: result, opensNext: false)
                            })
                            .padding(.horizontal, 22)
                            .padding(.vertical, 26)
                            .frame(maxWidth: .infinity)
                            .background { pausePanelBackground }
                            .modifier(MenuScale(scale: session.menuScale))
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                    case .dead where session.mapLevel != nil:
                        Deferred { levelDeathPanel }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 28)
                            .frame(maxWidth: .infinity)
                            .background { gameOverPanelBackground }
                            .modifier(MenuScale(scale: session.menuScale))
                            .opacity(gameOverShows(.panel) ? 1 : 0)
                            .offset(y: gameOverShows(.panel) ? 0 : 80)
                            .allowsHitTesting(gameOverShows(.panel))
                    case .dead where session.isPlayground:
                        Deferred { playgroundDeathPanel }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 28)
                            .frame(maxWidth: .infinity)
                            .background { pausePanelBackground }
                            .modifier(MenuScale(scale: session.menuScale))
                            // After the ball falls, like Game Over.
                            .opacity(gameOverShows(.panel) ? 1 : 0)
                            .allowsHitTesting(gameOverShows(.panel))
                    case .dead:
                        // A little above the middle, or centered on short screens.
                        ViewThatFits(in: .vertical) {
                            Deferred { gameOverPanel }.padding(.bottom, 80)
                            Deferred { gameOverPanel }
                            // Short phones with every card showing: it scrolls.
                            ScrollView {
                                Deferred { gameOverPanel }
                            }
                            .scrollIndicators(.hidden)
                        }
                        // iPad: the panel and its buttons drawn larger.
                        .modifier(MenuScale(scale: session.menuScale))
                    default:
                        EmptyView()
                    }
                }
                // Menus are drawn larger on iPad, so they get more room.
                .frame(maxWidth: menuMaxWidth)

                .padding(.horizontal, session.state == .title ? 0 : 24)
                .contentShape(Rectangle())
                .environment(\.appTheme, theme)
                // Empty on Home, which is underneath.
                .allowsHitTesting(!isHome)
            }

            if session.state == .dead, isNewBest, gameOverShows(.results), !reduceMotion {
                ConfettiBurst(colors: [game.accent, game.gold, game.sky, game.gem, game.flame])
                    .ignoresSafeArea()
                    .transition(.identity)
                    .zIndex(30)
            }

            if celebratingWin {
                let mode = session.matchMode ?? .survive
                WinCelebration(reason: MatchVerdict(mode: mode, players: nearby.runs(mode: mode)).title)
                    .environment(\.appTheme, theme)
                    .transition(.opacity)
                    .zIndex(30)
            }

            if let welcomeBackOffer {
                Deferred { welcomeBackOverlay(offer: welcomeBackOffer) }
                    .environment(\.appTheme, theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(40)
            }

            if let whatsNewRelease {
                Deferred { whatsNewOverlay(release: whatsNewRelease) }
                    .environment(\.appTheme, theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(45)
            }

            if showingWelcome, isHome {
                Deferred { welcomeOverlay }
                    .environment(\.appTheme, theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(42)
            }

            if openingLesson {
                GameBackdrop()
                    .ignoresSafeArea()
                    .environment(\.appTheme, theme)
                    .transition(.opacity)
                    .zIndex(44)
            }

            if showTutorial {
                TutorialView(
                    page: $tutorialPage,
                    onLearn: { steps in
                        lessonOrigin = .guide
                        tutorialBonus = nil
                        session.requestLesson(steps)
                        withAnimation(.easeOut(duration: 0.2)) { showTutorial = false }
                    },
                    onOpen: { place in
                        closeTutorial()
                        switch place {
                        case .map: menuScreen = .map
                        case .friends: menuScreen = .arcade
                        case .forge:
                            forgeReturn = .root
                            menuScreen = .forge
                        }
                    },
                    onClose: { closeTutorial() }
                )
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .environment(\.appTheme, theme)
                    .modifier(MenuScale(scale: session.menuScale))
                    .transition(.opacity)
                    .zIndex(50)
            }

            // A game invite or friend request. Between games it waits in the middle of the screen.
            if asksInCentre, let prompt = askPrompt {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .transition(.opacity)
                    .accessibilityHidden(true)
                    .zIndex(59)
                prompt
                    .environment(\.appTheme, theme)
                    .frame(maxWidth: 360)
                    .padding(.horizontal, 28)
                    .modifier(MenuScale(scale: session.menuScale))
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .zIndex(60)
            } else if !asksInCentre, let runAlert {
                // In a run only a note, which touches go through; the question comes after.
                RunAlert(ask: runAlert)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .modifier(HUDScale(scale: session.hudScale))
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(60)
            }
            if session.state == .play, let skillNote {
                RunSkillNote(kind: skillNote)
                    // Under the row of lives.
                    .padding(.top, session.lives > 0 ? 32 : 0)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .modifier(HUDScale(scale: session.hudScale))
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(58)
            }
            if session.state == .title || session.state == .dead, session.matchMode == nil, let rank = ladders.pendingSeasonRank {
                Color.black.opacity(0.5).ignoresSafeArea().zIndex(62)
                NewSeasonRankPopup(rank: rank) { ladders.pendingSeasonRank = nil }
                    .environment(\.appTheme, .menu(menuTime))
                    .padding(.horizontal, 28)
                    .modifier(MenuScale(scale: session.menuScale))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .zIndex(63)
            } else if session.state == .title || session.state == .dead, session.matchMode == nil, let rank = ladders.pendingTitle {
                Color.black.opacity(0.5).ignoresSafeArea().zIndex(62)
                NewTitlePopup(rank: rank) { ladders.pendingTitle = nil }
                    .environment(\.appTheme, .menu(menuTime))
                    .padding(.horizontal, 28)
                    .modifier(MenuScale(scale: session.menuScale))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .zIndex(63)
            } else if session.state == .title, let medal = ladders.pendingRecap {
                Color.black.opacity(0.5).ignoresSafeArea().zIndex(62)
                SeasonRecapPopup(medal: medal, newRank: ladders.season.rank, career: ladders.rank) { ladders.pendingRecap = nil }
                    .environment(\.appTheme, .menu(menuTime))
                    .padding(.horizontal, 28)
                    .modifier(MenuScale(scale: session.menuScale))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .zIndex(63)
            }
            if let text = profile.askNote {
                // Touches go through it.
                TopAlert(text: text)
                    .environment(\.appTheme, showsMenuChrome ? theme : playTheme)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(61)
            }
        }
        .animation(.easeOut(duration: 0.3), value: profile.askNote)
        .task(id: profile.askNote) {
            guard let text = profile.askNote else { return }
            UIAccessibility.post(notification: .announcement, argument: text)
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { profile.askNote = nil }
        }
        .animation(.easeOut(duration: 0.25), value: runAlert)
        .animation(.easeOut(duration: 0.25), value: skillNote)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: ladders.pendingSeasonRank)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: ladders.pendingTitle)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: ladders.pendingRecap)
        .onChange(of: session.newBar) { _, bar in
            guard let bar else { return }
            skillNote = .bar(bar)
            session.newBar = nil
        }
        .onChange(of: session.state) { old, state in
            // A run starts with the day's free ability: say so once.
            if state == .play, old != .paused, old != .countdown, session.matchMode == nil, session.mapLevel == nil,
               !session.isPlayground, let taste = session.scene?.currentTaste {
                skillNote = .taste(taste)
            }
        }
        .task(id: skillNote) {
            guard skillNote != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { skillNote = nil }
        }
        .animation(.easeOut(duration: 0.25), value: asksInCentre)
        .onChange(of: asks, initial: true) { _, _ in noteAsks() }
        .onChange(of: asksInCentre) { _, _ in noteAsks() }
        .task(id: runAlert) {
            guard runAlert != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { runAlert = nil }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: nearby.pendingInvite)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: nearby.nudge)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: profile.gameInvites)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: profile.newRequests)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: joinAsk)
        .task(id: teamReport) {
            if let teamReport { await profile.report(team: teamReport.team) }
        }
        .onChange(of: acceptedInvite) { _, invite in
            guard let invite else { return }
            goToTeamPage(.arcade)
            nearby.join(invite)
        }
        .onChange(of: nearby.canBeInvited) { _, isFree in
            // In another game now.
            if !isFree { profile.stopAsking() }
        }
        // Friends' games and friend requests, in a run too: told on the live line, and looked for.
        // Looking also shows us online to friends. iOS stops both in the background.
        .task { await profile.keepInviteLine() }
        .task(id: notifications.opened) { await openNotification() }
        .task(id: ownReport) {
            if let ownReport { await profile.report(ownReport.status) }
        }
        .onChange(of: invitePlace, initial: true) { _, place in
            if place == .multiplayer { profile.wake() }
        }
        // The line came or went: look at once, for what was missed. With it the place doesn't matter.
        .task(id: profile.invitesLive ? nil : invitePlace) {
            while !Task.isCancelled {
                let answered = await profile.lookForInvites()
                try? await Task.sleep(for: PlayerProfile.inviteWait(invitePlace, answered: answered, slow: profile.invitesSlow, live: profile.invitesLive))
            }
        }
        .onChange(of: session.state, initial: true) { _, state in
            // On the menus, hosts nearby can see this phone and Ask to Join.
            nearby.setPresence(state == .title)
        }
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { applyLayout(geo) }
                    .onChange(of: Self.screenSize(geo)) { _, _ in applyLayout(geo) }
                    .onChange(of: Self.safeBottom(geo)) { _, _ in applyLayout(geo) }
            }
        }
        .onAppear {
            ShopStore.shared.grantDoubleSpeedToExistingPlayers()
            if !settings.hasSeenTutorial || LessonStep.demo != nil, session.state == .title {
                // First launch opens on the lesson; finishing or skipping it starts the first level.
                // A new install has nothing new to show.
                if !isExistingPlayer {
                    WhatsNewStore.shared.markSeen(WhatsNew.appVersion)
                }
                startFirstLesson(then: .map)
            } else {
                presentWhatsNewIfNeeded()
                presentWelcomeBackIfNeeded()
            }
        }
        .task(id: session.state) {
            await revealGameOver()
        }
        .task(id: nearby.outcome) {
            await celebrateWinIfNeeded()
        }
        // An invite link: straight to Multiplayer, with a Join card (after a run ends).
        .onChange(of: nearby.linkOpened, initial: true) { _, _ in openLinkedGameIfReady() }
        .onChange(of: nearby.listRequested) { _, _ in
            // The captain left: Lobby lands on the Multiplayer list.
            showTutorial = false
            menuScreen = nearby.leftOnline ? .arcade : .nearby
            if !nearby.leftOnline { nearby.startDiscovery() }
        }
        .onChange(of: nearby.phase) { _, phase in
            if phase == .playing {
                // The team's game starts whatever was on screen.
                showTutorial = false
                whatsNewRelease = nil
                welcomeBackOffer = nil
                suggestingControls = false
            }
            // In an online game by code or link: its card is on Arcade.
            if menuScreen == .nearby, session.state == .title, nearby.isOnlineGame, phase == .hostLobby || phase == .guestLobby {
                menuScreen = .arcade
            }
        }
        .onChange(of: session.state) { _, _ in openLinkedGameIfReady() }
        .task(id: homeIsQuiet) {
            await askForReviewIfNeeded()
        }
        .task(id: mayWelcome) {
            // Home first, then the card.
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled, mayWelcome else { return }
            withAnimation(.easeOut(duration: 0.22)) { showingWelcome = true }
        }
        .onChange(of: menuScreen) { oldScreen, newScreen in
            if oldScreen == .forge, newScreen == .root {
                presentWelcomeBackIfNeeded()
            }
        }
        .onChange(of: session.state) { oldState, newState in
            if oldState == .dead, !session.isPlayground {
                ReviewPrompt.shared.noteRunEnded()
            }
            ThumbDetector.shared.reset()
            if newState != .paused {
                suggestingControls = false
            }
            if newState != .play {
                session.clearMove()
            }
            if newState == .title {
                challenges.refresh()
                leaderboard.refreshForge()
                presentWelcomeBackIfNeeded()
            }
            // Keep menuScreen as-is so Game Over → Leaderboard can land on that page.
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            leaderboard.refreshDailyBonusAvailability()
            leaderboard.refreshForge()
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
              dailyGiftDeferredUntil.map({ Date() >= $0 }) ?? true,
              welcomeBackOffer == nil,
              whatsNewRelease == nil,
              !showingWelcome,
              !showTutorial else { return }
        withAnimation(.easeOut(duration: 0.22)) {
            welcomeBackOffer = claim
        }
    }

    /// Keeps a skipped streak choice for the rest of the day: offered again after
    /// a while or on the next launch, and on a new day it becomes a new offer.
    private func deferDailyGiftForToday() {
        dailyGiftDeferredUntil = Date().addingTimeInterval(30 * 60)
        withAnimation(.easeOut(duration: 0.18)) {
            welcomeBackOffer = nil
        }
    }

    /// Home with nothing over it: no What's New, daily gift or tutorial.
    private var homeIsQuiet: Bool {
        isHome && whatsNewRelease == nil && welcomeBackOffer == nil && !showTutorial && !showingWelcome
    }

    /// The welcome card's turn: after the daily gift, a new rank and the questions of others.
    private var mayWelcome: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "ladderDemo") != nil { return false }
        #endif
        return profile.wantsWelcome && homeIsQuiet && !openingLesson && askPrompt == nil
            && !makingProfile && !editingPlayer && !players.isPicking
            && ladders.pendingSeasonRank == nil && ladders.pendingTitle == nil && ladders.pendingRecap == nil
    }

    private var welcomeOverlay: some View {
        ZStack {
            // Taps beside the card do nothing.
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)
            WelcomeCard(onGetBack: { gettingBack = true }, onClose: closeWelcome)
                .modifier(MenuScale(scale: session.menuScale))
                .padding(.horizontal, 24)
        }
        .sheet(isPresented: $gettingBack) {
            GetBackView(onDone: closeWelcome).environment(\.appTheme, theme)
        }
    }

    private func closeWelcome() {
        profile.skipWelcome()
        withAnimation(.easeOut(duration: 0.18)) { showingWelcome = false }
        presentWelcomeBackIfNeeded()
    }

    /// Asks for an App Store rating after a happy moment, once Home has been quiet for a
    /// moment. Never during a run, on Game Over or over another panel.
    private func askForReviewIfNeeded() async {
        guard homeIsQuiet, ReviewPrompt.shared.shouldAsk else { return }
        try? await Task.sleep(for: .seconds(1.2))
        guard !Task.isCancelled, homeIsQuiet, ReviewPrompt.shared.shouldAsk else { return }
        ReviewPrompt.shared.markAsked()
        requestReview()
    }

    /// The install already has progress, so it was updated rather than newly installed.
    private var isExistingPlayer: Bool {
        settings.hasSeenTutorial || leaderboard.totalRings > 0 || !leaderboard.entries.isEmpty
    }

    /// Once per update, on Home only: the newest release's What's New.
    private func presentWhatsNewIfNeeded() {
        guard session.state == .title, whatsNewRelease == nil, !showTutorial else { return }
        let lastSeen = WhatsNewStore.shared.lastSeen
        let release = WhatsNew.releaseToShow(
            appVersion: WhatsNew.appVersion,
            lastSeen: lastSeen,
            isExistingPlayer: isExistingPlayer
        )
        guard let release else {
            // Nothing to show: record this version so the next update compares against it.
            WhatsNewStore.shared.markSeen(WhatsNew.appVersion)
            return
        }
        withAnimation(.easeOut(duration: 0.22)) {
            whatsNewRelease = release
        }
    }

    /// From Settings: this build's What's New, any time.
    private func showWhatsNew() {
        guard let release = WhatsNew.release(for: WhatsNew.appVersion) else { return }
        withAnimation(.easeOut(duration: 0.22)) {
            whatsNewRelease = release
        }
    }

    private func whatsNewOverlay(release: WhatsNew.Release) -> some View {
        ZStack {
            // Taps on the dimmed area do nothing: Continue is the only way out.
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .allowsHitTesting(true)

            WhatsNewView(release: release) {
                WhatsNewStore.shared.markSeen(WhatsNew.appVersion)
                withAnimation(.easeOut(duration: 0.18)) {
                    whatsNewRelease = nil
                }
                presentWelcomeBackIfNeeded()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 26)
            .frame(maxWidth: 380)
            .background { pausePanelBackground }
            .modifier(MenuScale(scale: session.menuScale))
            .padding(.horizontal, 24)
            .padding(.vertical, 40)
        }
    }

    /// Opens How to Play on its chapters.
    private func presentTutorial() {
        tutorialPage = .chapters
        withAnimation(.easeOut(duration: 0.2)) {
            showTutorial = true
        }
    }

    private func closeTutorial() {
        settings.hasSeenTutorial = true
        withAnimation(.easeOut(duration: 0.2)) {
            showTutorial = false
        }
        presentWelcomeBackIfNeeded()
    }

    /// A new player starts on the play screen itself: the lesson, then the game.
    private func startFirstLesson(then mode: LessonOrigin.Mode) {
        lessonOrigin = .newPlayer(mode)
        tutorialBonus = leaderboard.welcomeBonusAvailable ? LocalLeaderboard.welcomeBonusRings : nil
        openingLesson = true
        Task {
            // At launch the playfield isn't on screen yet, and setting it up would end the lesson.
            while session.scene?.view == nil {
                try? await Task.sleep(for: .milliseconds(30))
            }
            // An invite link comes first.
            if session.state == .title, nearby.linkInvite == nil, nearby.ownLinkCode == nil {
                // Simulator checks: `-lessonDemo <goal>` starts at that goal.
                let start = LessonStep.demo.flatMap { LessonProgress.everything.firstIndex(of: $0) } ?? 0
                session.requestLesson(LessonProgress.everything, at: start)
            }
            withAnimation(.easeOut(duration: 0.2)) { openingLesson = false }
        }
    }

    private var lessonFinishTitle: String {
        switch lessonOrigin {
        case .guide: return "Done"
        case .newPlayer(.map): return "Play Level \(mapStore.progress.currentLevel)"
        case .newPlayer(.arcade): return "Play Arcade"
        case .gameOver: return "Play"
        }
    }

    private func lessonOtherKey(_ lesson: LessonProgress) -> (title: String, action: () -> Void)? {
        switch lessonOrigin {
        case .newPlayer: return nil
        case .guide, .gameOver: return ("Practice Again", { session.requestLesson(lesson.steps) })
        }
    }

    /// Done or skipped.
    private func leaveLesson(skipped: Bool = false) {
        settings.hasSeenTutorial = true
        switch lessonOrigin {
        case .guide:
            // Before the menus are back, so nothing else opens over Home.
            showTutorial = true
            session.requestMenu()
        case .newPlayer(let mode):
            if tutorialBonus != nil { leaderboard.claimWelcomeBonus() }
            menuScreen = .root
            switch mode {
            case .map: startLevel(mapStore.progress.currentLevel)
            case .arcade: session.requestStart()
            }
        case .gameOver:
            menuScreen = .root
            if skipped { session.requestMenu() } else { playLast() }
        }
    }

    /// From Game Over: only the goal that went wrong.
    private func practise(_ tip: NewPlayerHelp.Tip) {
        Haptics.ui()
        lessonOrigin = .gameOver
        tutorialBonus = nil
        menuScreen = .root
        session.requestMenu()
        session.requestLesson([tip.step])
    }

    private func welcomeBackOverlay(offer: DailyStreak.Claim) -> some View {
        ZStack {
            GameBackdrop()
                .ignoresSafeArea()

            DailyGiftView(
                offer: offer,
                gems: leaderboard.totalGems,
                onClaim: { keepStreak in
                    let claim = leaderboard.claimDailyBonus(keepStreak: keepStreak)
                    if claim?.day == DailyStreak.length {
                        ReviewPrompt.shared.noteHappyMoment()
                    }
                    return claim
                },
                onOpenForge: {
                    // Back from the Forge, Home offers the choice again.
                    withAnimation(.easeOut(duration: 0.18)) {
                        welcomeBackOffer = nil
                    }
                    forgeReturn = .root
                    menuScreen = .forge
                },
                onClose: {
                    if leaderboard.nextDailyClaim != nil {
                        // Closed without choosing: offer it again later today, not right away.
                        deferDailyGiftForToday()
                    }
                    withAnimation(.easeOut(duration: 0.18)) {
                        welcomeBackOffer = nil
                    }
                }
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 420)
            .modifier(MenuScale(scale: session.menuScale))
        }
    }

    /// Width of the menu column. iPad: the scaled column, and list pages (Settings,
    /// Shop, Inventory and the like) use the full width. iPhone: 420 as before.
    private var menuMaxWidth: CGFloat {
        guard session.menuScale > 1 else { return 420 }
        if session.state == .title { return .infinity }
        return 420 * session.menuScale
    }

    /// Main menu's first page.
    private var isHome: Bool {
        session.state == .title && menuScreen == .root
    }

    private var game: GamePalette { theme.game }

    /// The menus' look. The level map keeps its own; over a run it's always day, like the run.
    private var theme: AppTheme {
        if session.state == .title {
            return menuScreen == .map ? playTheme : .menu(menuTime)
        }
        return showsTeamOverMatch ? .menu(menuTime) : .menuDay
    }

    /// Out of a match, watching the others with the panel tucked away.
    private var watchingMatch: Bool {
        session.matchMode != nil && (nearby.watching || nearby.myRescue != nil)
    }

    private var showsMenuChrome: Bool {
        switch session.state {
        case .title, .paused, .dead, .cleared: return true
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
                    HStack(alignment: .center, spacing: 8) {
                        // No pause in a match: the other phone keeps playing.
                        if session.matchMode == nil {
                            PauseButton {
                                Haptics.ui()
                                session.requestPause()
                            }
                        }
                        // Online match with voice: the mic toggle in its place.
                        if session.matchMode != nil {
                            VoiceMicButton()
                            OthersBallsButton(match: nearby)
                        }

                        // Map levels: on the pause and result panels instead.
                        if session.mapLevel == nil { bankHeader }
                    }

                    // The players' names and numbers are here (MatchHUD).
                    if session.matchMode != nil {
                        Color.clear.frame(width: 1, height: 44)
                    }

                    if session.lives > 0 {
                        LivesRow(lives: session.lives)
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

                    if session.shieldActive {
                        ShieldTimerBadge(remaining: session.shieldRemaining)
                            .padding(.leading, 2)
                            .transition(.scale.combined(with: .opacity))
                    }

                    doublerBadges
                        .padding(.leading, 2)
                }
                .padding(.top, 8)
                .padding(.leading, 8)
                .animation(.easeOut(duration: 0.2), value: session.magnetActive)
                .animation(.easeOut(duration: 0.2), value: session.slowdownActive)
                .animation(.easeOut(duration: 0.2), value: session.shieldActive)
            }
    }

    /// "2× rings 42 min" for each running doubler.
    private var doublerBadges: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Doubler.allCases) { doubler in
                    let left = shop.remaining(doubler, now: context.date)
                    if left > 0 {
                        Text("2× \(doubler == .rings ? "rings" : "gems") · \(TimePass.remainingText(left))")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(playTheme.game.onAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(doubler == .rings ? playTheme.game.gold : playTheme.game.gem))
                            .accessibilityLabel("\(doubler.title), \(TimePass.remainingText(left)) left")
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// The whole screen, safe areas included, as the game canvas sees it.
    private static func screenSize(_ geo: GeometryProxy) -> CGSize {
        let insets = geo.safeAreaInsets
        // Whole points: on some iPads the parts add up to 1376 on one pass and
        // 1375.9999999999998 on the next, and each flip would lay the screen out again.
        return CGSize(
            width: (geo.size.width + insets.leading + insets.trailing).rounded(),
            height: (geo.size.height + insets.top + insets.bottom).rounded()
        )
    }

    /// The bottom safe area to half a point, for the same reason.
    private static func safeBottom(_ geo: GeometryProxy) -> CGFloat {
        (geo.safeAreaInsets.bottom * 2).rounded() / 2
    }

    /// Safe area and iPad scales for the game canvas and the in-run HUD.
    private func applyLayout(_ geo: GeometryProxy) {
        let screen = Self.screenSize(geo)
        let bottom = Self.safeBottom(geo)
        if session.safeAreaBottom != bottom { session.safeAreaBottom = bottom }
        // Set only on a real change: every set redraws the screen, which measures again.
        let hud = GameLayout.hudScale(for: screen)
        let menu = GameLayout.menuScale(for: screen)
        let world = GameLayout.worldScale(for: screen, safeAreaBottom: bottom)
        if session.hudScale != hud { session.hudScale = hud }
        if session.menuScale != menu { session.menuScale = menu }
        if session.worldScale != world { session.worldScale = world }
    }

    /// The run being played has a thumb strip under the playfield.
    private var showsThumbStrip: Bool {
        session.bottomInset > 0 && session.state != .title
    }

    /// Covers the space under the playfield, with a faint track for the thumb.
    private var thumbStrip: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(playTheme.game.canvas)
                Rectangle()
                    .fill(playTheme.divider)
                    .frame(height: 2)
                HStack(spacing: 18) {
                    Image(systemName: "chevron.left")
                    Circle().frame(width: 10, height: 10)
                    Image(systemName: "chevron.right")
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(playTheme.game.softText.opacity(0.35))
                .scaleEffect(session.hudScale)
                .frame(height: session.thumbStripHeightOnScreen)
            }
            .frame(height: session.bottomInset)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var burstButton: some View {
        BurstButton(
            charge: session.blastCharge,
            capacity: session.blastCapacity
        ) {
            session.requestBlast()
        }
        .overlay(alignment: .topTrailing) {
            // Auto Burst saves ready this run, or ∞ with the unlimited pass.
            // Playground and matches never spend them, so they don't show them.
            if session.isPlayground {
                if session.practiceAutoBurst {
                    Text("∞")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(playTheme.game.onAccent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(playTheme.game.gold))
                        .offset(x: 8, y: -4)
                        .allowsHitTesting(false)
                        .accessibilityLabel("Auto Burst on")
                }
            } else if shop.autoBurstArmed, session.matchMode == nil {
                // Matches don't use Auto Burst.
                Text(shop.autoBurstBadge)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(playTheme.game.onAccent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(playTheme.game.gold))
                    .offset(x: 8, y: -4)
                    .allowsHitTesting(false)
                    .accessibilityLabel(shop.autoBurstBadge == "∞" ? "Auto Burst, unlimited" : "Auto Burst, \(shop.autoBurstBadge.dropFirst()) saves")
            }
        }
    }

    private var doubleSpeedButton: some View {
        DoubleSpeedButton(mode: session.doubleSpeedMode) {
            session.requestDoubleSpeedSingleTap()
        } onAuto: {
            session.requestDoubleSpeedAuto()
        }
    }

    /// The player's side in the thumb strip; elsewhere right with Slide, left with Tap sides.
    private var buttonsOnRight: Bool {
        session.bottomInset > 0 ? settings.buttonsOnRight : settings.controlStyle == .slide
    }

    /// 2× in a match, or until it's unlocked in the Shop: an empty space of the same size, so
    /// Burst stays put.
    @ViewBuilder
    private var doubleSpeedSlot: some View {
        if shop.ownsDoubleSpeed, session.matchMode == nil, session.lesson == nil {
            doubleSpeedButton
        } else {
            DoubleSpeedButton(mode: .off, onSingleTap: {}, onAuto: {})
                .hidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Burst and 2×: bottom left (or right) over the playfield, or side by side at one end of the thumb strip.
    private var doubleSpeedControl: some View {
        VStack {
            Spacer(minLength: 0)
            HStack {
                if buttonsOnRight { Spacer(minLength: 0) }
                if session.bottomInset > 0 {
                    HStack(spacing: 12) {
                        burstButton
                        doubleSpeedSlot
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, max(0, (GameSession.thumbStripHeight - BurstButton.size) / 2))
                } else {
                    VStack(spacing: 12) {
                        burstButton
                        doubleSpeedSlot
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 22)
                }
                if !buttonsOnRight { Spacer(minLength: 0) }
            }
        }
        .allowsHitTesting(true)
    }

    /// Map levels: the level and its progress. Arcade's speed level no longer shows.
    @ViewBuilder
    private var levelHeader: some View {
        if let level = session.mapLevel, session.isInRun {
            LevelHUD(
                level: level,
                passed: session.levelBarsPassed,
                goal: session.levelGoal,
                ringShare: session.levelRingShare,
                usedResume: session.levelUsedResume,
                usedBurst: session.levelUsedBurst,
                feats: session.levelFeats
            )
        } else {
            Color.clear.frame(width: 1, height: 44)
        }
    }

    private var ringHeader: some View {
        HStack(spacing: 6) {
            RingStyle.Icon()
            Text("\(session.rings)")
                .font(.gameLabel(15))
                .monospacedDigit()
                .foregroundStyle(playTheme.game.gold)
        }
        .frame(minHeight: 44, alignment: .center)
        .accessibilityLabel("Rings \(session.rings)")
    }

    /// The gem bank; in Playground, gems picked up this practice, from 0.
    private var gemHeader: some View {
        let gems = session.isPlayground ? session.playgroundGems : leaderboard.totalGems
        return HStack(spacing: 5) {
            GemStyle.Icon(size: 14)
            Text("\(gems)")
                .font(.gameLabel(15))
                .monospacedDigit()
                .foregroundStyle(playTheme.game.gem)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gems \(gems)")
    }

    /// Top-left counts: the gem bank (matches have no gems), then this run's rings.
    private var bankHeader: some View {
        HStack(spacing: 10) {
            if session.matchMode == nil { gemHeader }
            ringHeader
        }
    }

    private var scoreHeader: some View {
        Text(session.isInRun ? (session.isPlayground ? "Practice" : session.score.formatted()) : "")
            .font(.gameLabel(session.isPlayground ? 14 : 20))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(playTheme.game.text)
            .padding(.top, 14)
            .padding(.trailing, 4)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .opacity(session.isInRun ? 1 : 0)
            .accessibilityLabel(session.isPlayground ? "Practice" : "Score \(session.score)")
    }

    private var countdownOverlay: some View {
        let secondsLeft = max(1, Int(ceil(session.countdownRemaining)))
        return ZStack {
            playTheme.canvas.opacity(playTheme.isLight ? 0.55 : 0.58)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                Text("\(secondsLeft)")
                    .font(.gameDisplay(140))
                    .monospacedDigit()
                    .foregroundStyle(playTheme.game.accent)
                    .shadow(color: playTheme.game.accentEdge, radius: 0, y: 8)
                    .scaleEffect(1.0)
                    .id(secondsLeft)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 1.35).combined(with: .opacity),
                        removal: .opacity
                    ))

                Text("GET READY")
                    .font(.gameDisplay(18))
                    .foregroundStyle(playTheme.game.text)
            }
            .scaleEffect(session.hudScale)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: secondsLeft)
        }
    }

    // MARK: - Main menu

    @ViewBuilder
    private var mainMenu: some View {
        switch menuScreen {
        case .root:
            // Drawn on its own, without the menu column: see `home`.
            EmptyView()
        case .settings:
            Deferred { settingsMenu }
        case .leaderboard:
            Deferred { leaderboardMenu }
        case .challenges:
            ChallengesView {
                menuScreen = .root
            }
        case .forge:
            ForgeView {
                menuScreen = forgeReturn
            }
        case .shop:
            ShopView {
                forgeReturn = .shop
                menuScreen = .forge
            } onBack: {
                menuScreen = .root
            }
        case .inventory:
            InventoryView {
                forgeReturn = .inventory
                menuScreen = .forge
            } onShop: {
                menuScreen = .shop
            } onBack: {
                menuScreen = .root
            }
        case .playground:
            Deferred { playgroundMenu }
        case .ladder:
            LadderView(tab: ladderTab, playerName: profile.me?.name ?? nearby.displayName, onBack: {
                menuScreen = .root
                if ladderFromProfile { openProfile() }
            }) { skills in
                menuScreen = .root
                session.requestSkillPractice(skills)
            }
        case .nearby:
            NearbyView(match: nearby, opening: $nearbyOpening) {
                menuScreen = .arcade
            }
        case .friends:
            FriendsView(page: friendsPage, onPlay: { friend in
                OnlineMatchmaker.shared.invite([friend.invitee])
                menuScreen = .arcade
            }) {
                menuScreen = friendsReturn
            }
        case .arcade:
            Deferred { arcadeMenu }
        case .notifications:
            Deferred { notificationsMenu }
        case .map:
            LevelMapView(celebration: mapCelebration, opensNext: mapOpensNext, onPlay: { level in
                startLevel(level)
            }, onBack: {
                mapCelebration = nil
                showOutOfHearts = false
                menuScreen = .root
            })
            .overlay {
                if showOutOfHearts {
                    ZStack {
                        Color.black.opacity(0.45)
                            .ignoresSafeArea()
                            .onTapGesture { showOutOfHearts = false }
                        OutOfHeartsSheet(onPlayArcade: {
                            Haptics.ui()
                            showOutOfHearts = false
                            session.requestStart()
                        }, onClose: {
                            Haptics.ui()
                            showOutOfHearts = false
                        })
                        .padding(.horizontal, 14)
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    /// Home's Play: the next map level, or an Arcade run (with the tutorial the first time).
    private func playLast() {
        switch LastPlayed.mode {
        case .map:
            if settings.hasSeenTutorial {
                startLevel(mapStore.progress.currentLevel)
            } else {
                // Came by an invite link, before the lesson.
                startFirstLesson(then: .map)
            }
        case .arcade:
            startArcade()
        }
    }

    /// The endless game alone. An online team waits meanwhile.
    private func startArcade() {
        if settings.hasSeenTutorial {
            session.requestStart()
        } else {
            startFirstLesson(then: .arcade)
        }
    }

    private var playLastSubtitle: String {
        switch LastPlayed.mode {
        case .map:
            let level = mapStore.progress.currentLevel
            return LevelMap.isBoss(level) ? "Map · Boss \(level)" : "Map · Level \(level)"
        case .arcade:
            return "Arcade"
        }
    }

    /// Starts a map level. With no hearts left for it, opens the map with the Out of hearts sheet.
    private func startLevel(_ level: Int) {
        mapCelebration = nil
        guard !session.requestLevel(level) else { return }
        if session.state == .title {
            menuScreen = .map
        } else {
            openMap(celebrating: nil, opensNext: false)
        }
        withAnimation(.easeOut(duration: 0.2)) { showOutOfHearts = true }
    }

    /// Leaves the run for the map; with a pass, the map plays its animation.
    private func openMap(celebrating result: LevelResult?, opensNext: Bool) {
        mapCelebration = result
        mapOpensNext = opensNext
        menuScreen = .map
        session.requestMenu()
    }

    private var homePlayer: HomePlayer? {
        #if DEBUG
        // Simulator checks: `-ladderDemo` shows the name bar and its badges without a profile.
        if profile.needsProfile, UserDefaults.standard.string(forKey: "ladderDemo") != nil { return HomePlayer(name: "Player", avatar: nil) }
        #endif
        // Said yes on the welcome card, but the server couldn't be reached yet.
        if profile.needsProfile, let name = profile.wantedName { return HomePlayer(name: name, avatar: nil) }
        return profile.needsProfile ? nil : HomePlayer(name: profile.me?.name ?? nearby.displayName, avatar: profile.me?.avatar, photo: profile.photo)
    }

    private var home: some View {
        HomeView(
            time: menuTime,
            rings: leaderboard.totalRings,
            gems: leaderboard.totalGems,
            bestScore: leaderboard.bestScore,
            playSubtitle: playLastSubtitle,
            missionsToClaim: challenges.claimableCount,
            player: homePlayer,
            teamSize: nearby.teamSize,
            friendsOnline: profile.needsProfile ? 0 : profile.friends.filter { $0.online == true }.count,
            isForgeHot: leaderboard.isForgeHot,
            notices: waitingInvites.count + waitingAsks.count + (profile.needsProfile ? 0 : profile.received.count) + notices.unread,
            isCovered: !homeIsQuiet || askPrompt != nil || makingProfile || editingPlayer || players.isPicking,
            menuScale: session.menuScale,
            onPlay: {
                // Plays the mode played last: the next map level, or an Arcade run.
                Haptics.ui()
                playLast()
            },
            onOpen: openFromHome,
            onPlayer: {
                Haptics.ui()
                openProfile()
            },
            onBell: {
                Haptics.ui()
                menuScreen = .notifications
            }
        )
        .sheet(isPresented: $makingProfile) {
            MakeProfileView(onRanks: openRanksFromProfile).environment(\.appTheme, theme)
        }
        .sheet(isPresented: $editingPlayer) {
            EditPlayerView(onRanks: openRanksFromProfile).environment(\.appTheme, theme)
        }
        // The one who played was deleted or logged out: who plays now?
        .sheet(isPresented: $players.isPicking) {
            ProfilesView().environment(\.appTheme, theme)
        }
        // A profile the relay hasn't made yet, or one to get after a reinstall.
        .task(id: homeIsQuiet) {
            guard homeIsQuiet else { return }
            await profile.settle()
        }
        // Game Center links by itself; if it already has another profile, the player chooses.
        .task(id: homeIsQuiet && profile.me != nil && gameCenter.isAuthenticated) {
            guard homeIsQuiet else { return }
            await accountLinks.linkGameCenterQuietly()
        }
        .sheet(item: $accountLinks.found) { found in
            AccountConflictView(conflict: found).environment(\.appTheme, theme)
        }
        // How many friends are online. Off while something covers Home.
        .task(id: homeIsQuiet && profile.me != nil) {
            guard homeIsQuiet else { return }
            await profile.followFriends()
        }
    }

    /// Game invites that can be joined now: the ones the prompt asks about.
    private var waitingInvites: [PlayerProfile.GameInvite] {
        nearby.canBeInvited && !profile.needsProfile ? profile.gameInvites : []
    }

    /// Those who want to join our team, while there is a place.
    private var waitingAsks: [PlayerProfile.JoinAsk] {
        profile.needsProfile ? [] : profile.joinAsks.filter { nearby.hasPlace(for: $0.id) }
    }

    /// Home's bell.
    private var notificationsMenu: some View {
        NotificationsView(
            invites: waitingInvites, asks: waitingAsks,
            onJoin: { invite in
                goToTeamPage(.arcade)
                nearby.join(invite)
            },
            onLetIn: letIn,
            onInvite: { friend in
                OnlineMatchmaker.shared.invite([friend.invitee])
                menuScreen = .arcade
            },
            onLadder: {
                ladderTab = .rank
                ladderFromProfile = false
                menuScreen = .ladder
            },
            onRequests: { openFriends(.requests, from: .notifications) },
            onFindFriends: { openFriends(.find, from: .notifications) },
            onBack: { menuScreen = .root }
        )
    }

    /// The player's own page; without a profile, the one that makes it.
    private func openProfile() {
        if profile.needsProfile { makingProfile = true } else { editingPlayer = true }
    }

    private func openRanksFromProfile(_ tab: LadderView.Tab) {
        ladderTab = tab
        ladderFromProfile = true
        makingProfile = false
        editingPlayer = false
        menuScreen = .ladder
    }

    private func openFriends(_ page: FriendsView.Page, from screen: MenuScreen) {
        friendsReturn = screen
        friendsPage = page
        menuScreen = .friends
    }

    private func openFromHome(_ key: HomeKey) {
        Haptics.ui()
        switch key {
        case .map: menuScreen = .map
        case .arcade: startArcade()
        case .friends: menuScreen = .arcade
        case .missions: menuScreen = .challenges
        case .inventory: menuScreen = .inventory
        case .shop: menuScreen = .shop
        case .leaderboard: menuScreen = .leaderboard
        case .practice:
            playgroundOptions = PlaygroundOptions.load()
            menuScreen = .playground
        case .howToPlay: presentTutorial()
        case .settings: menuScreen = .settings
        }
    }

    /// Title and bank at the top, the podium and the board scroll.
    private var leaderboardMenu: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Leaderboard", tint: .gold) { menuScreen = .root } trailing: {
                BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    leaderboardList
                    // The account is the first player's.
                    if PlayerPlace.isFirst {
                        Button {
                            Haptics.ui()
                            session.openGameCenterLeaderboards()
                        } label: {
                            HStack(spacing: 10) {
                                MenuIcon("home-ranks", size: 34)
                                Text("Game Center Boards")
                                    .font(.gameDisplay(16))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(GameKeyStyle(fill: HomeKey.leaderboard.fill, edge: HomeKey.leaderboard.edge, depth: 7))
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var leaderboardList: some View {
        let entries = Array(leaderboard.entries.enumerated())
        if entries.isEmpty {
            VStack(spacing: 12) {
                MenuIcon("home-ranks", size: 64)
                Text("No scores yet.\nPlay a run to set a record.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .background { GameCard() }
        } else {
            VStack(spacing: -3) {
                HStack(alignment: .bottom, spacing: 4) {
                    podium(1, height: 132)
                    podium(0, height: 164)
                    podium(2, height: 114)
                }
                .padding(.horizontal, 12)
                if entries.count > 3 {
                    leaderboardTable(Array(entries.dropFirst(3)))
                } else {
                    // The ground under the podium.
                    MenuBox(fill: theme.game.card ?? .white, edge: theme.game.cardEdge ?? .white, radius: 12, depth: 5, shine: 0, rim: theme.cardRim)
                        .frame(height: 26)
                }
            }
        }
    }

    /// One of the best three, with the ball on top. An empty place stays low.
    private func podium(_ index: Int, height: CGFloat) -> some View {
        let entry = leaderboard.entries.indices.contains(index) ? leaderboard.entries[index] : nil
        let tones = [[0xFFDE72, 0xFFC52E, 0xDF9C0E], [0xEDF1FB, 0xCBD4E8, 0xA3AECB], [0xF7BC8A, 0xE3934F, 0xBA6A2A]][index].map { Color(hex: $0) }
        return VStack(spacing: -14) {
            if entry != nil {
                if index == 0 { MenuIcon("crown", size: 34).padding(.bottom, 11).zIndex(4) }
                MenuIcon("ball", size: 40).zIndex(3)
            }
            VStack(spacing: 2) {
                Text("\(index + 1)")
                    .font(.gameDisplay(entry == nil ? 20 : 32))
                if let entry {
                    Text(entry.score.formatted())
                        .font(.system(size: 17, weight: .black))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("Level \(entry.level)")
                        .font(.system(size: 13, weight: .bold))
                    if height > 120 {
                        Text(Self.leaderboardDateString(entry.date).capitalized)
                            .font(.system(size: 12, weight: .semibold))
                            .opacity(0.8)
                    }
                }
            }
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 8)
            .padding(.top, 16)
            .frame(maxWidth: .infinity)
            .frame(height: entry == nil ? 58 : height)
            .background {
                PodiumBlock(tones: tones, hasBall: entry != nil)
            }
            .zIndex(2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.map { "Number \(index + 1), \($0.score) points, level \($0.level), \(Self.leaderboardDateString($0.date))" } ?? "")
        .accessibilityHidden(entry == nil)
    }

    private func leaderboardTable(_ rows: [(offset: Int, element: LeaderboardEntry)]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("#")
                    .frame(width: 30, alignment: .leading)
                Text("Score")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Date")
                    .frame(width: 72, alignment: .trailing)
                Text("Level")
                    .frame(width: 46, alignment: .trailing)
            }
            .font(.gameLabel(13))
            .foregroundStyle(theme.mutedText)
            .padding(.bottom, 8)

            ForEach(rows, id: \.element.id) { index, entry in
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 2)
                HStack(spacing: 8) {
                    Text("\(index + 1)")
                        .font(.gameDisplay(15))
                        .frame(width: 30, alignment: .leading)
                    Text(entry.score.formatted())
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Self.leaderboardDateString(entry.date).capitalized)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                        .frame(width: 72, alignment: .trailing)
                    Text("\(entry.level)")
                        .frame(width: 46, alignment: .trailing)
                }
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(theme.primaryText)
                .monospacedDigit()
                .frame(minHeight: 42)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background { GameCard() }
    }

    /// Title at the top, the settings scroll, Back stays at the bottom like the other pages.
    /// Always a scroll view, so rows appearing (Slide area, Buttons on the right, volume)
    /// don't make the page jump.
    private var settingsMenu: some View {
        VStack(spacing: 18) {
            PageHeader(title: "Settings", tint: .red) { menuScreen = .root }

            ScrollView {
                settingsMenuContent
                    .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 16)
    }

    private var settingsMenuContent: some View {
        VStack(spacing: 16) {
            VStack(spacing: 14) {
                SettingsToggleRow(
                    title: "Music",
                    isOn: $settings.musicEnabled
                )
                if settings.musicEnabled {
                    SettingsVolumeRow(title: "Background music", volume: $settings.musicVolume)
                    SettingsVolumeRow(title: "Pickup music", volume: $settings.pickupVolume) {
                        SoundManager.shared.playPickup()
                    }
                }
                SettingsVolumeRow(title: "Voice chat", volume: $settings.voiceVolume, range: 0...2)
                SettingsToggleRow(
                    title: "Haptics",
                    isOn: $settings.hapticsEnabled
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background { GameCard() }

            SettingsChoiceRow(title: "Theme", choices: MenuTheme.allCases, label: \.title, selection: $settings.menuTheme)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background { GameCard() }

            SettingsChoiceRow(
                title: "Graphics", choices: Graphics.allCases, label: \.title, selection: $settings.graphics,
                note: settings.isLowPower && settings.graphics != .saver
                    ? "Low Power Mode is on, so Battery saver is used for now."
                    : settings.graphics.note
            )
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background { GameCard() }

            VStack(spacing: 6) {
                controlsRows(chipHeight: 44, slideAreaNote: nil)
                ControlsPreview(
                    style: settings.controlStyle,
                    slideArea: settings.slideArea,
                    buttonsOnRight: settings.buttonsOnRight
                )
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                // Only the thumb strip lets the player pick a side.
                if settings.usesThumbStrip {
                    SettingsToggleRow(
                        title: "Buttons on the right",
                        isOn: $settings.buttonsOnRight
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background { GameCard() }

            notificationsCard

            // The account is the first player's.
            if PlayerPlace.isFirst {
                GameCenterCard {
                    session.openGameCenter()
                }
            }

            aboutCard
        }
        // Rows that come and go slide in instead of popping.
        .animation(.easeInOut(duration: 0.22), value: settings.controlStyle)
        .animation(.easeInOut(duration: 0.22), value: settings.slideArea)
        .animation(.easeInOut(duration: 0.22), value: settings.musicEnabled)
    }

    /// Off until allowed, whatever the player chose: the first switch asks, or opens iOS's settings.
    private var notificationsCard: some View {
        VStack(spacing: 6) {
            Text("Notifications")
                .font(.gameDisplay(16))
                .foregroundStyle(theme.controlLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            // Only players with a profile can be invited.
            ForEach(GameNotifications.Kind.allCases.filter { $0 == .hearts || !profile.needsProfile }, id: \.self) { kind in
                SettingsToggleRow(title: kind.title, isOn: Binding(
                    get: { notifications.isOn(kind) },
                    set: { notifications.set(kind, on: $0) }
                ))
            }
            if notifications.permission == .refused {
                Text("Notifications are off for Stay Low in iPhone Settings. Turn one on here to go there.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background { GameCard() }
    }

    /// Version, Rate Stay Low after a few days of play, and What's New when this build has one.
    private var aboutCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Version")
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.controlLabel)
                Spacer()
                Text(WhatsNew.appVersion)
                    .font(.gameLabel(14))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)

            aboutDivider
            updateRow

            if ReviewPrompt.showsRateRow(playDays: challenges.progress.playDays) {
                aboutDivider
                aboutLink("Rate Stay Low", icon: "arrow.up.right") {
                    openURL(UpdateChecker.writeReviewURL)
                }
            }

            if WhatsNew.release(for: WhatsNew.appVersion) != nil {
                aboutDivider
                aboutLink("What's New", icon: "chevron.right") {
                    showWhatsNew()
                }
            }

            aboutDivider
            aboutLink("Send Feedback", icon: "arrow.up.right") {
                openURL(WebLinks.support)
            }

            aboutDivider
            aboutLink("Privacy Policy", icon: "arrow.up.right") {
                openURL(WebLinks.privacy)
            }

            aboutDivider
            aboutLink("Terms of Use", icon: "arrow.up.right") {
                openURL(WebLinks.terms)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background { GameCard() }
    }

    /// Check for update, then the result in its place: Update, up to date, or couldn't check.
    @ViewBuilder
    private var updateRow: some View {
        switch updateChecker.status {
        case .idle:
            aboutLink("Check for Update", icon: "arrow.clockwise") {
                Task { await updateChecker.check() }
            }
        case .checking:
            HStack {
                aboutLabel("Checking…")
                Spacer()
                ProgressView()
                    .controlSize(.small)
                    .tint(theme.mutedText)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        case .upToDate:
            HStack {
                aboutLabel("You're up to date")
                Spacer()
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.mutedText)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        case let .available(version, url):
            aboutLink("Update to \(version)", icon: "arrow.up.right") {
                openURL(url)
            }
        case .failed:
            VStack(alignment: .leading, spacing: 0) {
                aboutLink("Couldn't check. Try again", icon: "arrow.clockwise") {
                    Task { await updateChecker.check() }
                }
                aboutDivider
                aboutLink("Open App Store", icon: "arrow.up.right") {
                    openURL(UpdateChecker.appStoreURL)
                }
            }
        }
    }

    private func aboutLabel(_ title: String) -> some View {
        Text(title)
            .font(.gameLabel(14))
            .tracking(0.3)
            .textCase(.uppercase)
            .foregroundStyle(theme.controlLabel)
    }

    /// The support page from the App Store listing.

    private var aboutDivider: some View {
        Rectangle()
            .fill(theme.divider)
            .frame(height: 1)
    }

    private func aboutLink(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack {
                Text(title)
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.controlLabel)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.mutedText)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Pause

    /// Pauses the run and offers the Controls choice, after Two thumbs drags.
    private func suggestControls() {
        guard session.state == .play else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            suggestingControls = true
        }
        session.requestPause()
    }

    /// Shown in place of Pause when the player dragged on Two thumbs.
    private var controlsSuggestion: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Sliding?", size: 30, tint: .sky)
            Text("Two thumbs steers by holding a side. To steer by sliding, pick One thumb.")
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 4) {
                controlsRows(chipHeight: 40, slideAreaNote: "From the next run")
            }
            ControlsPreview(
                style: settings.controlStyle,
                slideArea: settings.slideArea,
                buttonsOnRight: settings.buttonsOnRight
            )
            .padding(.horizontal, 4)

            MenuButton(title: "Resume", style: .primary) {
                Haptics.ui()
                session.requestResume()
            }
            Text("You can change this any time in Settings.")
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.mutedText)
        }
        .animation(.easeInOut(duration: 0.22), value: settings.controlStyle)
        .animation(.easeInOut(duration: 0.22), value: settings.slideArea)
    }

    private var pauseMenu: some View {
        VStack(spacing: 20) {
            GameTitle(
                text: session.mapLevel.map { LevelMap.isBoss($0) ? "Boss \($0)" : "Level \($0)" } ?? "Paused",
                size: 36, tint: session.mapLevel.map(LevelMap.isBoss) == true ? .red : .blue
            )

            HStack(spacing: 8) {
                if session.mapLevel != nil {
                    statTile("Bars", session.levelBarsPassed, game.sky)
                } else {
                    statTile("Level", session.level, game.sky)
                }
                statTile("Rings", session.rings, game.gold)
                if session.isPlayground {
                    timeTile
                } else {
                    statTile("Score", session.score, game.text)
                }
            }
            .padding(.bottom, 4)

            VStack(spacing: 12) {
                MenuButton(title: "Resume", style: .primary) {
                    Haptics.ui()
                    session.requestResume()
                }
                if session.lesson != nil {
                    MenuButton(title: "Skip Lesson") {
                        Haptics.ui()
                        leaveLesson(skipped: true)
                    }
                } else if session.isPlayground {
                    MenuButton(title: "End Practice") {
                        endPractice()
                    }
                } else if session.mapLevel != nil {
                    MenuButton(title: "Map") {
                        Haptics.ui()
                        openMap(celebrating: nil, opensNext: false)
                    }
                } else {
                    MenuButton(title: "Main Menu") {
                        Haptics.ui()
                        menuScreen = .root
                        session.requestMenu()
                    }
                }
            }
        }
    }

    /// Playground: back to its setup screen, to change options or start again.
    private func endPractice() {
        Haptics.ui()
        playgroundOptions = PlaygroundOptions.load()
        menuScreen = .playground
        session.requestMenu()
    }

    /// Time played this run, as m:ss.
    private var timeTile: some View {
        let seconds = Int(session.elapsed)
        return VStack(spacing: 4) {
            Text("Time")
                .font(.gameLabel(15))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: 24, weight: .black))
                .monospacedDigit()
                .foregroundStyle(game.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 68)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }

    /// Controls and, with Slide, Slide area. Shared by Settings and the pause screen.
    @ViewBuilder
    private func controlsRows(chipHeight: CGFloat, slideAreaNote: String?) -> some View {
        SettingsChoiceRow(
            title: "Controls",
            choices: ControlStyle.allCases,
            label: { $0.title },
            selection: $settings.controlStyle,
            chipHeight: chipHeight
        )
        if settings.controlStyle == .slide {
            SettingsChoiceRow(
                title: "Slide area",
                choices: SlideArea.allCases,
                label: { $0.title },
                selection: $settings.slideArea,
                chipHeight: chipHeight,
                note: slideAreaNote
            )
        }
    }

    private func statTile(_ name: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(name)
                .font(.gameLabel(15))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            Text(value.formatted())
                .font(.system(size: 24, weight: .black))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 68)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Game over

    /// Not playing: the menus, and a finished run once its buttons are in. Not a pause, nor
    /// a match others are still playing.
    private var asksInCentre: Bool {
        guard !showTutorial else { return false }
        switch session.state {
        case .title: return true
        case .cleared: return true
        case .paused: return endedInvite != nil || nearby.canBeInvited && profile.gameInvites.contains { $0.id == tappedInvite }
        case .dead: return gameOverShows(.buttons) && !celebratingWin && !(nearby.isInMatch && nearby.phase == .playing)
        default: return false
        }
    }

    /// Someone nearby first, then a friend's game, then a friend request: a game won't wait.
    private var askPrompt: AskPrompt? {
        if let endedInvite {
            return AskPrompt(
                name: endedInvite.name, avatar: nil,
                title: "\(endedInvite.name)'s invite has ended",
                detail: "Ask them to invite you again",
                choices: [.init("OK", isMain: true) { self.endedInvite = nil }],
                symbol: "hourglass"
            )
        }
        if let invite = nearby.pendingInvite {
            return AskPrompt(
                name: invite.hostName, avatar: nil,
                title: "\(invite.hostName) invites you to play",
                detail: "\(invite.mode.title) · \(invite.mode.summary)",
                choices: [.init("Not Now") { nearby.declineInvite() }, .init("Join", isMain: true) {
                    goToTeamPage(.nearby)
                    nearby.acceptInvite()
                }]
            )
        }
        if nearby.nudge != nil {
            let host = nearby.members.first
            return AskPrompt(
                name: nearby.hostName, avatar: host?.avatar,
                title: "\(nearby.hostName) is waiting for you",
                detail: "Get ready to play \(nearby.mode.title)",
                choices: [
                    .init("Not Now") { nearby.answerNudge(ready: false) },
                    .init("I'm Ready", isMain: true) { nearby.answerNudge(ready: true) }
                ]
            )
        }
        if let ask = joinAsk {
            return AskPrompt(
                name: ask.name, avatar: ask.avatar,
                title: "\(ask.name) wants to join your team",
                detail: ask.friend ? nearby.mode.title : "From your recent games",
                choices: [
                    .init("Not Now") { Task { _ = await profile.answer(ask, yes: false) } },
                    .init("Let Them In", isMain: true) { letIn(ask) }
                ]
            )
        }
        if nearby.canBeInvited, acceptedInvite == nil, let invite = profile.gameInvites.first(where: { $0.id == tappedInvite }) ?? profile.gameInvites.first {
            return AskPrompt(
                name: invite.name, avatar: invite.avatar,
                title: "\(invite.name) invites you to play",
                detail: invite.friend == false ? "From your recent games" : "Online game",
                choices: [.init("Not Now") { profile.answered(invite, declined: true) }, .init("Join", isMain: true) {
                    goToTeamPage(.arcade)
                    nearby.join(invite)
                }]
            )
        }
        if let request = profile.newRequests.first {
            return AskPrompt(
                name: request.name, avatar: request.avatar,
                title: "\(request.name) wants to be friends",
                detail: PlayerProfile.formatted(request.id),
                choices: [
                    .init("Later") { profile.putOff(request) },
                    .init("Reject") { profile.answer(request, accept: false) },
                    .init("Accept", isMain: true) { profile.answer(request, accept: true) }
                ]
            )
        }
        if notifications.isOffering, session.state == .title, nearby.canBeInvited {
            return AskPrompt(
                name: "", avatar: nil,
                title: "Know when friends invite you?",
                detail: "Get a notification for game invites and friend requests while Stay Low is closed",
                choices: [
                    .init("Not Now") { notifications.answerOffer(yes: false) },
                    .init("Turn On", isMain: true) { notifications.answerOffer(yes: true) }
                ],
                symbol: "bell.fill"
            )
        }
        return nil
    }

    /// The player tapped a notification. An invite asks its question as usual, if it still stands.
    private func openNotification() async {
        guard let opened = notifications.opened else { return }
        endedInvite = nil
        switch opened.about {
        case .invite:
            tappedInvite = opened.from
            var isKnown = false
            for _ in 0..<5 where !isKnown {
                isKnown = await profile.checkInvites()
                if !isKnown { try? await Task.sleep(for: .seconds(1)) }
                if Task.isCancelled { return }
            }
            if isKnown, !profile.gameInvites.contains(where: { $0.id == opened.from }) { endedInvite = opened }
        case .request, .accepted:
            // The list has the request with its buttons, and the new friend with Invite.
            if session.state == .title, !showTutorial, nearby.canBeInvited { menuScreen = .notifications }
        }
        notifications.opened = nil
    }

    private func goToTeamPage(_ page: MenuScreen) {
        menuScreen = page
        if session.state != .title { session.requestMenu() }
    }

    /// Everyone waiting for an answer, for the note in a run.
    private var asks: [RunAlert.Ask] {
        (nearby.nudge.map { [.init(id: "ready \($0)", name: nearby.hostName, avatar: nearby.members.first?.avatar, text: "\(nearby.hostName) is waiting for you to get ready")] } ?? [])
            + profile.gameInvites.map { .init(id: "game \($0.id) \($0.code)", name: $0.name, avatar: $0.avatar, text: "\($0.name) invites you to play") }
            + (joinAsk.map { [.init(id: "join \($0.id)", name: $0.name, avatar: $0.avatar, text: "\($0.name) wants to join your team")] } ?? [])
            + profile.newRequests.map { .init(id: "friend \($0.id)", name: $0.name, avatar: $0.avatar, text: "\($0.name) wants to be friends") }
    }

    /// Each one is noted once, and not after it was asked in the middle.
    private func noteAsks() {
        let new = asks.filter { !notedAsks.contains($0.id) }
        notedAsks.formUnion(new.map(\.id))
        if asksInCentre {
            runAlert = nil
        } else if let first = new.first {
            runAlert = first
        }
    }

    private func openLinkedGameIfReady() {
        // A new player who came by an invite link: the friend's game comes before the lesson.
        if nearby.linkInvite != nil || nearby.ownLinkCode != nil, session.lesson != nil, lessonOrigin.isNewPlayer {
            session.requestMenu()
        }
        guard nearby.linkInvite != nil || nearby.ownLinkCode != nil, session.state == .title else { return }
        showTutorial = false
        menuScreen = .nearby
        nearby.startDiscovery()
        nearby.openOwnLinkedGame()
    }

    /// The winner gets confetti and a big "You Win!" for a moment, then the results.
    private func celebrateWinIfNeeded() async {
        guard nearby.outcome == .win, session.matchMode != nil else {
            if celebratingWin { withAnimation(.easeOut(duration: 0.2)) { celebratingWin = false } }
            return
        }
        withAnimation(.easeOut(duration: 0.15)) { celebratingWin = true }
        try? await Task.sleep(for: .milliseconds(2400))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { celebratingWin = false }
    }

    private func gameOverShows(_ stage: GameOverStage) -> Bool {
        gameOverStage.rawValue >= stage.rawValue
    }

    /// Lets the ball fall first, then brings in the panel, the result and the buttons.
    private func revealGameOver() async {
        guard session.state == .dead else {
            gameOverStage = .hidden
            return
        }
        guard !reduceMotion else {
            withAnimation(.easeOut(duration: 0.25)) { gameOverStage = .buttons }
            if isNewBest {
                Haptics.celebrate()
                ReviewPrompt.shared.noteHappyMoment()
            }
            return
        }
        let steps: [(GameOverStage, Int, Animation)] = [
            (.panel, 700, .spring(response: 0.4, dampingFraction: 0.72)),
            (.results, 350, .easeOut(duration: 0.55)),
            (.buttons, 600, .spring(response: 0.4, dampingFraction: 0.7))
        ]
        for (stage, wait, animation) in steps {
            try? await Task.sleep(for: .milliseconds(wait))
            guard !Task.isCancelled else { return }
            withAnimation(animation) { gameOverStage = stage }
            if stage == .results, isNewBest {
                Haptics.celebrate()
                ReviewPrompt.shared.noteHappyMoment()
            }
        }
    }

    /// Set by the final score, so the size holds still while the number counts up.
    private var finalScoreSize: CGFloat {
        switch session.finalScore {
        case ..<1_000_000: return 54
        case ..<10_000_000: return 44
        case ..<100_000_000: return 38
        default: return 34
        }
    }

    /// How the score compares with the best one, when it is close or better. The run
    /// itself is only recorded on leaving Game Over.
    private var chaseText: String? {
        let best = leaderboard.bestScore
        let score = session.finalScore
        guard best > 0, score * 5 >= best * 4 else { return nil }
        if score > best { return "Congrats! \((score - best).formatted()) over your old best" }
        if score == best { return "You matched your best" }
        return "\((best - score).formatted()) to beat your best"
    }

    /// Beat a best from an earlier run. The first run has nothing to beat, so it doesn't count.
    private var isNewBest: Bool {
        // Practice and matches don't go on the leaderboard.
        guard !session.isPlayground, session.matchMode == nil, session.mapLevel == nil else { return false }
        let best = leaderboard.bestScore
        return best > 0 && session.finalScore > best
    }

    private var gameOverPanel: some View {
        gameOverMenu
            .padding(.horizontal, 22)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
            .background { gameOverPanelBackground }
            .scaleEffect(gameOverShows(.panel) ? 1 : 0.8)
            .offset(y: gameOverShows(.panel) ? 0 : 100)
            .opacity(gameOverShows(.panel) ? 1 : 0)
            .allowsHitTesting(gameOverShows(.panel))
    }

    private var gameOverMenu: some View {
        VStack(spacing: 16) {
            GameTitle(
                text: isNewBest && gameOverShows(.results) ? "New Best!" : "Game Over",
                size: 36,
                tint: isNewBest && gameOverShows(.results) ? .gold : .red
            )
            .contentTransition(.opacity)
            .scaleEffect(gameOverShows(.panel) ? 1 : 1.6)
            .modifier(BestPulse(active: isNewBest && gameOverShows(.results)))

            VStack(spacing: 0) {
                Text("Score")
                    .font(.gameLabel(15))
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
                CountingNumber(value: gameOverShows(.results) ? Double(session.finalScore) : 0)
                    .font(.gameDisplay(finalScoreSize))
                    .monospacedDigit()
                    .foregroundStyle(game.text)
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                if let chase = chaseText {
                    Text(chase)
                        .font(.gameLabel(16))
                        .monospacedDigit()
                        .foregroundStyle(game.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .opacity(gameOverShows(.results) ? 1 : 0)
                }
            }

            if session.freeResume, let tip = session.helpTip {
                quickDeathHelp(tip)
                    .modifier(PopIn(shown: gameOverShows(.buttons), order: 0))
                    .modifier(TouchGuard(shown: gameOverShows(.buttons)))
            } else {
                gameOverResults
            }
        }
    }

    @ViewBuilder
    private var gameOverResults: some View {
        Group {
            HStack(spacing: 8) {
                statTile("Level", session.level, game.sky)
                    .modifier(PopIn(shown: gameOverShows(.results), order: 0))
                statTile("Rings", session.rings, game.gold)
                    .modifier(PopIn(shown: gameOverShows(.results), order: 1))
            }

            BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)
                .modifier(PopIn(shown: gameOverShows(.results), order: 2))

            if !session.isPlayground, let reward = session.ladderReward {
                LadderRewardRows(reward: reward, shown: gameOverShows(.results))
                    .modifier(PopIn(shown: gameOverShows(.results), order: 3))
            }
            if let bar = session.deathBar {
                HurdleDeathCard(bar: bar) { skills in
                    menuScreen = .root
                    session.requestMenu()
                    session.requestSkillPractice(skills)
                }
                .modifier(PopIn(shown: gameOverShows(.results), order: 4))
            }

            VStack(spacing: 12) {
                MenuButton(title: "Play Again", style: .primary) {
                    Haptics.ui()
                    session.requestStart()
                }
                .modifier(PopIn(shown: gameOverShows(.buttons), order: 0))
                HStack(spacing: 12) {
                    GameTile(palette: game, title: "Leaderboard", icon: "trophy.fill", tint: game.gold, height: 70) {
                        Haptics.ui()
                        menuScreen = .leaderboard
                        session.requestMenu()
                    }
                    GameTile(palette: game, title: "Main Menu", icon: "house.fill", tint: game.sky, height: 70) {
                        Haptics.ui()
                        menuScreen = .root
                        session.requestMenu()
                    }
                }
                .modifier(PopIn(shown: gameOverShows(.buttons), order: 1))

                ResumeButton(
                    price: session.resumePrice,
                    balance: session.resumePrice.usesRings ? leaderboard.totalRings : leaderboard.totalGems,
                    isEnabled: session.canContinueFromDeath
                ) {
                    Haptics.ui()
                    session.requestContinueFromDeath()
                }
                .modifier(PopIn(shown: gameOverShows(.buttons), order: 2))

                ShareLine(
                    title: "Share Score",
                    result: .score(session.finalScore, bars: session.barsCleared, rank: ProgressStore.shared.season.rank, isNewBest: isNewBest)
                )
                .modifier(PopIn(shown: gameOverShows(.buttons), order: 3))
            }
            .modifier(TouchGuard(shown: gameOverShows(.buttons)))
        }
    }

    /// After a few quick deaths in a row (#32): what went wrong with practice on it, and one free
    /// resume. Nothing else, so a new player sees what to do.
    private func quickDeathHelp(_ tip: NewPlayerHelp.Tip) -> some View {
        VStack(spacing: 14) {
            practiceCard(tip)
            MenuButton(title: "Resume · Free", style: .primary, size: 20) {
                Haptics.ui()
                session.requestContinueFromDeath()
            }
            Button {
                Haptics.ui()
                menuScreen = .root
                session.requestMenu()
            } label: {
                Text("Back to Home")
                    .font(.gameLabel(16))
                    .foregroundStyle(game.sky)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func practiceCard(_ tip: NewPlayerHelp.Tip) -> some View {
        VStack(spacing: 10) {
            Text(tip.title)
                .font(.gameDisplay(18))
                .foregroundStyle(game.text)
            Text(tip.text)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(game.softText)
            Button { practise(tip) } label: {
                Text("Practice This")
                    .textCase(.uppercase)
                    .font(.gameDisplay(17))
                    .foregroundStyle(MenuInk.text)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(GameKeyStyle(fill: Color(hex: 0x5CC4F7), edge: Color(hex: 0x1F7FB8), depth: 6))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(14)
        .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(game.sky.opacity(0.18)) }
    }

    // MARK: - Map level

    /// Death in a map level: how far the ball got, the hearts left, Retry, the map, and a resume that costs the third star.
    private var levelDeathPanel: some View {
        let level = session.mapLevel ?? 1
        let name = LevelMap.isBoss(level) ? "Boss \(level)" : "Level \(level)"
        let goal = max(1, session.levelGoal)
        let share = CGFloat(session.levelBarsPassed) / CGFloat(goal)
        let left = max(1, goal - session.levelBarsPassed)
        let close = share >= 0.8
        let costsHeart = HeartsStore.shared.costs(level)
        return VStack(spacing: 16) {
            GameTitle(text: close ? "So close!" : name, size: 34, tint: close ? .orange : .red)
            VStack(spacing: 8) {
                Text(close ? (left == 1 ? "Just 1 bar to go" : "Just \(left) bars to go") : "\(session.levelBarsPassed) / \(goal) bars")
                    .font(.gameDisplay(close ? 20 : 26))
                    .monospacedDigit()
                    .foregroundStyle(game.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                // On the map only saw bars end a run by themselves.
                if let bar = session.deathBar {
                    Text(bar.deathLine)
                        .gameWords(15, .semibold)
                        .foregroundStyle(game.softText)
                }
                // The ball rolls as far as it got.
                BallTrack(fraction: gameOverShows(.results) ? share : 0, ball: 30, height: 16)
                    .frame(maxWidth: 270)
                    .accessibilityHidden(true)
            }
            if costsHeart {
                HeartsRow(losing: true)
            }
            if session.freeResume, let tip = session.helpTip {
                practiceCard(tip)
                    .modifier(TouchGuard(shown: gameOverShows(.buttons)))
            }

            VStack(spacing: 12) {
                MenuButton(title: "Retry", style: .primary, size: 20, costsHeart: costsHeart) {
                    Haptics.ui()
                    startLevel(level)
                }
                MenuButton(title: "Map") {
                    Haptics.ui()
                    openMap(celebrating: nil, opensNext: false)
                }
                if session.freeResume {
                    MenuButton(title: "Resume · Free") {
                        Haptics.ui()
                        session.requestContinueFromDeath()
                    }
                } else {
                    ResumeButton(
                        price: session.resumePrice,
                        balance: session.resumePrice.usesRings ? leaderboard.totalRings : leaderboard.totalGems,
                        isEnabled: session.canContinueFromDeath,
                        losesStar: true
                    ) {
                        Haptics.ui()
                        session.requestContinueFromDeath()
                    }
                }
            }
            .modifier(TouchGuard(shown: gameOverShows(.buttons)))
        }
    }

    // MARK: - Playground

    /// Death in Playground: no Game Over, just a free Continue or End Practice.
    private var playgroundDeathPanel: some View {
        VStack(spacing: 20) {
            GameTitle(text: "Practice", size: 34, tint: .sky)

            HStack(spacing: 8) {
                timeTile
                statTile("Deaths", session.playgroundDeaths, game.flame)
            }

            VStack(spacing: 12) {
                MenuButton(title: "Continue", style: .primary) {
                    Haptics.ui()
                    session.requestContinueFromDeath()
                }
                MenuButton(title: "End Practice") {
                    endPractice()
                }
            }
        }
    }

    private var arcadeMenu: some View {
        ArcadeView(onNearby: {
            menuScreen = .nearby
        }, onEnterCode: {
            nearbyOpening = .enterCode
            menuScreen = .nearby
        }, onFriends: { page in
            friendsReturn = .arcade
            friendsPage = page
            menuScreen = .friends
        }, onBack: {
            menuScreen = .root
        })
    }

    /// Setup: pick what shows up more often, then play. Nothing counts or banks.
    private var playgroundMenu: some View {
        VStack(spacing: 18) {
            PageHeader(title: "Practice", tint: .sky) { menuScreen = .root } trailing: {
                BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)
            }

            ScrollView {
                VStack(spacing: 16) {
                    Text("No score. Rings and gems aren’t banked, and you can always continue.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(game.softText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    SettingsChoiceRow(
                        title: "Speed",
                        choices: PlaygroundOptions.startLevels,
                        label: { "\($0)" },
                        selection: $playgroundOptions.startLevel,
                        chipHeight: 44
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background { GameCard() }

                    practiceHeading("Bars")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 12) {
                        ForEach(BarKind.hurdles, id: \.self) { bar in
                            PracticeTile(
                                title: bar.name,
                                bar: bar,
                                access: ladders.practiceAccess(to: bar),
                                onBuy: { practiceBarAsk = bar },
                                isOn: practiceBar(bar)
                            )
                            .accessibilityIdentifier("practice-bar-\(bar.rawValue)")
                        }
                    }

                    practiceHeading("Extras")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 12) {
                        PracticeTile(title: "Many rings", icon: "home-ring", isOn: $playgroundOptions.manyRings)
                        PracticeTile(title: "Gems often", icon: "home-gem", isOn: $playgroundOptions.gemsOften)
                        PracticeTile(title: "Magnet often", icon: "magnet", isOn: $playgroundOptions.magnetOften)
                        PracticeTile(title: "Slowdown often", icon: "slow", isOn: $playgroundOptions.slowdownOften)
                        PracticeTile(title: "Shield often", icon: "shield", isOn: $playgroundOptions.shieldOften)
                        PracticeTile(title: "Burst always full", icon: "burst", isOn: $playgroundOptions.burstAlwaysFull)
                        PracticeTile(title: "Auto Burst", icon: "burst", badge: "Auto", isOn: $playgroundOptions.autoBurst)
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)

            MenuButton(title: "Start", style: .primary, size: 26) {
                Haptics.ui()
                session.requestPlayground(playgroundOptions)
            }
        }
        .padding(.vertical, 16)
        .gamePrompt($practiceBarAsk) { bar in practiceBarPrompt(bar) }
    }

    private func practiceBarPrompt(_ bar: BarKind) -> GamePrompt {
        guard case .price(let price) = ladders.practiceAccess(to: bar) else {
            return .note(bar.name, "This bar is already open.")
        }
        guard leaderboard.totalGems >= price else {
            return .note(
                "Not enough gems",
                "\(bar.name) bars cost \(price) gems and you have \(leaderboard.totalGems). They open for free at \(bar.title.name).",
                art: .gem
            )
        }
        return GamePrompt(
            art: .gem, title: "Unlock \(bar.name) bars?",
            message: "Practice them now and for good. They open for free at \(bar.title.name).",
            balance: (leaderboard.totalGems, price),
            choices: [
                .init("Cancel"),
                .init("Unlock", role: .main, gems: price) {
                    guard ladders.buyPracticeBar(bar) else { return }
                    playgroundOptions.bars.insert(bar)
                    Haptics.celebrate()
                }
            ]
        )
    }

    private func practiceHeading(_ title: String) -> some View {
        Text(title)
            .font(.gameLabel(18))
            .foregroundStyle(game.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func practiceBar(_ bar: BarKind) -> Binding<Bool> {
        Binding(
            get: { playgroundOptions.bars.contains(bar) },
            set: { isOn in
                if isOn { playgroundOptions.bars.insert(bar) } else { playgroundOptions.bars.remove(bar) }
            }
        )
    }

    // MARK: - Shared chrome

    private var showsTeamOverMatch: Bool {
        session.state == .dead && session.matchMode != nil && nearby.lobbyOpen
    }

    private var menuScrim: some View {
        ZStack {
            if showsTeamOverMatch {
                // The team page, as before the game: the match runs on unseen.
                GameBackdrop()
            } else if session.state == .title {
                GameBackdrop()
            } else {
                Color(hex: 0x8FE0FF).opacity(0.72)
            }
            if session.state == .paused || session.state == .cleared || (session.state == .dead && !showsTeamOverMatch) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, theme.materialScheme)
                    .opacity(0.55)
            }
        }
    }

    private var pausePanelBackground: some View {
        GameCard(radius: 26)
            .shadow(color: theme.panelShadow, radius: 24, y: 10)
    }

    private var gameOverPanelBackground: some View {
        GameCard(radius: 26, outline: Color(hex: 0xE23A45))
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
            .frame(height: 48 * session.hudScale)
            .animation(.easeInOut(duration: 0.2), value: session.dangerHot)
            Spacer()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// iPad: lays the in-run HUD out at iPhone size, then draws it scaled up to fill the screen,
/// so it grows in proportion with the playfield. Does nothing at scale 1 (iPhone).
struct HUDScale: ViewModifier {
    let scale: CGFloat

    func body(content: Content) -> some View {
        if scale == 1 {
            content
        } else {
            GeometryReader { geo in
                content
                    .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        }
    }
}

/// iPad: draws a block (home screen, Game Over panel) larger, buttons included. It is laid out
/// at its normal size, then scaled, and takes up the scaled size, so taps reach all of it.
/// Does nothing at scale 1 (iPhone).
struct MenuScale: ViewModifier {
    let scale: CGFloat

    func body(content: Content) -> some View {
        if scale == 1 {
            content
        } else {
            ScaledLayout(scale: scale) {
                content.scaleEffect(scale)
            }
        }
    }
}

/// Gives its one child the proposal divided by `scale` and reports the child's size times
/// `scale`; the child, centered, draws itself scaled up to fill that space.
private struct ScaledLayout: Layout {
    let scale: CGFloat

    private func inner(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { $0 / scale }, height: proposal.height.map { $0 / scale })
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(inner(proposal))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(inner(ProposedViewSize(bounds.size)))
        child.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: ProposedViewSize(size)
        )
    }
}

// MARK: - Menu controls

enum MenuButtonStyle {
    case primary
    case secondary
}

/// Ignores touches until the buttons have been on screen for a moment, so a
/// thumb still steering when the run ends can't press anything. Dimmed until then.
private struct TouchGuard: ViewModifier {
    let shown: Bool
    @State private var unlocked = false

    func body(content: Content) -> some View {
        content
            .disabled(!unlocked)
            .allowsHitTesting(unlocked)
            .opacity(unlocked ? 1 : 0.35)
            .task(id: shown) {
                unlocked = false
                guard shown else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { unlocked = true }
            }
    }
}

/// Springs a view up into place, each `order` a beat after the last.
/// A slow, gentle throb with a warm glow, for the New Best title.
private struct BestPulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool

    func body(content: Content) -> some View {
        content
            .phaseAnimator([false, true]) { view, big in
                view
                    .scaleEffect(active && !reduceMotion && big ? 1.08 : 1)
                    .shadow(color: active ? Color.orange.opacity(big ? 0.5 : 0.25) : .clear, radius: big ? 12 : 5)
            } animation: { _ in
                .easeInOut(duration: 0.8)
            }
    }
}

private struct PopIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let shown: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : 0.8)
            .offset(y: shown || reduceMotion ? 0 : 24)
            .opacity(shown ? 1 : 0)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.25)
                    : .spring(response: 0.4, dampingFraction: 0.65).delay(Double(order) * 0.08),
                value: shown
            )
    }
}

/// Counts through whole numbers when its value is animated.
private struct CountingNumber: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int(value.rounded()).formatted())
    }
}

private struct ResumeButton: View {
    let price: RingEconomy.ResumePrice
    let balance: Int
    var isEnabled: Bool = true
    /// On a map level: no third star after a resume.
    var losesStar = false
    let action: () -> Void

    /// Pale tint of the currency, bordered in its full colour; both greyer when out of reach.
    private var fill: Color {
        if price.usesRings {
            return isEnabled ? Color(red: 1.0, green: 0.96, blue: 0.80) : Color(red: 0.96, green: 0.94, blue: 0.88)
        }
        return isEnabled ? Color(red: 0.95, green: 0.89, blue: 1.0) : Color(red: 0.93, green: 0.91, blue: 0.96)
    }

    private var edge: Color {
        if price.usesRings {
            return isEnabled ? RingStyle.gold : Color(red: 0.87, green: 0.82, blue: 0.64)
        }
        return isEnabled ? Color(red: 0.54, green: 0.16, blue: 0.86) : Color(red: 0.78, green: 0.71, blue: 0.87)
    }

    private var ink: Color {
        price.usesRings ? Color(red: 0.42, green: 0.25, blue: 0.0) : Color(red: 0.30, green: 0.05, blue: 0.52)
    }

    private func amount(_ count: Int) -> String {
        "\(count.formatted()) " + (price.usesRings ? "ring" : "gem") + (count == 1 ? "" : "s")
    }

    private var shortfall: String {
        let missing = max(1, price.cost - balance)
        return "Need \(missing.formatted()) more " + (price.usesRings ? "ring" : "gem") + (missing == 1 ? "" : "s")
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                HStack(spacing: 8) {
                    Text("Resume")
                        .textCase(.uppercase)

                    Group {
                        if price.usesRings {
                            RingStyle.Icon(size: isEnabled ? 24 : 20)
                        } else {
                            GemStyle.Icon(size: isEnabled ? 24 : 20)
                        }
                    }
                    .opacity(isEnabled ? 1 : 0.6)

                    Text(price.cost.formatted())
                        .monospacedDigit()

                    if losesStar {
                        MenuIcon("star-lost", size: 26)
                            .padding(.leading, 6)
                    }
                }
                .font(.gameDisplay(16))

                if !isEnabled {
                    Text(shortfall)
                        .font(.gameLabel(15))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(ink.opacity(isEnabled ? 1 : 0.8))
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(GameKeyStyle(fill: fill, edge: edge))
        .disabled(!isEnabled)
        .accessibilityLabel("Resume for \(amount(price.cost))" + (losesStar ? ", rules out 3 stars" : "") + (isEnabled ? "" : ". \(shortfall)"))
    }
}

struct MenuButton: View {
    @Environment(\.appTheme) private var theme

    let title: String
    var style: MenuButtonStyle = .secondary
    var isEnabled: Bool = true
    /// Plain grey while disabled, instead of faded.
    var greysOut = false
    /// Bigger words make a taller key.
    var size: CGFloat = 16
    /// A heart goes with the tap: shown beside the word.
    var costsHeart = false
    let action: () -> Void

    private var isGrey: Bool { greysOut && !isEnabled }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(title)
                    .textCase(.uppercase)
                    .padding(.trailing, costsHeart ? 5 : 0)
                if costsHeart {
                    MenuIcon("heart", size: size + 8)
                    Text("1")
                }
            }
                .font(.gameDisplay(size))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isGrey && theme.isOutlined ? Color(hex: 0x4F566B) : isGrey ? theme.mutedText : style == .primary ? theme.primaryButtonText : theme.secondaryButtonText)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: size > 20 ? 64 : 54)
        }
        .buttonStyle(GameKeyStyle(
            fill: isGrey ? theme.game.keyOff : style == .primary ? theme.game.accent : theme.game.key,
            edge: isGrey ? theme.game.keyEdge : style == .primary ? theme.game.accentEdge : theme.game.keyEdge,
            depth: theme.isOutlined ? (size > 20 ? 8 : 6) : 5
        ))
        .opacity(isEnabled || greysOut ? 1 : 0.38)
        .disabled(!isEnabled)
        .accessibilityLabel(costsHeart ? "\(title), costs 1 heart, given back when you pass" : title)
    }
}

struct SettingsToggleRow: View {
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
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.controlLabel)
                Spacer()
                BallSwitch(isOn: isOn)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits([.isButton, .isToggle])
    }
}

/// A round block to stand on: its side, then its top.
private struct PodiumBlock: View {
    /// Light, main and dark.
    let tones: [Color]
    let hasBall: Bool

    var body: some View {
        Canvas { context, size in
            let tall: CGFloat = 24
            let foot = CGRect(x: 0, y: size.height - tall, width: size.width, height: tall)
            var side = Path(CGRect(x: 0, y: tall / 2, width: size.width, height: size.height - tall))
            side.addEllipse(in: foot)
            context.fill(side, with: .linearGradient(
                Gradient(stops: [.init(color: tones[0], location: 0), .init(color: tones[1], location: 0.45), .init(color: tones[2], location: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)
            ))
            let top = CGRect(x: 0, y: 0, width: size.width, height: tall)
            context.fill(Path(ellipseIn: top), with: .color(MenuInk.rim))
            context.fill(Path(ellipseIn: top.insetBy(dx: 1.5, dy: 1.5)), with: .linearGradient(
                Gradient(colors: [tones[1], tones[0]]), startPoint: .zero, endPoint: CGPoint(x: 0, y: tall)
            ))
            if hasBall {
                context.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 15, y: 9, width: 30, height: 8)), with: .color(Color(hex: 0x14103C).opacity(0.22)))
            }
        }
    }
}

/// One of Practice's choices: tap anywhere on it.
private struct PracticeTile: View {
    @Environment(\.appTheme) private var theme

    let title: String
    var icon = ""
    /// A bar, drawn as in a run, in place of the icon.
    var bar: BarKind?
    /// How the bar stands: open, for sale or locked.
    var access = PracticeBars.Access.title
    var onBuy: () -> Void = {}
    var badge: String?
    @Binding var isOn: Bool

    private var isLocked: Bool { !access.isOpen }
    private var showsOn: Bool { isOn && !isLocked }
    private var isNight: Bool { !theme.isLight }

    var body: some View {
        Button {
            if isLocked { onBuy() } else { isOn.toggle() }
            Haptics.ui()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    picture
                        .overlay(alignment: .bottomTrailing) {
                            if let badge {
                                Text(badge)
                                    .font(.system(size: 11, weight: .black))
                                    .textCase(.uppercase)
                                    .foregroundStyle(MenuInk.text)
                                    .fixedSize()
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background { Capsule().fill(.white) }
                                    .overlay { Capsule().strokeBorder(theme.game.keyEdge, lineWidth: 1) }
                                    .offset(x: 22, y: 3)
                            }
                        }
                    Spacer(minLength: 0)
                    switch access {
                    case .title, .gems:
                        BallSwitch(isOn: isOn)
                    case .price(let price):
                        HStack(spacing: 3) {
                            MenuIcon("home-gem", size: 18)
                            Text("\(price)")
                                .font(.gameLabel(15))
                                .foregroundStyle(theme.game.onAccent)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background { Capsule().fill(theme.game.accent) }
                    case .locked:
                        Image(systemName: "lock.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(theme.mutedText)
                            .padding(.trailing, 4)
                    }
                }
                Text(title)
                    .font(.gameLabel(15))
                    .foregroundStyle(access == .locked ? theme.mutedText : theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let status {
                    HStack(spacing: 4) {
                        if access.isOpen {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: isNight ? 0x7DDC6E : 0x23853A))
                        }
                        Text(status).foregroundStyle(theme.mutedText)
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 11)
        }
        .buttonStyle(GameKeyStyle(
            fill: showsOn ? Color(hex: isNight ? 0x2F5FA8 : 0xD9F3FF) : theme.game.card ?? theme.game.key,
            edge: showsOn ? Color(hex: isNight ? 0x4F8AD8 : 0x86CDEE) : theme.game.cardEdge ?? theme.game.keyEdge,
            depth: 6
        ))
        .disabled(access == .locked)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
        .accessibilityAddTraits(isLocked ? .isButton : [.isButton, .isToggle])
    }

    /// Under a bar's name: what opened it, or what will.
    private var status: String? {
        guard let bar else { return nil }
        switch access {
        case .title: return "Unlocked · \(bar.title.name)"
        case .gems: return "Unlocked with gems"
        case .price: return "Or free at \(bar.title.name)"
        case .locked: return "Opens at \(bar.title.name)"
        }
    }

    private var spoken: String {
        if case .price(let price) = access { return "Locked. Unlock for \(price) gems. \(status ?? "")" }
        if isLocked { return "Locked. \(status ?? "")" }
        return [isOn ? "On" : "Off", status].compactMap { $0 }.joined(separator: ". ")
    }

    @ViewBuilder private var picture: some View {
        if let bar {
            BarSwatch(kind: bar)
                .frame(height: 38)
                .opacity(access == .locked ? 0.45 : 1)
        } else {
            MenuIcon(icon, size: 38)
        }
    }
}

private struct SettingsVolumeRow: View {
    @Environment(\.appTheme) private var theme

    let title: String
    @Binding var volume: Double
    /// Above 1 is louder than the original.
    var range: ClosedRange<Double> = 0...1
    /// Called when the slider is let go, to play a sample.
    var onRelease: () -> Void = {}

    private var percent: Int { Int((volume * 100).rounded()) }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(percent)%")
                    .font(.gameLabel(14))
                    .monospacedDigit()
            }
            .foregroundStyle(theme.controlLabel)
            .accessibilityHidden(true)

            BallSlider(value: $volume, range: range, step: 0.05) { editing in
                if !editing { onRelease() }
            }
            .accessibilityLabel(title)
            .accessibilityValue("\(percent)%")
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }
}

/// A title over a row of chips, one per choice.
private struct SettingsChoiceRow<Choice: Hashable>: View {
    @Environment(\.appTheme) private var theme

    let title: String
    let choices: [Choice]
    let label: (Choice) -> String
    @Binding var selection: Choice
    var chipHeight: CGFloat = 44
    /// Small text under the chips.
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.gameDisplay(16))
                .foregroundStyle(theme.controlLabel)

            HStack(spacing: 6) {
                ForEach(choices, id: \.self) { choice in
                    Button {
                        guard selection != choice else { return }
                        selection = choice
                        Haptics.ui()
                    } label: {
                        GameChip(text: label(choice), selected: selection == choice, height: chipHeight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == choice ? .isSelected : [])
                }
            }

            if let note {
                Text(note)
                    .font(.gameLabel(11))
                    .foregroundStyle(theme.mutedText)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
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
                .animation(.linear(duration: 0.1), value: remaining)

            MagnetStyle.Icon(size: 18)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Magnet \(Int(ceil(remaining))) seconds")
    }
}

/// One ball for each life, the one in play included. Lost ones leave a faint ball, up to the three a run starts with.
private struct LivesRow: View {
    let lives: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(lives, Lives.start), id: \.self) { i in
                Image(uiImage: BallStyle.image(BallStyle.orange))
                    .resizable()
                    .frame(width: 13, height: 13)
                    .opacity(i < lives ? 1 : 0.2)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(.white.opacity(0.9), in: Capsule())
        .padding(.leading, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lives == 1 ? "1 life" : "\(lives) lives")
    }
}

private struct ShieldTimerBadge: View {
    let remaining: TimeInterval

    private var ringColor: Color { Color(red: 0.07, green: 0.52, blue: 0.22) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.22), lineWidth: 3)
                .frame(width: 36, height: 36)

            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, remaining / Lives.shieldSeconds))))
                .stroke(ringColor, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                .frame(width: 36, height: 36)
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.1), value: remaining)

            ShieldStyle.Icon(size: 22)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Shield \(Int(ceil(remaining))) seconds")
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
                .animation(.linear(duration: 0.1), value: remaining)

            SlowdownStyle.Icon(size: 18)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Slowdown \(Int(ceil(remaining))) seconds")
    }
}
