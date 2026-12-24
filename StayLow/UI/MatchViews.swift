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

/// A small trophy for the top three, on a corner of the avatar.
struct TrophyBadge: View {
    @Environment(\.appTheme) private var theme
    let place: Int

    private var colors: [Color]? {
        switch place {
        case 1: return [Color(red: 1, green: 0.86, blue: 0.3), Color(red: 0.93, green: 0.62, blue: 0.08)]
        case 2: return [Color(red: 0.76, green: 0.78, blue: 0.82), Color(red: 0.54, green: 0.57, blue: 0.63)]
        case 3: return [Color(red: 0.93, green: 0.62, blue: 0.38), Color(red: 0.66, green: 0.38, blue: 0.18)]
        default: return nil
        }
    }

    var body: some View {
        if let colors {
            Image(systemName: "trophy.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 22)
                .background {
                    Circle().fill(theme.game.key)
                    Circle().strokeBorder(theme.divider, lineWidth: 1)
                }
                .accessibilityHidden(true)
        }
    }
}

/// In a match: the other players' live scores, Sprint 60's time left and connection
/// trouble (#50).
struct MatchHUDChip: View {
    @ObservedObject var match: NearbyMatch
    let mode: MatchMode
    let elapsed: TimeInterval
    /// Race Sprints: this player's rings or bars.
    var myProgress: Int = 0
    /// Tag Team: this player's score, for the team total.
    var myScore: Int = 0

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        HStack(spacing: 10) {
            if mode == .tagTeam, !match.reconnecting {
                teamScores
            }
            if let target = mode.target {
                Text("\(min(myProgress, target))/\(target) \(mode.progressUnit)")
                    .font(.gameLabel(14))
                    .monospacedDigit()
                    .foregroundStyle(game.accentInk)
                    .accessibilityLabel("You: \(myProgress) of \(target) \(mode.progressUnit)")
                Rectangle().fill(theme.divider).frame(width: 1, height: 16)
            }
            if let limit = mode.timeLimit {
                Text(timeText(max(0, limit - elapsed)))
                    .font(.gameLabel(14))
                    .monospacedDigit()
                    .foregroundStyle(limit - elapsed < 10 ? game.flame : theme.controlLabel)
                Rectangle().fill(theme.divider).frame(width: 1, height: 16)
            }
            if match.reconnecting {
                Text("Reconnecting…")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.flame)
            } else if mode == .tagDuo, let partner = match.partner {
                // Two players together: the partner, never "vs", and no team score.
                if match.bothInBonus {
                    Text("×1.2")
                        .font(.gameLabel(12))
                        .foregroundStyle(game.gold)
                        .accessibilityLabel("Points times 1.2")
                    Rectangle().fill(theme.divider).frame(width: 1, height: 16)
                }
                PlayerDot(colorIndex: partner.colorIndex)
                Text(partnerStatus(partner))
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(partner.alive && partner.rescue == nil ? theme.mutedText : game.flame)
                    .lineLimit(1)
            } else if mode.isTeam {
                EmptyView()
            } else if match.opponents.count == 1, let them = match.opponents.first {
                PlayerDot(colorIndex: them.colorIndex)
                Text(status(them))
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(them.alive ? theme.mutedText : game.accentInk)
                    .lineLimit(1)
                score(them)
            } else {
                ForEach(match.opponents) { player in
                    HStack(spacing: 5) {
                        PlayerDot(colorIndex: player.colorIndex)
                        score(player)
                    }
                    .opacity(player.alive && player.rescue == nil ? 1 : 0.45)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(player.name), \(shown(player))\(player.alive ? "" : ", out")")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(game.key.opacity(0.92)))
        .accessibilityElement(children: .combine)
    }

    private func shown(_ player: NearbyMatch.Opponent) -> String {
        mode.shown(score: player.score, progress: player.progress)
    }

    /// Tag Team: both team scores, with ×1.2 while both partners are in.
    private var teamScores: some View {
        let ours = myScore + (match.partner?.score ?? 0)
        let theirs = match.opponents.filter { $0.team != match.myTeam }.map(\.score).reduce(0, +)
        return HStack(spacing: 8) {
            Text("Team \(ours.formatted())")
                .font(.gameLabel(14))
                .monospacedDigit()
                .foregroundStyle(game.accentInk)
            if match.bothInBonus {
                Text("×1.2")
                    .font(.gameLabel(12))
                    .foregroundStyle(game.gold)
            }
            if mode == .tagTeam {
                Rectangle().fill(theme.divider).frame(width: 1, height: 16)
                Text("Them \(theirs.formatted())")
                    .font(.gameLabel(14))
                    .monospacedDigit()
                    .foregroundStyle(theme.controlLabel)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your team \(ours), the other team \(theirs)\(match.bothInBonus ? ", points times 1.2" : "")")
    }

    private func score(_ player: NearbyMatch.Opponent) -> some View {
        Text(shown(player))
            .font(.gameLabel(14))
            .monospacedDigit()
            .foregroundStyle(theme.controlLabel)
    }

    /// 2-player Tag Team: how the partner is doing.
    private func partnerStatus(_ partner: NearbyMatch.Opponent) -> String {
        if partner.gone { return "\(partner.name) left" }
        if partner.rescue != nil { return "\(partner.name) is down" }
        if !partner.alive { return "\(partner.name) is out" }
        return "With \(partner.name)"
    }

    private func status(_ player: NearbyMatch.Opponent) -> String {
        if player.gone { return "\(player.name) left" }
        if player.rescue != nil { return "\(player.name) is down!" }
        if !player.alive {
            if player.result?.finished == true {
                return mode.group == .survive ? "\(player.name) wins!" : "\(player.name) finished!"
            }
            return mode.group == .survive ? "\(player.name) is out!" : "\(player.name) done"
        }
        return "vs \(player.name)"
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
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
        let detail: String
        /// Score, or rings / bars in a race.
        let value: String
    }

    var body: some View {
        VStack(spacing: 18) {
            if match.cancelled {
                cancelledCard
            } else if let outcome = match.outcome {
                results(outcome)
            } else {
                waitingForOthers
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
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

    // MARK: - Waiting

    private var waitingForOthers: some View {
        VStack(spacing: 16) {
            GameTitle(text: waitingTitle, size: 30)
            Text(waitingText)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.softText)
                .multilineTextAlignment(.center)

            scoreCard(
                [Row(id: "me", place: nil, name: "You", colorIndex: nil, detail: myDetail, value: mode.shown(score: myScore, progress: match.myResult?.progress ?? 0))]
                    + match.opponents.map { player in
                        Row(
                            id: player.id,
                            place: nil,
                            name: player.name,
                            colorIndex: player.colorIndex,
                            detail: liveDetail(player),
                            value: mode.shown(score: player.score, progress: player.progress)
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
        if let result = player.result { return timeText(result.elapsed) }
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

    private var myDetail: String {
        timeText(myElapsed)
    }

    private var timeUp: Bool {
        guard let limit = mode.timeLimit else { return false }
        return myElapsed >= limit - 0.01
    }

    // MARK: - Results

    private func results(_ outcome: MatchOutcome) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                GameTitle(text: headline(outcome), size: 34, color: outcome == .win ? game.accent : nil)
                Text(mode.title)
                    .font(.gameLabel(12))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
            }

            scoreCard(rankedRows)

            if mode.isTeam {
                Text(teamSummary)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 34)
                .background { Capsule().fill(game.key) }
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

    /// Everyone, best first; every phone ranks the same way.
    private var rankedRows: [Row] {
        let me = match.myResult ?? MatchRunResult(score: myScore, elapsed: myElapsed, atBottom: false)
        var entries: [(id: String, name: String, colorIndex: Int?, result: MatchRunResult)] = [
            ("me", "You", nil, me),
        ]
        for player in match.opponents {
            let result = player.result ?? MatchRunResult(score: player.score, elapsed: 0, atBottom: false, forfeit: true)
            entries.append((player.id, player.name, player.colorIndex, result))
        }
        // Tag Team: places by team, the team on each line.
        func team(_ entry: (id: String, name: String, colorIndex: Int?, result: MatchRunResult)) -> Int {
            entry.id == "me" ? match.myTeam : MatchRules.team(ofIndex: entry.colorIndex ?? 0, mode: mode)
        }
        let rows = entries.enumerated().map { index, entry in
            let others = entries.enumerated().filter { $0.offset != index }.map(\.element.result)
            var place = MatchRules.place(mode: mode, of: entry.result, among: others)
            var detail = resultDetail(entry.result)
            if mode == .tagTeam {
                let mine = team(entry)
                let us = entries.filter { team($0) == mine }.map(\.result)
                let them = entries.filter { team($0) != mine }.map(\.result)
                place = MatchRules.teamOutcome(us: us, them: them) == .lose ? 2 : 1
                detail = "Team \(mine + 1) · \(detail)"
            }
            return Row(
                id: entry.id,
                place: place,
                name: entry.name,
                colorIndex: entry.colorIndex,
                detail: detail,
                value: mode.shown(score: entry.result.score, progress: entry.result.progress)
            )
        }
        return rows.sorted { a, b in
            let pa = a.place ?? 0
            let pb = b.place ?? 0
            if pa != pb { return pa < pb }
            return a.id == "me" && b.id != "me"
        }
    }

    /// Tag Team: both team scores and the rescues this team made.
    private var teamSummary: String {
        let myTeamScore = (match.myResult?.score ?? myScore)
            + match.opponents.filter { $0.team == match.myTeam }.map { $0.result?.score ?? $0.score }.reduce(0, +)
        let theirScore = match.opponents.filter { $0.team != match.myTeam }.map { $0.result?.score ?? $0.score }.reduce(0, +)
        let rescues = match.teamRescues == 1 ? "1 rescue" : "\(match.teamRescues) rescues"
        if mode == .tagDuo {
            let lasted = ([match.myResult?.elapsed ?? myElapsed] + match.opponents.compactMap { $0.result?.elapsed }).max() ?? 0
            return "Team score \(myTeamScore.formatted()) · Lasted \(timeText(lasted)) · \(rescues)"
        }
        return "Your team \(myTeamScore.formatted()) · Them \(theirScore.formatted()) · \(rescues)"
    }

    private var gemsNote: String {
        var reasons: [String] = []
        if match.gemsWon - match.teamGemsWon - match.rescueGemsWon > 0 { reasons.append("the win") }
        if match.rescueGemsWon > 0 { reasons.append("rescues") }
        if match.teamGemsWon > 0 { reasons.append("team score") }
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

    private func headline(_ outcome: MatchOutcome) -> String {
        switch outcome {
        case .win: return mode == .tagTeam ? "Your Team Wins!" : "You Win!"
        case .draw: return mode == .tagDuo ? "Game Over" : "Draw"
        case .lose:
            if mode == .tagTeam { return "Your Team Lost" }
            return match.opponents.count > 1 ? ordinal(match.place) + " Place" : "You Lose"
        }
    }

    private func ordinal(_ place: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: place)) ?? "\(place)"
    }

    private func resultDetail(_ result: MatchRunResult) -> String {
        if result.forfeit { return "Left" }
        return timeText(result.elapsed)
    }

    private func scoreCard(_ rows: [Row]) -> some View {
        let anyMenu = rows.contains { $0.id != "me" && match.profileID(of: $0.id) != nil }
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Rectangle().fill(theme.divider).frame(height: 1)
                }
                HStack(spacing: 0) {
                    playerLine(row)
                    if row.id != "me", let id = match.profileID(of: row.id) {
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
                .frame(minHeight: 66)
                .background { if row.id == "me" { game.accent.opacity(0.14) } }
            }
        }
        .background { game.key }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Avatar with a trophy (before the places are known, their ball), then the place and time
    /// under the name, so the score always has its own room.
    private func playerLine(_ row: Row) -> some View {
        let isMe = row.id == "me"
        let avatar = isMe ? (profile.needsProfile ? nil : profile.me?.avatar) : match.members.first { $0.id == row.id }?.avatar
        let name = isMe ? match.displayName : row.name
        return HStack(spacing: 13) {
            AvatarView(avatar: avatar, name: name, size: 42)
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if let place = row.place {
                            TrophyBadge(place: place)
                        } else if let colorIndex = isMe ? match.myIndex : row.colorIndex {
                            NumberedBall(colorIndex: colorIndex, number: nil, isMe: isMe, size: 18)
                        }
                    }
                    .offset(x: 6, y: 4)
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                // One text, so it shrinks as a whole.
                Group {
                    if let place = row.place {
                        Text(ordinal(place))
                            .fontWeight(.heavy)
                            .foregroundStyle(place == 1 ? game.accentInk : theme.mutedText)
                            + Text(" · \(row.detail)")
                    } else {
                        Text(row.detail)
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(theme.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            }
            // On the narrowest phones a huge score gets smaller before the name and time go.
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
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds)
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

/// A question from another player, in the middle of the screen: a game invite or a friend request.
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

    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                AvatarView(avatar: avatar, name: name, size: 76)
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
