import SwiftUI

/// A player's ball colour in Play Nearby.
struct PlayerDot: View {
    let colorIndex: Int
    var size: CGFloat = 12

    var body: some View {
        Circle()
            .fill(Color(uiColor: BallStyle.playerColor(colorIndex)))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A player's ball, numbered: place in the team on the team list (captain is 1), finishing
/// place on the results. No number while places aren't known yet.
struct NumberedBall: View {
    let colorIndex: Int
    let number: Int?
    /// Your own ball: orange, as in play, not another player's colour.
    var isMe = false
    var size: CGFloat = 26

    var body: some View {
        let color = Color(uiColor: isMe ? BallStyle.ownStartColor : BallStyle.playerColor(colorIndex))
        ZStack {
            Circle().fill(color)
            // A soft shine, like the ball in play.
            Circle().fill(
                RadialGradient(
                    colors: [.white.opacity(0.45), .clear],
                    center: UnitPoint(x: 0.32, y: 0.28),
                    startRadius: 0,
                    endRadius: size * 0.55
                )
            )
            Circle().strokeBorder(.black.opacity(0.18), lineWidth: 1)
            if let number {
            Text("\(number)")
                .font(.system(size: size * 0.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 1, y: 0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The cup for a place: gold, silver or bronze with its number, and just the number after that.
struct PlaceTrophy: View {
    @Environment(\.appTheme) private var theme
    let place: Int
    var size: CGFloat = 26

    private var colors: [Color]? {
        switch place {
        case 1: return [Color(red: 1, green: 0.82, blue: 0.24), Color(red: 0.90, green: 0.56, blue: 0.04)]
        case 2: return [Color(red: 0.74, green: 0.77, blue: 0.82), Color(red: 0.48, green: 0.52, blue: 0.59)]
        case 3: return [Color(red: 0.90, green: 0.58, blue: 0.34), Color(red: 0.62, green: 0.34, blue: 0.15)]
        default: return nil
        }
    }

    var body: some View {
        Group {
            if let colors {
                Image(systemName: "trophy.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) {
                        Text("\(place)")
                            .font(.system(size: size * 0.42, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.top, size * 0.07)
                    }
            } else {
                Text("\(place)")
                    .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
                    .foregroundStyle(theme.mutedText)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// In a match: everyone's name and the number this game is about, up to two lines on each
/// side. You are first on the left; in 2 v 2 your team is on the left. In the middle: the time
/// left, ×1.2 while both partners are in, and connection trouble.
struct MatchHUD: View {
    @ObservedObject var match: NearbyMatch
    let mode: MatchMode
    let elapsed: TimeInterval
    /// Race Sprints: this player's rings or bars.
    var myProgress: Int = 0
    var myScore: Int = 0

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    private struct Entry: Identifiable {
        let id: String
        let name: String
        let colorIndex: Int
        var isMe = false
        let value: String
        /// Out, down or gone: dimmed.
        let isIn: Bool
        let spoken: String
    }

    var body: some View {
        let (left, right) = sides
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                column(left)
                    .frame(maxWidth: .infinity, alignment: .leading)
                middle
                column(right)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if match.reconnecting {
                Text("Reconnecting…")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.flame)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(game.key.opacity(0.92)))
            }
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var middle: some View {
        if let limit = mode.timeLimit {
            Text(timeText(max(0, limit - elapsed)))
                .font(.gameLabel(15))
                .monospacedDigit()
                .foregroundStyle(limit - elapsed < 10 ? game.flame : theme.controlLabel)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(game.key.opacity(0.92)))
                .accessibilityLabel("Time left, \(timeText(max(0, limit - elapsed)))")
        } else if match.bothInBonus {
            Text("×1.2")
                .font(.gameLabel(12))
                .foregroundStyle(game.gold)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(game.key.opacity(0.92)))
                .accessibilityLabel("Points times 1.2")
        }
    }

    private func column(_ entries: [Entry]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(entries) { entry in
                HStack(spacing: 5) {
                    NumberedBall(colorIndex: entry.colorIndex, number: nil, isMe: entry.isMe, size: 11)
                    Text(entry.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(entry.value)
                        .font(.gameLabel(13))
                        .monospacedDigit()
                        .foregroundStyle(entry.isMe ? game.accentInk : theme.controlLabel)
                        .lineLimit(1)
                        .fixedSize()
                }
                .opacity(entry.isIn ? 1 : 0.5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(entry.spoken)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: 136)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(game.key.opacity(0.5)))
    }

    private var sides: ([Entry], [Entry]) {
        let me = Entry(
            id: "me", name: "You", colorIndex: match.myIndex, isMe: true,
            value: value(score: myScore, progress: myProgress, isIn: isMeIn, isDown: match.myRescue != nil, left: false, lasted: match.myResult?.elapsed),
            isIn: isMeIn,
            spoken: "You, \(value(score: myScore, progress: myProgress, isIn: isMeIn, isDown: match.myRescue != nil, left: false, lasted: match.myResult?.elapsed))"
        )
        let others = match.opponents.map { player in
            let isIn = player.alive && player.rescue == nil && !player.gone
            let shown = value(score: player.score, progress: player.progress, isIn: isIn, isDown: player.rescue != nil, left: player.gone, lasted: player.result?.elapsed)
            return Entry(id: player.id, name: player.name, colorIndex: player.colorIndex, value: shown, isIn: isIn,
                         spoken: "\(player.name), \(shown)\(isIn || player.gone || player.rescue != nil ? "" : ", out")")
        }
        if mode == .tagTeam {
            let mine = Set(match.opponents.filter { $0.team == match.myTeam }.map(\.id))
            return ([me] + others.filter { mine.contains($0.id) }, others.filter { !mine.contains($0.id) })
        }
        let all = [me] + others
        let half = (all.count + 1) / 2
        return (Array(all.prefix(half)), Array(all.dropFirst(half)))
    }

    private var isMeIn: Bool { match.myResult == nil && match.myRescue == nil }

    private func value(score: Int, progress: Int, isIn: Bool, isDown: Bool, left: Bool, lasted: TimeInterval?) -> String {
        if left { return "Left" }
        if isDown { return "Down" }
        guard mode.measure == .time else {
            // "10,000/10K" is too long here.
            return mode.measure == .score ? (mode.target == nil ? score : progress).formatted() : mode.shown(score: score, progress: progress)
        }
        if let lasted { return MatchVerdict.clock(lasted) }
        // This phone's clock stops when its own run does.
        return isMeIn ? MatchVerdict.clock(elapsed) : (isIn ? "Still in" : "Out")
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

/// In a match: shows or hides the other players' balls on this phone.
struct OthersBallsButton: View {
    @ObservedObject var match: NearbyMatch
    @Environment(\.appTheme) private var theme

    var body: some View {
        let shown = match.showsOthers
        Button {
            Haptics.ui()
            match.showsOthers.toggle()
        } label: {
            ZStack {
                Group {
                    if shown {
                        Circle().fill(theme.game.sky)
                    } else {
                        Circle().strokeBorder(theme.mutedText, style: StrokeStyle(lineWidth: 1.6, dash: [2.8, 2.2]))
                    }
                }
                .frame(width: 15, height: 15)
                .offset(x: 5.5, y: -4)
                Circle()
                    .fill(Color(uiColor: BallStyle.ownStartColor))
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(theme.game.key).padding(-1.8))
                    .offset(x: -4, y: 3)
            }
            .frame(width: 40, height: 38)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 13, depth: 3))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(shown ? "Hide other players’ balls" : "Show other players’ balls")
    }
}

/// Watching the others after going out: what's left, and the panel again.
struct WatchingBar: View {
    @ObservedObject var match: NearbyMatch

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "eye.fill")
                .foregroundStyle(theme.mutedText)
                .accessibilityHidden(true)
            Text(text)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                Haptics.ui()
                match.stopWatching()
            } label: {
                Text("Options")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(game.accent))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows Watch, Lobby and Exit")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(Capsule().fill(game.key.opacity(0.95)))
        .padding(.horizontal, 20)
    }

    private var text: String {
        let left = match.playersStillIn.count
        if left == 0 { return "Finishing…" }
        if left == 1, let player = match.playersStillIn.first {
            return "Watching \(player.name)"
        }
        return "Watching · \(left) still in"
    }
}

/// An attack is about to hit.
struct AttackWarning: View {
    let attack: MatchAttack

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text("\(attack.title) incoming!")
                .font(.gameLabel(15))
                .tracking(0.3)
                .textCase(.uppercase)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(theme.game.flame))
        .accessibilityElement(children: .combine)
    }
}

/// Replaces Game Over in a match: waiting for the others, then the result,
/// Rematch and Leave (#50).
struct MatchPanel: View {
    @ObservedObject var match: NearbyMatch
    let mode: MatchMode
    let myScore: Int
    let myElapsed: TimeInterval
    /// Exit: out of the match, back to Home.
    let onExit: () -> Void

    @Environment(\.appTheme) private var theme
    @ObservedObject private var profile = PlayerProfile.shared
    @State private var adding: SafetyPerson?
    @State private var reporting: SafetyPerson?
    @State private var blocking: SafetyPerson?

    private var game: GamePalette { theme.game }

    /// One line of the score card.
    private struct Row: Identifiable {
        let id: String
        let place: Int?
        let name: String
        let colorIndex: Int?
        let detail: String?
        /// The one number this game is about: time, score, rings or bars.
        let value: String
    }

    var body: some View {
        // Four players on a small phone: it scrolls rather than squeeze.
        ViewThatFits(in: .vertical) {
            content
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.panelFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(theme.panelStroke, lineWidth: 2)
                }
                .shadow(color: theme.panelShadow, radius: 24, y: 10)
        }
        // Who's a friend already, for the "…" menus.
        .task(id: match.profileIDs) {
            if !match.profileIDs.isEmpty { await profile.loadFriends() }
        }
        .playerSafetyAlerts(
            adding: $adding,
            reporting: $reporting,
            blocking: $blocking,
            blockNote: match.isHost ? "They'll be taken off your team." : "You'll leave this team.",
            report: { person, reason in await profile.report(person.id, for: reason) },
            block: { person in
                guard await profile.block(person.id) else { return false }
                let leaves = !match.isHost && match.members.contains { match.playerIDs[$0.id] == person.id }
                match.partWays(with: person.id)
                // Off the team, so there's no match to go back to.
                if leaves { onExit() }
                return true
            }
        )
    }

    private var content: some View {
        Group {
            if match.cancelled {
                cancelledCard
            } else if let outcome = match.outcome {
                results(outcome)
            } else {
                waitingForOthers
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 22)
    }

    // MARK: - Waiting

    private var waitingForOthers: some View {
        VStack(spacing: 16) {
            GameTitle(text: waitingTitle, size: 30)
            Text(waitingText)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.softText)
                .multilineTextAlignment(.center)

            scoreCard(
                [Row(id: "me", place: nil, name: "You", colorIndex: nil, detail: "Out", value: liveValue(myScore, match.myResult?.progress ?? 0, myElapsed))]
                    + match.opponents.map { player in
                        Row(
                            id: player.id,
                            place: nil,
                            name: player.name,
                            colorIndex: player.colorIndex,
                            detail: liveDetail(player),
                            value: liveValue(player.score, player.progress, player.result?.elapsed)
                        )
                    }
            )

            ProgressView()
                .tint(theme.mutedText)

            MenuButton(title: "Watch", style: .primary) {
                Haptics.ui()
                match.watch()
            }
            .accessibilityHint("Keeps watching the players still in")
            HStack(spacing: 12) {
                MenuButton(title: "Lobby") {
                    Haptics.ui()
                    match.openLobby()
                }
                .accessibilityHint("Multiplayer, while the match goes on")
                MenuButton(title: "Exit") {
                    Haptics.ui()
                    onExit()
                }
                .accessibilityHint("Leaves the match for the main screen")
            }
        }
    }

    private var waitingText: String {
        let playing = match.opponents.filter { $0.result == nil }
        if mode == .survive, playing.isEmpty {
            return "Finishing…"
        }
        if playing.count == 1, let player = playing.first {
            return "\(player.name) is still playing."
        }
        return "\(playing.count) players are still playing."
    }

    private func liveDetail(_ player: NearbyMatch.Opponent) -> String {
        if player.gone { return "Left" }
        if player.result != nil { return "Out" }
        return match.reconnecting ? "Reconnecting…" : "Playing"
    }

    private var waitingTitle: String {
        if match.myResult?.finished == true {
            return mode.group == .survive ? "Last One Standing!" : "Finished!"
        }
        if mode.target != nil, match.opponents.contains(where: { $0.result?.finished == true }) {
            return "Race Over"
        }
        return timeUp ? "Time's Up" : "You're Out"
    }

    /// While others play on: the game's number so far. A time only counts once it has stopped.
    private func liveValue(_ score: Int, _ progress: Int, _ elapsed: TimeInterval?) -> String {
        guard mode.measure == .time else { return mode.shown(score: score, progress: progress) }
        return elapsed.map(MatchVerdict.clock) ?? "–"
    }

    private var timeUp: Bool {
        guard let limit = mode.timeLimit else { return false }
        return myElapsed >= limit - 0.01
    }

    // MARK: - Results

    private func results(_ outcome: MatchOutcome) -> some View {
        let runs = match.runs(mode: mode)
        let verdict = MatchVerdict(mode: mode, players: runs)
        return VStack(spacing: 13) {
            VStack(spacing: 4) {
                if let place = verdict.lines.first?.place, place <= 3 {
                    PlaceTrophy(place: place, size: 56)
                        .padding(.bottom, 2)
                }
                GameTitle(text: headline(outcome, verdict), size: 34, color: outcome == .win ? game.accentInk : nil)
                Text(mode.title)
                    .font(.gameLabel(12))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
            }

            reasonCard(verdict)

            scoreCard(rankedRows(verdict, runs))

            if mode.isTeam {
                Text(match.teamRescues == 1 ? "Your team made 1 rescue." : "Your team made \(match.teamRescues) rescues.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.softText)
                    .multilineTextAlignment(.center)
            }

            if match.gemsWon > 0 {
                HStack(spacing: 8) {
                    GemStyle.Icon(size: 18)
                        .accessibilityHidden(true)
                    Text(gemsNote)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(game.key) }
            }

            if match.winGemsMissed {
                Text("Clear \(MatchRules.winGemMinBars) bars to earn gems for a win.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.controlLabel.opacity(0.7))
                    .multilineTextAlignment(.center)
            }

            if let note = rematchNote {
                Text(note)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(match.canRematch ? game.accentInk : theme.mutedText)
                    .multilineTextAlignment(.center)
            }

            MenuButton(
                title: match.meWantsRematch ? "Waiting…" : "Rematch",
                style: .primary,
                isEnabled: match.canRematch && !match.meWantsRematch
            ) {
                Haptics.ui()
                match.requestRematch()
            }
            lobbyAndExit
        }
    }

    /// Lobby: back to Play Nearby. Exit: back to Home.
    private var lobbyAndExit: some View {
        HStack(spacing: 12) {
            MenuButton(title: "Lobby") {
                Haptics.ui()
                match.openLobby()
            }
            .accessibilityHint("Your team, as before the game")
            MenuButton(title: "Exit") {
                Haptics.ui()
                onExit()
            }
        }
    }

    private var cancelledCard: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Match Ended", size: 30)
            Text("The host left, so this match doesn't count.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.softText)
                .multilineTextAlignment(.center)
            lobbyAndExit
        }
    }

    /// Why it ended this way, so a winner with fewer rings makes sense.
    private func reasonCard(_ verdict: MatchVerdict) -> some View {
        VStack(spacing: 5) {
            Text(verdict.title)
                .font(.gameLabel(15))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.controlLabel)
            if !verdict.detail.isEmpty {
                Text(verdict.detail)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.softText)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// Best first; every phone ranks the same way.
    private func rankedRows(_ verdict: MatchVerdict, _ runs: [MatchVerdict.Player]) -> [Row] {
        let rows = zip(runs, verdict.lines).enumerated().map { i, pair in
            let (run, line) = pair
            let player = i == 0 ? nil : match.opponents[i - 1]
            return Row(
                id: player?.id ?? "me",
                place: line.place,
                name: run.name,
                colorIndex: player?.colorIndex,
                detail: mode == .tagTeam
                    ? ["Team \(run.team + 1)", line.status].compactMap { $0 }.joined(separator: " · ")
                    : line.status,
                value: line.value
            )
        }
        return rows.sorted { a, b in
            let pa = a.place ?? 0
            let pb = b.place ?? 0
            if pa != pb { return pa < pb }
            return a.id == "me" && b.id != "me"
        }
    }

    /// Tag Team: what the team's gems are for.
    private var teamScore: Int {
        let runs = match.runs(mode: mode)
        return runs.filter { $0.team == runs[0].team }.map(\.result.score).reduce(0, +)
    }

    private var gemsNote: String {
        var reasons: [String] = []
        if match.gemsWon - match.teamGemsWon - match.rescueGemsWon > 0 { reasons.append("the win") }
        if match.rescueGemsWon > 0 { reasons.append("rescues") }
        if match.teamGemsWon > 0 { reasons.append("a team score of \(teamScore.formatted())") }
        let total = match.gemsWon
        return "+\(total) \(total == 1 ? "gem" : "gems") for \(reasons.formatted(.list(type: .and)))"
    }

    private var rematchNote: String? {
        let staying = match.opponents.filter { !$0.gone }
        let gone = match.opponents.filter(\.gone)
        if !match.canRematch {
            if staying.isEmpty {
                return match.opponents.count == 1 ? "\(match.opponents[0].name) left the match." : "Everyone else left."
            }
            return "The host left the match."
        }
        let asking = staying.filter(\.wantsRematch).map(\.name)
        if !asking.isEmpty, !match.meWantsRematch {
            return "\(asking.formatted(.list(type: .and))) \(asking.count == 1 ? "wants" : "want") a rematch!"
        }
        if !gone.isEmpty {
            return "\(gone.map(\.name).formatted(.list(type: .and))) left."
        }
        return nil
    }

    private func headline(_ outcome: MatchOutcome, _ verdict: MatchVerdict) -> String {
        switch outcome {
        case .win: return mode == .tagTeam ? "Your Team Wins!" : "You Win!"
        case .draw: return mode == .tagDuo ? "Game Over" : "Draw"
        case .lose:
            if mode == .tagTeam { return "Your Team Lost" }
            return verdict.isLast ? "You Lose" : ordinal(match.place) + " Place"
        }
    }

    private func ordinal(_ place: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: place)) ?? "\(place)"
    }

    /// Whose "…" to show: not your own, and not a friend's (#107). Theirs is in the Friends list.
    private func menuID(_ row: Row) -> String? {
        guard row.id != "me", let id = match.profileID(of: row.id), profile.relation(with: id) != .friends else { return nil }
        return id
    }

    private func scoreCard(_ rows: [Row]) -> some View {
        let anyMenu = rows.contains { menuID($0) != nil }
        return VStack(spacing: 0) {
            HStack {
                Text("Player")
                Spacer()
                Text(mode.measure.title)
            }
            .font(.gameLabel(11))
            .tracking(0.3)
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
            .padding(.leading, 14)
            .padding(.trailing, anyMenu ? 40 : 14)
            .frame(minHeight: 30)
            .accessibilityHidden(true)
            Rectangle().fill(theme.divider).frame(height: 1)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Rectangle().fill(theme.divider).frame(height: 1)
                }
                HStack(spacing: 0) {
                    playerLine(row)
                    if let id = menuID(row) {
                        PlayerSafetyMenu(
                            person: SafetyPerson(id: id, name: row.name),
                            relation: profile.relation(with: id),
                            isOnline: match.playerIDs[row.id] != nil,
                            onAdd: { adding = $0 },
                            onReport: { reporting = $0 },
                            onBlock: { blocking = $0 }
                        )
                        .equatable()
                    } else if anyMenu {
                        // Keeps the scores in one column.
                        Color.clear.frame(width: 36, height: 1)
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, anyMenu ? 4 : 14)
                .frame(minHeight: 60)
                .background { if row.id == "me" { game.accent.opacity(0.14) } }
            }
        }
        .background { game.key }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Their cup, avatar (with their ball until the places are known) and name, then the game's number.
    private func playerLine(_ row: Row) -> some View {
        let isMe = row.id == "me"
        let avatar = isMe ? (profile.needsProfile ? nil : profile.me?.avatar) : match.members.first { $0.id == row.id }?.avatar
        let name = isMe ? match.displayName : row.name
        let detail = [row.place.map(ordinal), row.detail].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 10) {
            if let place = row.place {
                PlaceTrophy(place: place, size: 30)
            }
            AvatarView(avatar: avatar, name: name, size: 40)
                .overlay(alignment: .bottomTrailing) {
                    if row.place == nil, let colorIndex = isMe ? match.myIndex : row.colorIndex {
                        NumberedBall(colorIndex: colorIndex, number: nil, isMe: isMe, size: 18)
                            .offset(x: 6, y: 4)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(row.place == 1 ? game.accentInk : theme.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            // On the narrowest phones a huge score gets smaller before the name goes.
            .frame(minWidth: 56, maxWidth: .infinity, alignment: .leading)
            Text(row.value)
                .font(.gameLabel(19))
                .monospacedDigit()
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(mode.measure.title)
    }
}

/// A question in the middle of the screen: a game invite, a friend request, or one of our own.
struct AskPrompt: View {
    struct Choice: Identifiable {
        let title: String
        var isMain = false
        let action: () -> Void
        var id: String { title }

        init(_ title: String, isMain: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.isMain = isMain
            self.action = action
        }
    }

    let name: String
    let avatar: String?
    let title: String
    let detail: String
    let choices: [Choice]
    /// Our own question: a symbol in place of a player.
    var symbol: String?

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Group {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 44, weight: .heavy))
                            .foregroundStyle(game.accentInk)
                    } else {
                        AvatarView(avatar: avatar, name: name, size: 76)
                    }
                }
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.system(size: 15, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 12) {
                ForEach(choices.filter(\.isMain)) { button($0) }
                HStack(spacing: 10) {
                    ForEach(choices.filter { !$0.isMain }) { button($0) }
                }
            }
        }
        .padding(22)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(theme.panelFill)
                .shadow(color: theme.panelShadow, radius: 20, y: 8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func button(_ choice: Choice) -> some View {
        Button {
            Haptics.ui()
            choice.action()
        } label: {
            Text(choice.title)
                .font(.gameLabel(choice.isMain ? 17 : 14))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(choice.isMain ? game.onAccent : theme.controlLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: choice.isMain ? 52 : 44)
        }
        .buttonStyle(GameKeyStyle(fill: choice.isMain ? game.accent : game.key, edge: choice.isMain ? game.accentEdge : game.keyEdge, radius: 14, depth: 4))
    }
}

/// In a run: who asked, for a moment. Nothing to tap.
struct RunAlert: View {
    struct Ask: Identifiable, Equatable {
        let id: String
        let name: String
        let avatar: String?
        let text: String
    }

    let ask: Ask

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            AvatarView(avatar: ask.avatar, name: ask.name, size: 24)
            Text(ask.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
        }
        .padding(.leading, 4)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        // See-through: the ball can be behind it.
        .background(Capsule().fill(theme.panelFill.opacity(0.55)))
        .overlay(Capsule().strokeBorder(theme.game.gem.opacity(0.5), lineWidth: 1))
        // Clear of the pause button.
        .frame(maxWidth: 250)
        .accessibilityElement(children: .combine)
    }
}

/// What came of asking to join a team, at the top of any screen for a moment.
struct TopAlert: View {
    let text: String

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(theme.game.sky)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(theme.panelFill))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.game.sky.opacity(0.5), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        .frame(maxWidth: 340)
        .accessibilityElement(children: .combine)
    }
}

/// Tag Team: a heart that fills as the partner collects rings. Both partners see the same
/// heart (the downed phone's count); when it's full the downed player is back.
struct RescueBanner: View {
    @ObservedObject var match: NearbyMatch

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        if let state {
            HStack(spacing: 6) {
                RescueHeart(fraction: state.rescue.fraction, color: game.flame, empty: theme.divider)
                    .frame(width: 22, height: 20)
                Text("\(state.rescue.got)/\(state.rescue.need)")
                    .font(.gameLabel(14))
                    .monospacedDigit()
                    .foregroundStyle(theme.controlLabel)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(game.key.opacity(0.92)))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state.rescue.got)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(state.caption). \(state.rescue.got) of \(state.rescue.need) rings.")
        }
    }

    private var state: (rescue: NearbyMatch.Rescue, caption: String)? {
        guard let partner = match.partner else { return nil }
        if let rescue = match.myRescue {
            return (rescue, "You're down, \(partner.name) is collecting rings")
        }
        if let rescue = partner.rescue, match.myResult == nil {
            return (rescue, "Rescue \(partner.name), pick up rings")
        }
        return nil
    }
}

/// A heart filled from the bottom up.
struct RescueHeart: View {
    let fraction: Double
    let color: Color
    let empty: Color

    var body: some View {
        ZStack {
            Image(systemName: "heart.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(empty)
            Image(systemName: "heart.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(color)
                .mask {
                    GeometryReader { proxy in
                        Rectangle()
                            .frame(height: proxy.size.height * max(0, min(1, fraction)))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            Image(systemName: "heart")
                .resizable()
                .scaledToFit()
                .foregroundStyle(color)
        }
        .accessibilityHidden(true)
    }
}

/// Low Ground: in the top third, with the time left before you're out.
struct LowGroundWarning: View {
    let secondsLeft: TimeInterval

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down")
                .accessibilityHidden(true)
            Text("Get low! \(String(format: "%.1f", max(0, secondsLeft)))")
                .font(.gameLabel(15))
                .tracking(0.3)
                .textCase(.uppercase)
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(theme.game.flame))
        .accessibilityElement(children: .combine)
    }
}
