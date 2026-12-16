import Foundation
import GameKit
import UIKit

/// Multiplayer with Game Center friends, over the internet. Game Center finds and connects
/// the players; the match itself runs exactly like Play Nearby: the captain hosts, the others
/// talk only to the captain, with the same messages (see `NearbyMatch`).
///
/// The one who sends the invites is the captain. Someone who accepts an invite joins that
/// captain's team, already Ready.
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
    /// Join with Code before Game Center finished signing in: joins once it has.
    private var pendingCode: String?
    private var pendingHostName: String?
    /// Our own invite link opened before Game Center finished signing in.
    private var pendingHostCode: String?
    /// A code-matched guest waits this long for the captain, then searches again
    /// (two guests can be matched with each other before the captain).
    private static let captainWait: TimeInterval = 12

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

    /// Game Center matches only players asking with the same group: the code picks it.
    static func playerGroup(for code: String) -> Int {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in "staylow:\(code)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return Int(hash & 0x3fff_ffff) + 1
    }

    private func codeRequest(_ code: String) -> GKMatchRequest {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = MatchRules.maxPlayers
        request.playerGroup = Self.playerGroup(for: code)
        return request
    }

    /// Captain: a new code, the share sheet (WhatsApp and the rest), and Game Center
    /// waits for whoever enters it.
    func shareCode(from source: UIView? = nil) {
        guard GKLocalPlayer.local.isAuthenticated else {
            GameCenterManager.shared.presentDashboard()
            return
        }
        let code = match.hostCode ?? Self.makeCode()
        if match.hostCode == nil {
            guard match.beginOnlineHosting(code: code) else { return }
            searchAsCaptain(code)
        }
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

    private func searchAsCaptain(_ code: String) {
        GKMatchmaker.shared().findMatch(for: codeRequest(code)) { [weak self] found, _ in
            Task { @MainActor in
                guard let self else { return }
                guard let found else {
                    // Cancelled, or Game Center gave up: keep waiting while the code is up.
                    if self.match.hostCode == code, self.match.isWaitingForCodePlayers {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.searchAsCaptain(code) }
                    }
                    return
                }
                guard self.match.hostCode == code else {
                    found.disconnect()
                    return
                }
                found.delegate = self
                self.match.onlineMatchFound(found, host: nil)
                self.addMorePlayers(to: found, code: code)
            }
        }
    }

    /// Captain: room for more, so others with the code can still join.
    private func addMorePlayers(to found: GKMatch, code: String) {
        guard match.hostCode == code, match.isWaitingForCodePlayers,
              found.players.count + 1 < MatchRules.maxPlayers else { return }
        GKMatchmaker.shared().addPlayers(to: found, matchRequest: codeRequest(code)) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.addMorePlayers(to: found, code: code) }
            }
        }
    }

    /// Join with Code: Game Center finds the captain who shared it.
    func join(code text: String, hostName: String? = nil) {
        let code = Self.cleanCode(text)
        guard Self.isValidCode(code) else { return }
        // Our own code: there is no other captain to find; be the captain again.
        guard !match.isOwnCode(code) else {
            hostAgain(code)
            return
        }
        guard GKLocalPlayer.local.isAuthenticated else {
            // Joins as soon as Game Center has signed in.
            pendingCode = code
            pendingHostName = hostName
            GameCenterManager.shared.signInOrWait()
            return
        }
        pendingCode = nil
        pendingHostName = nil
        guard match.beginCodeJoin(code, hostName: hostName) else { return }
        // Our own captain's search (another code) may still be running: one search at a time.
        stopSearching()
        searchAsGuest(code)
    }

    /// The latest guest search: a cancelled older one must not end the new one.
    private var guestSearch = 0

    /// Game Center can search for a match without end: a guest gives up after this long.
    private static let guestSearchLimit: TimeInterval = 45

    private func searchAsGuest(_ code: String) {
        guestSearch += 1
        let search = guestSearch
        var answered = false
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.guestSearchLimit) { [weak self] in
            guard let self, !answered, search == self.guestSearch, self.match.joinCode == code else { return }
            self.guestSearch += 1
            self.stopSearching()
            self.match.codeJoinFailed(reason: "Game Center didn't find it.")
        }
        GKMatchmaker.shared().findMatch(for: codeRequest(code)) { [weak self] found, error in
            Task { @MainActor in
                answered = true
                guard let self else { return }
                guard self.match.joinCode == code, search == self.guestSearch else {
                    found?.disconnect()
                    return
                }
                guard let found else {
                    self.match.codeJoinFailed(reason: error?.localizedDescription)
                    return
                }
                found.delegate = self
                self.match.onlineCodeMatchFound(found)
                // Matched with someone who isn't the captain: try again.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.captainWait) {
                    guard self.match.joinCode == code, search == self.guestSearch, self.match.isStillFindingCaptain else { return }
                    self.match.restartCodeJoin()
                    self.searchAsGuest(code)
                }
            }
        }
    }

    /// Our own invite link (or code) opened: this phone is captain again with that code,
    /// so friends with the link still find us. Opened before Game Center signed in: once it has.
    func hostAgain(_ code: String) {
        guard GKLocalPlayer.local.isAuthenticated else {
            pendingHostCode = code
            GameCenterManager.shared.signInOrWait()
            return
        }
        pendingHostCode = nil
        guard match.hostCode != code else { return }
        // Captain alone with another code: swap to this one.
        if match.isHost, match.phase == .hostLobby, match.hostCode != nil, match.members.count == 1 {
            stopSearching()
            match.leave()
        }
        guard match.beginOnlineHosting(code: code) else {
            match.ownLinkBusy()
            return
        }
        searchAsCaptain(code)
    }

    /// Game Center signed in: a code from a link waiting for it joins now.
    func signedIn() {
        if let code = pendingHostCode {
            pendingHostCode = nil
            hostAgain(code)
            return
        }
        guard let code = pendingCode else { return }
        let name = pendingHostName
        pendingCode = nil
        pendingHostName = nil
        join(code: code, hostName: name)
    }

    func stopSearching() {
        GKMatchmaker.shared().cancel()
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
