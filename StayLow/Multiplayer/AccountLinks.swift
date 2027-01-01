import AuthenticationServices
import CryptoKit
import Foundation
import GameKit
import UIKit

/// Accounts linked to this player's profile (Server/relay, "Linked accounts"): Game Center,
/// Sign in with Apple, Google and email here; a Play Games link made on another phone shows
/// too. A link gets the player ID, name and friends back on a new phone. Levels, gems and ranks
/// aren't part of it: iCloud keeps those.
@MainActor
final class AccountLinks: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = forPlayer()

    static func forPlayer() -> AccountLinks {
        let identity = PlayerIdentity.shared, profile = PlayerProfile.shared
        return AccountLinks(
            identity: identity,
            onChange: { PhonePlayers.shared.setLinked($0, of: identity.owner) },
            onMoved: { await profile.moved(to: $0) },
            onPhoto: { profile.takeGooglePhoto($0) }
        )
    }

    private let identity: PlayerIdentity
    private let defaults: UserDefaults
    /// Whether anything is linked, each time the relay says.
    private let onChange: (Bool) -> Void
    /// Another profile is this player's from now on.
    private let onMoved: (PlayerProfile.Me) async -> Void
    /// The photo of the Google account they signed in with. Nil once it's taken off.
    private let onPhoto: (UIImage?) -> Void
    /// Where that photo is, until it's known whose profile it goes to.
    private var googlePhoto: URL?

    init(identity: PlayerIdentity, onChange: @escaping (Bool) -> Void = { _ in }, onMoved: @escaping (PlayerProfile.Me) async -> Void, onPhoto: @escaping (UIImage?) -> Void) {
        self.identity = identity
        defaults = PlayerPlace.defaults(of: identity.owner)
        self.onChange = onChange
        self.onMoved = onMoved
        self.onPhoto = onPhoto
    }

    /// Whose accounts these are, on this phone.
    var owner: String { identity.owner }
    /// Game Center belongs to the first player: the others don't link it here.
    var hasGameCenter: Bool { owner == PhoneProfile.first }

    enum Provider: String, CaseIterable, Identifiable {
        case gamecenter, apple, email, google, playgames

        var id: String { rawValue }

        var title: String {
            switch self {
            case .gamecenter: return "Game Center"
            case .apple: return "Sign in with Apple"
            case .email: return "Email"
            case .google: return "Google"
            case .playgames: return "Play Games"
            }
        }

        /// In a sentence: "This Game Center account already has a profile."
        var account: String {
            switch self {
            case .gamecenter: return "Game Center account"
            case .apple: return "Apple Account"
            case .email: return "email address"
            case .google: return "Google account"
            case .playgames: return "Play Games account"
            }
        }

        /// An SF Symbol.
        var symbol: String {
            switch self {
            case .gamecenter: return "gamecontroller.fill"
            case .apple: return "apple.logo"
            case .email: return "envelope.fill"
            case .google: return "g.circle.fill"
            case .playgames: return "arcade.stick"
            }
        }

        /// This phone can link it. The others only show once linked elsewhere, to be removed here.
        var linksHere: Bool { self != .playgames }
    }

    struct Link: Decodable, Equatable {
        /// A `Provider`, or one this version doesn't know yet.
        let provider: String
        /// Milliseconds since 1970.
        let since: Double
        /// Which account it is: a masked email address or its name there. None for older links.
        var label: String?

        var date: Date { Date(timeIntervalSince1970: since / 1000) }

        /// The label, when there is one to show.
        var shownLabel: String? { label.flatMap { $0.isEmpty ? nil : $0 } }
        var linkedText: String { "Linked " + date.formatted(date: .abbreviated, time: .omitted) }
    }

    /// A profile as the player sees it when choosing between two.
    struct Card: Decodable, Equatable {
        let id: String
        let name: String
        var avatar: String?
        let friends: Int
        /// Ours only: a switch deletes it, as nothing else leads to it.
        var goes: Bool?
    }

    /// The account belongs to another profile. The player chooses with `settle`.
    struct Conflict: Equatable, Identifiable {
        let provider: Provider
        let found: Card
        let mine: Card
        let ticket: String

        var id: String { ticket }
    }

    enum Outcome: Equatable {
        case linked
        case conflict(Conflict)
    }

    enum Side: String {
        case mine, found
    }

    enum Choice: Equatable {
        /// This phone uses the found profile from now on.
        case useFound
        /// The two become one, with this one's ID, name and avatar.
        case join(keep: Side)
    }

    /// The player closed the sign-in sheet: nothing to say.
    struct Stopped: Error {}

    @Published private(set) var links: [Link] = []
    /// What the relay can link. Empty: an older relay, or linking is off there.
    @Published private(set) var methods: [String] = []
    @Published private(set) var isLoaded = false
    /// The Game Center account, tried quietly, already has another profile: Home asks.
    @Published var found: Conflict?

    /// Nothing to show: this relay links nothing and nothing is linked. Not known before `isLoaded`.
    var isOff: Bool { isLoaded && methods.isEmpty && links.isEmpty }

    func link(for provider: Provider) -> Link? {
        links.first { $0.provider == provider.rawValue }
    }

    /// The rows of the Account page: what this phone can link, then what was linked elsewhere.
    var rows: [Provider] {
        Self.rows(links: links.map(\.provider), methods: methods)
    }

    nonisolated static func rows(links: [String], methods: [String]) -> [Provider] {
        Provider.allCases.filter { links.contains($0.rawValue) || ($0.linksHere && methods.contains($0.rawValue)) }
    }

    /// Enough to ask the relay, which has the last word.
    nonisolated static func looksLikeEmail(_ text: String) -> Bool {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !text.contains(where: \.isWhitespace) else { return false }
        return parts[1].contains(".") && !parts[1].hasPrefix(".") && !parts[1].hasSuffix(".")
    }

    private static let quietOffKey = "links.gamecenter.off"
    private static let notNowKey = "links.gamecenter.notNow"
    private var triedQuietly = false

    // MARK: - The relay's answers

    struct Reply: Decodable {
        var linked: Bool?
        var links: [Link]?
        var methods: [String]?
        var found: Card?
        var mine: Card?
        var ticket: String?
        /// After `settle`: ours from now on.
        var profile: PlayerProfile.Me?
        /// After joining: friends that didn't fit.
        var leftOut: Int?
    }

    /// What an answer to a link means. Nil: not an answer we know.
    nonisolated static func outcome(of reply: Reply, for provider: Provider) -> Outcome? {
        if reply.linked == true { return .linked }
        guard let found = reply.found, let mine = reply.mine, let ticket = reply.ticket else { return nil }
        return .conflict(Conflict(provider: provider, found: found, mine: mine, ticket: ticket))
    }

    private func take(_ reply: Reply) {
        if let links = reply.links { self.links = links }
        if let methods = reply.methods { self.methods = methods.filter { hasGameCenter || $0 != Provider.gamecenter.rawValue } }
        isLoaded = true
        if demo == nil { onChange(!links.isEmpty) }
    }

    private func finish(_ reply: Reply, for provider: Provider) throws -> Outcome {
        guard let outcome = Self.outcome(of: reply, for: provider) else { throw PlayerIdentity.Failure.server }
        if outcome == .linked { take(reply) }
        return outcome
    }

    // MARK: - Calls

    /// What is linked. An older relay has no such call: then nothing shows.
    func load() async throws {
        if demo != nil { return loadDemo() }
        do {
            do {
                take(try await identity.call("GET", "v1/links"))
            } catch PlayerIdentity.Failure.refused("no profile") {
                // Saved here, but this server hasn't heard of it (a build that uses another one): tell it, then ask again.
                let profile = PlayerProfile.shared
                guard identity === PlayerIdentity.shared, !profile.needsProfile else { throw PlayerIdentity.Failure.refused("no profile") }
                await profile.load()
                take(try await identity.call("GET", "v1/links"))
            }
        } catch let failure as PlayerIdentity.Failure where failure.isUnknownRoute {
            take(Reply(links: [], methods: []))
        }
    }

    /// Game Center, Sign in with Apple or Google. Throws for the page to show; `Stopped` when the player closed the sheet.
    func link(_ provider: Provider) async throws -> Outcome {
        if demo != nil { return demoConflict(provider) }
        let proof = try await prove(provider)
        let reply = try await send(proof)
        googlePhoto = proof.photo
        if reply.linked == true { await showGooglePhoto() }
        // By hand: quiet linking may try again after a later Remove.
        if provider == .gamecenter { defaults.set(false, forKey: Self.quietOffKey) }
        return try finish(reply, for: provider)
    }

    /// What the player signed in with, for the relay to check: once, and within minutes.
    struct Proof: Encodable {
        let provider: Provider
        fileprivate let body: any Encodable
        /// Of the Google account. Not for the relay.
        fileprivate var photo: URL?

        func encode(to encoder: Encoder) throws { try body.encode(to: encoder) }
    }

    /// Signs in without linking yet: needs no profile. Throws as `link` does.
    func prove(_ provider: Provider) async throws -> Proof {
        switch provider {
        case .gamecenter: return Proof(provider: provider, body: try await gameCenterProof())
        case .apple: return Proof(provider: provider, body: try await appleProof())
        case .google:
            let (body, photo) = try await googleProof()
            return Proof(provider: provider, body: body, photo: photo)
        case .email, .playgames: throw PlayerIdentity.Failure.refused("That can't be linked on this phone.")
        }
    }

    /// Fetched once, straight from Google. Without it the sign-in is as good.
    func showGooglePhoto() async {
        guard let url = googlePhoto else { return }
        googlePhoto = nil
        if let photo = try? await GoogleSignIn.photo(at: url) { onPhoto(photo) }
    }

    private func send(_ proof: Proof) async throws -> Reply {
        try await identity.call("POST", "v1/links/\(proof.provider.rawValue)", body: proof)
    }

    /// The profile this account belongs to, for a player without one here. The relay only looks an account up for a
    /// phone with a profile, so a blank one stands in meanwhile. Nil when `onMoved` has the found one; or the profile
    /// the relay still knew this phone by, which is theirs and not one to throw away.
    /// `refuse` may turn a found player ID down, with the words for the page.
    func getBack(_ proof: Proof, refuse: (String) -> String?) async throws -> PlayerProfile.Me? {
        struct Empty: Decodable {}
        struct Friends: Decodable { let friends: [PlayerProfile.Friend] }
        googlePhoto = proof.photo
        let kept = PlayerProfile.keptSecret(of: owner)
        // Not saved, and no name sent: nothing here changes if this comes to nothing.
        let blank: PlayerProfile.Me = try await identity.call(
            "POST", "v1/profile", body: PlayerProfile.Changes(secret: kept ?? PlayerProfile.newSecret())
        )
        try await load()
        let people: Friends = try await identity.call("GET", "v1/friends")
        guard kept == nil, Self.isBlank(blank, links: links.count, friends: people.friends.count) else { return blank }
        let found: Conflict
        do {
            // Not `finish`: the blank one having an account is no news to keep.
            switch Self.outcome(of: try await send(proof), for: proof.provider) {
            case let .conflict(conflict)?:
                if let reason = refuse(conflict.found.id) { throw PlayerIdentity.Failure.refused(reason) }
                found = conflict
            case .linked?: throw PlayerIdentity.Failure.refused("No Stay Low profile is linked to that \(proof.provider.account).")
            case nil: throw PlayerIdentity.Failure.server
            }
        } catch {
            // If this fails too, it is used the next time.
            let _: Empty? = try? await identity.call("DELETE", "v1/profile")
            throw error
        }
        // From here on nothing is deleted, even when no answer comes: this phone may be the found player already.
        try await settle(found, .useFound)
        return nil
    }

    /// As the relay makes one that came without a name: nobody's, so it may go.
    nonisolated static func isBlank(_ me: PlayerProfile.Me, links: Int, friends: Int) -> Bool {
        me.name == "Player" && me.avatar == nil && !me.findable && links == 0 && friends == 0
    }

    /// Sends a 6-digit code to the address.
    func sendCode(to email: String) async throws {
        if demo != nil { return }
        let _: Reply = try await identity.call("POST", "v1/links/email/code", body: ["email": email])
    }

    /// The code from the email.
    func linkEmail(code: String) async throws -> Outcome {
        if demo != nil { return demoConflict(.email) }
        return try finish(try await identity.call("POST", "v1/links/email", body: ["code": code]), for: .email)
    }

    func remove(_ provider: Provider) async throws {
        if demo != nil { return links.removeAll { $0.provider == provider.rawValue } }
        let reply: Reply = try await identity.call("DELETE", "v1/links/\(provider.rawValue)")
        if provider == .google { onPhoto(nil) }
        take(reply)
        // Their choice: don't link it again behind their back.
        if provider == .gamecenter { defaults.set(true, forKey: Self.quietOffKey) }
    }

    private struct Settle: Encodable {
        let ticket: String
        let action: String
        var keep: String?
    }

    /// The player chose. Returns ours from now on, and how many friends didn't fit when joining.
    @discardableResult
    func settle(_ conflict: Conflict, _ choice: Choice) async throws -> (me: PlayerProfile.Me, leftOut: Int) {
        if demo != nil { return (PlayerProfile.Me(id: conflict.found.id, name: conflict.found.name, findable: true), 3) }
        let body: Settle
        switch choice {
        case .useFound: body = Settle(ticket: conflict.ticket, action: "switch")
        case let .join(keep): body = Settle(ticket: conflict.ticket, action: "merge", keep: keep.rawValue)
        }
        let reply: Reply = try await identity.call("POST", "v1/links/resolve", body: body)
        guard let me = reply.profile else { throw PlayerIdentity.Failure.server }
        // First who they are now, then that an account is linked: a new profile starts on that.
        await onMoved(me)
        if conflict.provider == .google { await showGooglePhoto() }
        take(reply)
        if found == conflict { found = nil }
        return (me, reply.leftOut ?? 0)
    }

    /// Whether logging in again can bring this profile back. Asks the relay: it may have changed on another phone.
    func canComeBack() async throws -> Bool {
        do {
            try await load()
            return !links.isEmpty
        } catch PlayerIdentity.Failure.refused, PlayerIdentity.Failure.rejected {
            // It won't say: what this phone last heard.
            return PhonePlayers.shared.list.all.first { $0.id == owner }?.linked == true
        }
    }

    /// The player logged out: nothing here is about whoever comes next.
    func loggedOut() {
        links = []
        methods = []
        isLoaded = false
        found = nil
        triedQuietly = false
        defaults.removeObject(forKey: Self.quietOffKey)
        defaults.removeObject(forKey: Self.notNowKey)
        onChange(false)
    }

    // MARK: - Game Center, quietly

    /// May quiet linking go ahead? Not twice in one run, not after the player removed the link.
    nonisolated static func mayLinkQuietly(tried: Bool, signedIn: Bool, methods: [String], links: [String], turnedOff: Bool) -> Bool {
        !tried && signedIn && !turnedOff && methods.contains(Provider.gamecenter.rawValue) && !links.contains(Provider.gamecenter.rawValue)
    }

    /// Before a profile is made on the welcome card, which says nothing of accounts: the Account page still links it.
    static func stayUnlinked(in defaults: UserDefaults) { defaults.set(true, forKey: quietOffKey) }

    /// A player signed in to Game Center gets it linked without asking: nothing to tap, and a new
    /// phone finds the profile by itself. Quiet: a problem is no news. If the account already has
    /// another profile, `found` is set for Home to ask, unless the player said Not Now to that one.
    func linkGameCenterQuietly() async {
        guard demo == nil, hasGameCenter, !triedQuietly, GKLocalPlayer.local.isAuthenticated,
              PlayerProfile.shared.me != nil, !PlayerProfile.shared.needsProfile else { return }
        if !isLoaded { try? await load() }
        guard isLoaded, Self.mayLinkQuietly(
            tried: triedQuietly, signedIn: GKLocalPlayer.local.isAuthenticated, methods: methods, links: links.map(\.provider),
            turnedOff: defaults.bool(forKey: Self.quietOffKey)
        ) else { return }
        triedQuietly = true
        guard let proof = try? await gameCenterProof(),
              let reply: Reply = try? await identity.call("POST", "v1/links/gamecenter", body: proof),
              case let .conflict(conflict) = try? finish(reply, for: .gamecenter),
              conflict.found.id != defaults.string(forKey: Self.notNowKey),
              // Theirs is another profile of this phone.
              PhonePlayers.shared.list.player(conflict.found.id, besides: owner) == nil else { return }
        found = conflict
    }

    /// Not Now on Home's question: that profile isn't asked about again. The Account page still links it.
    func notNow(_ conflict: Conflict) {
        guard found == conflict else { return }
        defaults.set(conflict.found.id, forKey: Self.notNowKey)
        found = nil
    }

    // MARK: - Proofs

    private struct GameCenterProof: Encodable {
        let playerId: String
        let publicKeyUrl: String
        let signature: String
        let salt: String
        let timestamp: UInt64
        /// Their Game Center name, to show them which account is linked.
        let name: String
    }

    /// Apple signs who the player is, for the relay to check.
    private func gameCenterProof() async throws -> GameCenterProof {
        let player = GKLocalPlayer.local
        guard player.isAuthenticated else {
            throw PlayerIdentity.Failure.refused("Sign in to Game Center in the Settings app first.")
        }
        do {
            let (url, signature, salt, timestamp) = try await player.fetchItemsForIdentityVerificationSignature()
            return GameCenterProof(
                playerId: player.teamPlayerID, publicKeyUrl: url.absoluteString,
                signature: signature.base64EncodedString(), salt: salt.base64EncodedString(), timestamp: timestamp,
                name: player.alias
            )
        } catch {
            throw PlayerIdentity.Failure.refused("Game Center didn't answer. Try again in a moment.")
        }
    }

    private struct AppleProof: Encodable {
        let identityToken: String
        let challenge: String
        var authorizationCode: String?
    }

    /// The Sign in with Apple sheet. No name or email is asked for.
    private func appleProof() async throws -> AppleProof {
        let challenge = try await identity.fetchChallenge()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        // Only to show which Apple Account is linked: the relay keeps a masked form, or "Hidden email".
        request.requestedScopes = [.email]
        // Comes back inside the signed token: the relay knows it's for this sign-in.
        request.nonce = challenge
        let credential = try await AppleSheet().run(request)
        guard let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            throw PlayerIdentity.Failure.refused("Sign in with Apple didn't work. Try again.")
        }
        return AppleProof(
            identityToken: token, challenge: challenge,
            authorizationCode: credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        )
    }

    private struct GoogleProof: Encodable {
        let idToken: String
        let challenge: String
    }

    /// Google's sign-in page in the system's web sheet, then its token for the relay.
    private func googleProof() async throws -> (GoogleProof, photo: URL?) {
        let challenge = try await identity.fetchChallenge()
        let ask = GoogleSignIn.Ask(nonce: challenge)
        let token = try await GoogleSignIn.token(for: ask)
        return (GoogleProof(idToken: token, challenge: challenge), GoogleSignIn.photoURL(in: token, nonce: challenge))
    }

    // MARK: - Simulator checks

    /// `-accountDemo page | conflict`: the Account page with made-up links and no relay.
    private(set) lazy var demo: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "accountDemo")
        #else
        return nil
        #endif
    }()

    private func loadDemo() {
        guard !isLoaded else { return }
        take(Reply(
            links: [
                Link(provider: "gamecenter", since: Date.now.timeIntervalSince1970 * 1000 - 86_400_000 * 12, label: "LowRoller"),
                Link(provider: "email", since: Date.now.timeIntervalSince1970 * 1000, label: "mu•••r@gmail.com"),
                Link(provider: "google", since: Date.now.timeIntervalSince1970 * 1000, label: "mu•••r@gmail.com"),
            ],
            methods: ["gamecenter", "apple", "google", "email"]
        ))
    }

    private func demoConflict(_ provider: Provider) -> Outcome {
        .conflict(Self.demoConflict(provider))
    }

    static func demoConflict(_ provider: Provider) -> Conflict {
        Conflict(
            provider: provider,
            found: Card(id: "7KQM2X", name: "Swift Otter", avatar: nil, friends: 14),
            mine: Card(id: "HAF648", name: "Player", avatar: nil, friends: 2, goes: true),
            ticket: "demo"
        )
    }
}

/// One showing of the Sign in with Apple sheet.
@MainActor
private final class AppleSheet: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var waiting: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

    func run(_ request: ASAuthorizationAppleIDRequest) async throws -> ASAuthorizationAppleIDCredential {
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            controller.performRequests()
        }
    }

    private func end(_ result: Result<ASAuthorizationAppleIDCredential, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated {
            if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                end(.success(credential))
            } else {
                end(.failure(PlayerIdentity.Failure.refused("Sign in with Apple didn't work. Try again.")))
            }
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated {
            let code = (error as? ASAuthorizationError)?.code
            if code == .canceled {
                end(.failure(AccountLinks.Stopped()))
            } else {
                end(.failure(PlayerIdentity.Failure.refused("Sign in with Apple didn't work. Try again.")))
            }
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

/// Google's sign-in for an installed app: its web page, then a one-time code traded for a token
/// that Google signed. No Google library, and no secret in the app: the page comes back to the
/// app by the client's own URL scheme, and a verifier only this sign-in knows guards the trade.
enum GoogleSignIn {
    /// "Stay Low iOS" in the Google console. The relay takes tokens made for it (`GOOGLE_CLIENT_IDS`).
    static let clientID = "381802756791-9e4ck1l2cbmiutqqtvg34chj5ld5sc1s.apps.googleusercontent.com"
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!

    /// The client ID backwards, as Google wants it for coming back to an iPhone app.
    static var scheme: String { clientID.split(separator: ".").reversed().joined(separator: ".") }
    static var redirect: String { scheme + ":/oauth2redirect" }

    /// Google's page in the system's web sheet, then the token Google signed.
    @MainActor
    static func token(for ask: Ask) async throws -> String {
        let back = try await GoogleSheet().run(ask.url, scheme: scheme)
        let failed = PlayerIdentity.Failure.refused("Google sign-in didn't work. Try again.")
        guard let code = ask.code(in: back) else {
            // "Cancel" on Google's own page comes back as an error, not as a closed sheet.
            if wasDenied(back) { throw AccountLinks.Stopped() }
            throw failed
        }
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(ask.trade(code).utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { throw unreachable }
        struct Tokens: Decodable { let id_token: String }
        guard (response as? HTTPURLResponse)?.statusCode == 200, let tokens = try? JSONDecoder().decode(Tokens.self, from: data) else { throw failed }
        return tokens.id_token
    }

    private static let unreachable = PlayerIdentity.Failure.refused("Couldn't reach Google. Check your connection.")

    /// The photo of the account the player picks. It links nothing, and the relay hears nothing of it.
    @MainActor
    static func photo() async throws -> UIImage {
        #if DEBUG
        // Simulator checks: `-accountDemo` has a made-up photo and no Google.
        if UserDefaults.standard.string(forKey: "accountDemo") != nil { return demoPhoto }
        #endif
        let ask = Ask(nonce: Ask.random(), scope: "openid profile")
        guard let url = photoURL(in: try await token(for: ask), nonce: ask.nonce) else { throw none }
        return try await photo(at: url)
    }

    private static let none = PlayerIdentity.Failure.refused("That Google account has no photo.")

    static func photo(at url: URL) async throws -> UIImage {
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)) else { throw unreachable }
        guard (response as? HTTPURLResponse)?.statusCode == 200, let photo = OwnPhoto.square(data) else { throw none }
        return photo
    }

    /// Where the photo is, from a token that came straight from Google for this sign-in.
    static func photoURL(in token: String, nonce: String) -> URL? {
        struct Claims: Decodable {
            let nonce: String?
            let picture: String?
        }
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var body = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        body += String(repeating: "=", count: (4 - body.count % 4) % 4)
        guard let data = Data(base64Encoded: body), let claims = try? JSONDecoder().decode(Claims.self, from: data),
              claims.nonce == nonce, let picture = claims.picture else { return nil }
        // Google gives a small one, 96 across, and says so at the end of the address.
        let large = picture.replacingOccurrences(of: #"=s\d+-c$"#, with: "=s\(OwnPhoto.side)-c", options: .regularExpression)
        guard let url = URL(string: large), url.scheme == "https", url.host()?.hasSuffix(".googleusercontent.com") == true else { return nil }
        return url
    }

    #if DEBUG
    private static var demoPhoto: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 65, y: 40, width: 70, height: 70))
            context.cgContext.fillEllipse(in: CGRect(x: 30, y: 125, width: 140, height: 140))
        }
    }
    #endif

    static func wasDenied(_ back: URL) -> Bool {
        URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "error" && $0.value == "access_denied" } ?? false
    }

    /// One sign-in.
    struct Ask {
        /// The relay's challenge: Google puts it in the token, so the relay knows the token is for this sign-in.
        let nonce: String
        let verifier: String
        let state: String
        let scope: String

        /// Linking asks for who they are, their address, which the relay masks, and their photo, which stays on this phone.
        init(nonce: String, scope: String = "openid email profile", verifier: String = Ask.random(), state: String = Ask.random()) {
            self.nonce = nonce
            self.scope = scope
            self.verifier = verifier
            self.state = state
        }

        static func random() -> String {
            var bytes = [UInt8](repeating: 0, count: 32)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            return base64URL(Data(bytes))
        }

        static func base64URL(_ data: Data) -> String {
            data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }

        /// Google's page.
        var url: URL {
            var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
            parts.queryItems = [
                URLQueryItem(name: "client_id", value: GoogleSignIn.clientID),
                URLQueryItem(name: "redirect_uri", value: GoogleSignIn.redirect),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "scope", value: scope),
                URLQueryItem(name: "nonce", value: nonce),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "code_challenge", value: Ask.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                // Which account, every time: a phone often has several.
                URLQueryItem(name: "prompt", value: "select_account"),
            ]
            return parts.url!
        }

        /// The one-time code in what came back, if it answers this sign-in.
        func code(in back: URL) -> String? {
            let items = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let value = { (name: String) in items.first { $0.name == name }?.value }
            guard value("state") == state, let code = value("code"), !code.isEmpty else { return nil }
            return code
        }

        /// The form that trades the code for the token.
        func trade(_ code: String) -> String {
            var form = URLComponents()
            form.queryItems = [
                URLQueryItem(name: "client_id", value: GoogleSignIn.clientID),
                URLQueryItem(name: "code", value: code),
                URLQueryItem(name: "code_verifier", value: verifier),
                URLQueryItem(name: "grant_type", value: "authorization_code"),
                URLQueryItem(name: "redirect_uri", value: GoogleSignIn.redirect),
            ]
            return (form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        }
    }
}

/// The system's web sign-in sheet.
@MainActor
private final class GoogleSheet: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func run(_ url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { back, error in
                if let back {
                    continuation.resume(returning: back)
                } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                    continuation.resume(throwing: AccountLinks.Stopped())
                } else {
                    continuation.resume(throwing: PlayerIdentity.Failure.refused("Google sign-in didn't work. Try again."))
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                continuation.resume(throwing: PlayerIdentity.Failure.refused("Google sign-in didn't work. Try again."))
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
