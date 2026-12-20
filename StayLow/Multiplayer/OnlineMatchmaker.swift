import Foundation
import GameKit
import UIKit

/// Multiplayer over the internet. Codes and invite links go through the Stay Low relay
/// (#62): the captain opens a room for the code, friends join it, no sign-in needed. The match
/// itself runs exactly like Play Nearby: the captain hosts, the others talk only to the
/// captain, with the same messages (see `NearbyMatch`).
///
/// Game Center friend invites still work alongside (to go once the relay is live): the one
/// who sends the invites is the captain; someone who accepts joins that team, already Ready.
@MainActor
final class OnlineMatchmaker: NSObject {
    static let shared = OnlineMatchmaker()

    /// Who hosts the match this matchmaker screen is for: nil means this phone.
    private var expectedHost: GKPlayer?
    private var isInviter = false

    private var match: NearbyMatch { NearbyMatch.shared }

    /// Game Center's invite screen: pick friends (or anyone in Messages) to play with.
    func inviteFriends() {
        guard GKLocalPlayer.local.isAuthenticated else {
            GameCenterManager.shared.authenticate()
            return
        }
        guard match.beginOnlineHosting() else { return }
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = MatchRules.maxPlayers
        request.inviteMessage = "Race me in Stay Low!"
        guard let viewController = GKMatchmakerViewController(matchRequest: request) else {
            match.onlineCancelled()
            return
        }
        viewController.matchmakingMode = .inviteOnly
        viewController.matchmakerDelegate = self
        expectedHost = nil
        isInviter = true
        present(viewController)
    }

    /// Accepted an invite (in a notification or Messages): Game Center connects us.
    private func accept(_ invite: GKInvite) {
        guard let viewController = GKMatchmakerViewController(invite: invite) else { return }
        viewController.matchmakerDelegate = self
        expectedHost = invite.sender
        isInviter = false
        present(viewController)
    }

    // MARK: - Invite by code (WhatsApp, Messages, anything)

    /// Codes read like UYU-234: three letters, then three digits, none that look alike
    /// (no I, L or O; no 0 or 1).
    private static let codeLetters = Array("ABCDEFGHJKMNPQRSTUVWXYZ")
    private static let codeDigits = Array("23456789")
    private static let codeLength = 6
    /// Captain: show the share sheet once the room for the code is open.
    private var shareWhenOpen = false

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

    /// Shown and shared as UYU-234.
    static func formatted(_ code: String) -> String {
        guard code.count == codeLength else { return code }
        return "\(code.prefix(3))-\(code.suffix(3))"
    }

    /// Opens Stay Low on Multiplayer with a Join card (or a page with the App Store
    /// link, without the game). Carries the captain's name for the card.
    static func inviteLink(_ code: String, from name: String) -> URL {
        var components = URLComponents(string: "https://mujassir.com/staylow/join/")!
        components.queryItems = [
            URLQueryItem(name: "code", value: formatted(code)),
            URLQueryItem(name: "from", value: String(name.prefix(24)))
        ]
        return components.url!
    }

    /// An invite link's code, and who sent it, if it is one.
    static func invite(in url: URL) -> (code: String, from: String?)? {
        let isWeb = url.host?.lowercased() == "mujassir.com" && url.path.lowercased().hasPrefix("/staylow/join")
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
    func shareCode(from source: UIView? = nil) {
        if let code = match.hostCode, match.relayHosting {
            presentShareSheet(code)
            return
        }
        if match.hostCode == nil {
            let code = Self.makeCode()
            guard match.beginOnlineHosting(code: code) else { return }
            shareWhenOpen = true
            match.openRelayRoom(code: code, fresh: true)
        } else {
            // Still opening (or reopening) the room.
            shareWhenOpen = true
        }
    }

    /// The relay gave us the room for this code.
    func roomOpened(_ code: String) {
        guard shareWhenOpen, match.hostCode == code else { return }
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
        let link = Self.inviteLink(code, from: match.displayName)
        let message = "Race me in Stay Low! Tap to join my game: \(link.absoluteString)\n\nOr open Multiplayer, tap Enter Code and type \(Self.formatted(code))"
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
        match.openRelayRoom(code: code, fresh: false)
    }

    private func present(_ viewController: UIViewController) {
        guard let host = GameCenterManager.shared.topViewController() else { return }
        host.present(viewController, animated: true)
    }

    private func finished(_ viewController: GKMatchmakerViewController, found gkMatch: GKMatch?) {
        viewController.dismiss(animated: true)
        let wasInviter = isInviter
        let host = expectedHost
        isInviter = false
        expectedHost = nil
        if let gkMatch {
            gkMatch.delegate = self
            match.onlineMatchFound(gkMatch, host: wasInviter ? nil : host)
        } else if wasInviter {
            match.onlineCancelled()
        }
    }
}

extension OnlineMatchmaker: GKMatchmakerViewControllerDelegate {
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor in self.finished(viewController, found: nil) }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        Task { @MainActor in self.finished(viewController, found: nil) }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor in self.finished(viewController, found: match) }
    }
}

extension OnlineMatchmaker: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        Task { @MainActor in NearbyMatch.shared.onlineReceived(data, from: player, in: match) }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        Task { @MainActor in
            NearbyMatch.shared.onlinePlayer(player, connected: state == .connected, in: match)
        }
    }
}

extension OnlineMatchmaker: GKLocalPlayerListener {
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor in self.accept(invite) }
    }
}
