import Foundation
import UIKit

/// The players on this phone. One plays at a time; nothing is shared but the phone's own settings
/// (sound, look, controls, notifications).
@MainActor
final class PhonePlayers: ObservableObject {
    static let shared = PhonePlayers()

    /// As saved: with what the one playing has now, see `list`.
    @Published private var saved = PhoneProfiles.decoded(UserDefaults.standard.data(forKey: PhoneProfiles.key))
    /// Home asks who plays: the one who did was deleted or logged out.
    @Published var isPicking = false

    /// Whose game is on screen. The app starts its views over when this changes.
    var playing: String { saved.playing }

    /// With what the one playing has right now.
    var list: PhoneProfiles {
        var list = saved
        list.change(list.playing) { Self.takeStock(&$0) }
        return list
    }

    private static func takeStock(_ player: inout PhoneProfile) {
        let profile = PlayerProfile.shared
        let me = profile.needsProfile ? nil : profile.me
        player.name = me?.name ?? NearbyMatch.shared.displayName
        player.avatar = me?.avatar
        player.playerID = me?.id
        player.linked = player.linked && me != nil
        player.level = MapProgressStore.shared.progress.currentLevel
        player.rings = LocalLeaderboard.shared.totalRings
        player.gems = LocalLeaderboard.shared.totalGems
        player.rank = ProgressStore.shared.rank.name
        player.season = ProgressStore.shared.season.rank.name
    }

    private func save(_ list: PhoneProfiles) {
        guard list != saved else { return }
        saved = list
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: PhoneProfiles.key)
    }

    // MARK: - Who plays

    /// Closes the pages, then goes to Home as this player.
    func play(_ id: String) {
        var next = list
        next.play(id)
        guard next.playing != playing else { return }
        PageStack.close { self.change(to: next) }
    }

    /// From the game on screen to the one `next` says is playing.
    private func change(to next: PhoneProfiles, isGone: Bool = false) {
        let before = PlayerIdentity.shared
        NearbyMatch.shared.close()
        PlayerPlace.playing = next.playing

        // In this order: the later ones read the earlier ones as they start.
        CloudSync.shared = .forPlayer()
        Notices.shared = Notices(defaults: .player)
        LocalLeaderboard.shared = LocalLeaderboard()
        MapProgressStore.shared = MapProgressStore()
        ChallengeStore.shared = ChallengeStore()
        ShopStore.shared = ShopStore()
        HowToPlayStore.shared = HowToPlayStore(defaults: .player)
        HeartsStore.shared = HeartsStore()
        ProgressStore.shared = ProgressStore(defaults: .player)
        PlayerIdentity.shared = PlayerIdentity()
        NearbyMatch.shared = NearbyMatch()
        OnlineMatchmaker.shared = OnlineMatchmaker()
        PlayerProfile.shared = PlayerProfile()
        AccountLinks.shared = .forPlayer()
        AppSettings.shared.playerChanged()
        GameNotifications.shared.playerChanged(from: isGone ? nil : before)
        GameCenterManager.shared.playerChanged()
        // The views start over from here.
        save(next)
    }

    /// The one playing logs out. With others here everything of theirs leaves the phone and Home asks who
    /// plays; alone, the phone is without a profile again. Throws for the page to show.
    func logOut() async throws {
        let profile = PlayerProfile.shared, match = NearbyMatch.shared
        try await profile.logOut()
        guard profile === PlayerProfile.shared else { return }
        // Their team goes on without them.
        if match.phase != .idle { match.leave() }
        if saved.all.count > 1 {
            removeCurrent()
        } else {
            AccountLinks.shared.loggedOut()
            match.playerName = ""
            match.refreshAdvertisement()
        }
    }

    /// Deleted at the relay already, or logged out: off this phone too, and the next one plays.
    func removeCurrent() {
        let gone = playing
        var next = list
        next.remove(gone)
        guard next.playing != gone else { return }
        PageStack.close {
            self.change(to: next, isGone: true)
            PlayerPlace.forget(gone)
            self.isPicking = true
        }
    }

    // MARK: - Linked accounts

    func setLinked(_ linked: Bool, of id: String) {
        var next = saved
        next.change(id) { $0.linked = linked }
        save(next)
    }

    /// Asks the relay first about the one playing: linked or not may have changed on another phone.
    func findUnlinked() async throws -> PhoneProfile? {
        if !PlayerProfile.shared.needsProfile { try await AccountLinks.shared.load() }
        return list.unlinked
    }

    // MARK: - Getting a profile back

    /// For the one playing, who has none. Throws for the page to show.
    func getBack(_ proof: AccountLinks.Proof) async throws {
        let links = AccountLinks.shared, profile = PlayerProfile.shared
        if let own = try await links.getBack(proof, refuse: { self.taken($0, besides: links.owner) }) {
            await profile.moved(to: own)
            await links.showGooglePhoto()
        }
    }

    /// As one more player on this phone, who then plays.
    func addBack(_ proof: AccountLinks.Proof) async throws {
        guard list.hasRoom else { throw PlayerIdentity.Failure.refused(Self.noRoom) }
        let draft = try await ProfileDraft.getBack(proof) { self.taken($0, besides: "") }
        _ = add(draft, linked: true)
    }

    static let noRoom = "This phone has no place for another profile."

    /// Two profiles on one phone can't be the same player.
    private func taken(_ playerID: String, besides id: String) -> String? {
        list.player(playerID, besides: id).map { "\($0.name) on this phone already uses that account." }
    }

    // MARK: - A new one

    /// On the list, and playing. False when the rules say no.
    func add(_ draft: ProfileDraft, linked: Bool) -> Bool {
        var next = list
        guard next.add(PhoneProfile(id: draft.id, name: draft.me.name, avatar: draft.me.avatar, playerID: draft.me.id, linked: linked)) else { return false }
        PageStack.close { self.change(to: next) }
        return true
    }
}

/// A player being made: known to the relay, but not on the list yet.
@MainActor
final class ProfileDraft: ObservableObject {
    let id: String
    @Published private(set) var me: PlayerProfile.Me
    private let identity: PlayerIdentity

    private(set) lazy var links = AccountLinks(identity: identity, onMoved: { [weak self] in await self?.moved(to: $0) }, onPhoto: { [weak self] in
        self?.takeGooglePhoto($0)
    })

    private init(identity: PlayerIdentity, me: PlayerProfile.Me) {
        id = identity.owner
        self.identity = identity
        self.me = me
    }

    /// Throws for the page to show, leaving nothing behind.
    static func make(name: String, avatar: String?) async throws -> ProfileDraft {
        guard !PlayerName.isOffensive(name) else { throw PlayerIdentity.Failure.refused(PlayerProfile.nameNotAllowed) }
        let identity = PlayerIdentity(owner: String(UUID().uuidString.prefix(8)))
        do {
            // Others find a new player by ID only, until the player says otherwise.
            let me = try await send(.init(secret: PlayerProfile.secret(of: identity.owner), name: name, findable: false, avatar: avatar), as: identity)
            let draft = ProfileDraft(identity: identity, me: me)
            guard me.nameRefused != true else {
                await draft.drop()
                throw PlayerIdentity.Failure.refused(PlayerProfile.nameNotAllowed)
            }
            draft.keep(me)
            return draft
        } catch {
            PlayerPlace.forget(identity.owner)
            throw error
        }
    }

    /// Whoever the account belongs to. Throws for the page to show, leaving nothing behind.
    static func getBack(_ proof: AccountLinks.Proof, refuse: (String) -> String?) async throws -> ProfileDraft {
        let identity = PlayerIdentity(owner: String(UUID().uuidString.prefix(8)))
        let draft = ProfileDraft(identity: identity, me: .init(id: "", name: "", findable: false))
        do {
            if let own = try await draft.links.getBack(proof, refuse: refuse) {
                await draft.moved(to: own)
                await draft.links.showGooglePhoto()
            }
            return draft
        } catch {
            // Only off this phone: the relay may know them as the found player by now.
            PlayerPlace.forget(identity.owner)
            throw error
        }
    }

    private static func send(_ changes: PlayerProfile.Changes, as identity: PlayerIdentity) async throws -> PlayerProfile.Me {
        try await identity.call("POST", "v1/profile", body: changes)
    }

    /// For when they play, as the profile itself.
    func setPhoto(_ photo: OwnPhoto?) {
        let place = PlayerPlace.defaults(of: id)
        OwnPhoto.write(photo, to: place)
        if let photo, photo.isGoogle { OwnPhoto.writeGoogle(photo.image, to: place) }
    }

    private func takeGooglePhoto(_ image: UIImage?) {
        let place = PlayerPlace.defaults(of: id)
        OwnPhoto.writeGoogle(image, to: place)
        if let image, OwnPhoto.read(from: place) == nil { setPhoto(OwnPhoto(image: image, isGoogle: true)) }
    }

    /// Where `PlayerProfile` finds it once they play.
    private func keep(_ me: PlayerProfile.Me) {
        self.me = me
        let place = PlayerPlace.defaults(of: id)
        place.set(try? JSONEncoder().encode(me), forKey: PlayerProfile.savedKey)
        place.set(me.name, forKey: NearbyMatch.nameKey)
    }

    /// The account they linked brought a profile along.
    private func moved(to me: PlayerProfile.Me) async {
        keep(me)
        // With our secret, so a reinstall gets this profile back.
        _ = try? await Self.send(.init(secret: PlayerProfile.secret(of: id)), as: identity)
    }

    /// The player changed their mind.
    func drop() async {
        struct Empty: Decodable {}
        let _: Empty? = try? await identity.call("DELETE", "v1/profile")
        PlayerPlace.forget(id)
    }
}

/// The sheets over the game.
@MainActor
enum PageStack {
    /// All of them close, then `then`. SwiftUI shouldn't lose their view from under them.
    static func close(then: @escaping () -> Void) {
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        guard let root, root.presentedViewController != nil else { return then() }
        root.dismiss(animated: true, completion: then)
    }
}
