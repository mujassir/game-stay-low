import Foundation
import UIKit

/// Multiplayer over the internet. Codes and invite links go through the Stay Low relay
/// (#62): the captain opens a room for the code, friends join it, no sign-in needed. The match
/// itself runs exactly like Play Nearby: the captain hosts, the others talk only to the
/// captain, with the same messages (see `NearbyMatch`).
@MainActor
final class OnlineMatchmaker {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = OnlineMatchmaker()

    /// Not kept here: `NearbyMatch` makes its own matchmaker in tests.
    private weak var own: NearbyMatch?
    private var match: NearbyMatch { own ?? .shared }

    init(match: NearbyMatch? = nil) { own = match }

    // MARK: - Invite by code (WhatsApp, Messages, anything)

    /// Codes read like UYU-234: three letters, then three digits, none that look alike
    /// (no I, L or O; no 0 or 1).
    private static let codeLetters = Array("ABCDEFGHJKMNPQRSTUVWXYZ")
    private static let codeDigits = Array("23456789")
    private static let codeLength = 6
    /// Captain: show the share sheet once the room for the code is open.
    private var shareWhenOpen = false
    /// Captain: friends to ask once the room is open.
    private var friendsToAsk: [NearbyMatch.WaitingFriend] = []

    static func makeCode() -> String {
        String((0..<3).map { _ in codeLetters.randomElement()! } + (0..<3).map { _ in codeDigits.randomElement()! })
    }

    /// Typed by hand or from a link: upper case, dash and spaces dropped.
    static func cleanCode(_ text: String) -> String {
        String(text.uppercased().filter { codeLetters.contains($0) || codeDigits.contains($0) }.prefix(codeLength))
    }

    /// Three letters then three digits.
    static func isValidCode(_ code: String) -> Bool {
        let chars = Array(code)
        return chars.count == codeLength
            && chars.prefix(3).allSatisfy { codeLetters.contains($0) }
            && chars.suffix(3).allSatisfy { codeDigits.contains($0) }
    }

    /// The code field while it's typed: "UYU" becomes "UYU-", and a dash typed as well isn't
    /// doubled. Deleting goes back over the dash.
    static func typing(_ text: String, before: String) -> String {
        let code = cleanCode(text)
        guard code.count >= 3 else { return code }
        if code.count == 3, text.count < before.count { return code }
        return "\(code.prefix(3))-\(code.dropFirst(3))"
    }

    /// Shown and shared as UYU-234.
    static func formatted(_ code: String) -> String {
        guard code.count == codeLength else { return code }
        return "\(code.prefix(3))-\(code.suffix(3))"
    }

    /// Opens Stay Low on Multiplayer with a Join card (or a page with the App Store
    /// link, without the game). Carries the captain's name for the card.
    static func inviteLink(_ code: String, from name: String) -> URL {
        var components = URLComponents(string: "https://staylow.io/join/")!
        components.queryItems = [
            URLQueryItem(name: "code", value: formatted(code)),
            URLQueryItem(name: "from", value: String(name.prefix(24)))
        ]
        return components.url!
    }

    /// An invite link's code, and who sent it, if it is one.
    static func invite(in url: URL) -> (code: String, from: String?)? {
        // Older versions send mujassir.com links.
        let path = url.path.lowercased()
        let isWeb = switch url.host?.lowercased() {
        case "staylow.io": path == "/join" || path.hasPrefix("/join/")
        case "mujassir.com": path.hasPrefix("/staylow/join")
        default: false
        }
        let isApp = url.scheme?.lowercased() == "staylow" && url.host?.lowercased() == "join"
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard isWeb || isApp, let value = items.first(where: { $0.name == "code" })?.value else { return nil }
        let code = cleanCode(value)
        guard isValidCode(code) else { return nil }
        let from = items.first(where: { $0.name == "from" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (code, from.flatMap { $0.isEmpty ? nil : String($0.prefix(24)) })
    }

    /// Captain: a new code and its room on the relay, then the share sheet (WhatsApp and
    /// the rest). The room opens in well under a second; the sheet follows.
    /// A team member shares the captain's code.
    func shareCode(from source: UIView? = nil) {
        if let code = match.joinCode {
            if match.phase == .guestLobby { presentShareSheet(code) }
            return
        }
        if let code = match.hostCode, match.relayHosting {
            presentShareSheet(code)
            return
        }
        if match.hostCode == nil {
            friendsToAsk = []
            let code = Self.makeCode()
            guard match.beginOnlineHosting(code: code) else { return }
            shareWhenOpen = true
            match.openRelayRoom(code: code, fresh: true)
        } else {
            // Still opening (or reopening) the room.
            shareWhenOpen = true
        }
    }

    /// Captain of a new online game. Its code and link are on the team page.
    func createGame() {
        guard match.hostCode == nil else { return }
        let code = Self.makeCode()
        guard match.beginOnlineHosting(code: code) else { return }
        shareWhenOpen = false
        friendsToAsk = []
        match.openRelayRoom(code: code, fresh: true)
    }

    /// Asks these players into our online game, or a new one. They see it in Stay Low. Anyone
    /// on the team can; the captain's phone keeps the list.
    func invite(_ people: [NearbyMatch.WaitingFriend]) {
        guard !people.isEmpty else { return }
        match.friendsNote = nil
        if let code = match.joinCode {
            guard match.phase == .guestLobby else { return }
            people.forEach(match.waitFor)
            ask(people, code: code)
            return
        }
        if match.hostCode == nil {
            let code = Self.makeCode()
            guard match.beginOnlineHosting(code: code) else { return }
            shareWhenOpen = false
            friendsToAsk = people
            people.forEach(match.waitFor)
            match.openRelayRoom(code: code, fresh: true)
        } else {
            people.forEach(match.waitFor)
            if let code = match.hostCode, match.relayHosting {
                ask(people, code: code)
            } else {
                friendsToAsk += people
            }
        }
    }

    private func ask(_ people: [NearbyMatch.WaitingFriend], code: String) {
        // Not one taken off again while the room opened.
        let people = people.filter { person in match.waitingFriends.contains { $0.id == person.id } }
        guard !people.isEmpty else { return }
        Task {
            var asked: [String] = []
            var problem: Error?
            for person in people {
                do {
                    match.forgetHeard(person.id)
                    try await match.services.sendInvite(person.id, code)
                    asked.append(person.name)
                    if match.joinCode == code {
                        match.tellCaptainInvited(person)
                    } else if match.hostCode != code || !match.waitingFriends.contains(where: { $0.id == person.id }), !match.isMember(person.id) {
                        match.services.takeBackInvite(person.id)
                    }
                } catch {
                    problem = error
                    if match.hostCode == code || match.joinCode == code { match.inviteFailed(person.id) }
                }
            }
            // Gone from the game meanwhile.
            guard match.hostCode == code || match.joinCode == code else { return }
            if (problem as? PlayerIdentity.Failure)?.isUnknownRoute == true {
                presentShareSheet(code)
            } else if asked.count < people.count {
                // The card lists everyone asked: a note only when one didn't send.
                match.friendsNote = Self.friendsNote(asked: asked, of: people.count, problem: problem?.localizedDescription)
            }
        }
    }

    static func friendsNote(asked: [String], of count: Int, problem: String?) -> String {
        guard !asked.isEmpty else { return "Couldn't send the invite. " + (problem ?? "Try again in a moment.") }
        let sent = "Invited \(asked.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))). They'll see it when Stay Low is open."
        return asked.count == count ? sent : sent + " Some invites didn't send."
    }

    /// The relay gave us the room for this code.
    func roomOpened(_ code: String) {
        guard match.hostCode == code else { return }
        let waiting = friendsToAsk
        friendsToAsk = []
        ask(waiting, code: code)
        guard shareWhenOpen else { return }
        shareWhenOpen = false
        presentShareSheet(code)
    }

    /// Someone else's game holds the code we picked: pick another.
    func codeTaken(_ code: String) {
        guard match.hostCode == code else { return }
        let next = Self.makeCode()
        match.replaceHostCode(next)
        match.openRelayRoom(code: next, fresh: true)
    }

    private func presentShareSheet(_ code: String) {
        if let share = match.services.share {
            share(code)
            return
        }
        let link = Self.inviteLink(code, from: match.displayName)
        let message = "Race me in Stay Low! Tap to join my game: \(link.absoluteString)\n\nOr open Play with Friends (Arcade in older versions), tap … then Join with Code, and type \(Self.formatted(code))"
        let sheet = UIActivityViewController(activityItems: [message], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController, let host = GameCenterManager.shared.topViewController() {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        present(sheet)
    }

    /// Join with Code: straight into the captain's room on the relay.
    func join(code text: String, hostName: String? = nil) {
        let code = Self.cleanCode(text)
        guard Self.isValidCode(code) else { return }
        // Our own code: there is no other captain to find; be the captain again.
        guard !match.isOwnCode(code) else {
            hostAgain(code)
            return
        }
        shareWhenOpen = false
        friendsToAsk = []
        _ = match.beginCodeJoin(code, hostName: hostName)
    }

    /// Our own invite link (or code) opened: this phone is captain again with that code,
    /// so friends with the link still find us.
    func hostAgain(_ code: String) {
        guard match.hostCode != code else { return }
        // Captain alone with another code: swap to this one.
        if match.isHost, match.phase == .hostLobby, match.hostCode != nil, match.members.count == 1 {
            match.leave()
        }
        guard match.beginOnlineHosting(code: code) else {
            match.ownLinkBusy()
            return
        }
        shareWhenOpen = false
        friendsToAsk = []
        match.openRelayRoom(code: code, fresh: false)
    }

    private func present(_ viewController: UIViewController) {
        guard let host = GameCenterManager.shared.topViewController() else { return }
        host.present(viewController, animated: true)
    }
}
