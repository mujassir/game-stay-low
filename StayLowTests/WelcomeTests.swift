import XCTest
@testable import Stay_Low

/// The relay, played by the test.
private final class FakeRelay: URLProtocol {
    nonisolated(unsafe) static var isOnline = true
    nonisolated(unsafe) static var refusal: (status: Int, error: String)?
    /// The bodies sent to `POST v1/profile`.
    nonisolated(unsafe) static var saved: [[String: Any]] = []

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == RelayConfig.baseURL.host() }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard Self.isOnline else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        var status = 200
        var reply: [String: Any] = [:]
        switch request.url!.path() {
        case "/v1/player/dev": reply = ["token": "t", "playerId": "p", "expiresAt": Date().timeIntervalSince1970 + 86_400]
        case "/v1/profile":
            if let refusal = Self.refusal {
                status = refusal.status
                reply = ["error": refusal.error]
            } else {
                let body = Self.body(of: request)
                Self.saved.append(body)
                reply = ["id": "HAF648", "name": body["name"] ?? "Nana", "findable": body["findable"] ?? false]
            }
        default: break
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: reply))
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func body(of request: URLRequest) -> [String: Any] {
        guard let stream = request.httpBodyStream else { return [:] }
        stream.open()
        defer { stream.close() }
        return (try? JSONSerialization.jsonObject(with: stream)) as? [String: Any] ?? [:]
    }
}

@MainActor
final class WelcomeTests: XCTestCase {
    private var played = PhoneProfile.first
    private var identity: PlayerIdentity!

    override func setUp() async throws {
        played = PlayerPlace.playing
        identity = PlayerIdentity.shared
        PlayerPlace.playing = "test"
        PlayerPlace.forget("test")
        PlayerIdentity.shared = PlayerIdentity()
        FakeRelay.isOnline = true
        FakeRelay.refusal = nil
        FakeRelay.saved = []
        URLProtocol.registerClass(FakeRelay.self)
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(FakeRelay.self)
        PlayerPlace.forget("test")
        PlayerIdentity.shared = identity
        PlayerPlace.playing = played
    }

    func testOneTapMakesAQuietProfile() async throws {
        let profile = PlayerProfile()
        XCTAssertTrue(profile.wantsWelcome)
        let isMade = try await profile.welcome(as: "SwiftFox48")
        XCTAssertTrue(isMade)
        XCTAssertEqual(profile.me?.id, "HAF648")
        XCTAssertFalse(profile.needsProfile)
        XCTAssertFalse(profile.wantsWelcome)
        XCTAssertNil(profile.wantedName)
        XCTAssertTrue(profile.isQuiet)
        XCTAssertEqual(FakeRelay.saved.count, 1)
        XCTAssertEqual(FakeRelay.saved.first?["name"] as? String, "SwiftFox48")
        XCTAssertEqual(FakeRelay.saved.first?["findable"] as? Bool, false)
        XCTAssertTrue(UserDefaults.player.bool(forKey: "links.gamecenter.off"), "Game Center isn't linked by itself")

        profile.wake()
        XCTAssertFalse(profile.isQuiet)
        XCTAssertFalse(PlayerProfile().isQuiet, "for good")
    }

    func testOfflineTheNameWaitsForTheServer() async throws {
        FakeRelay.isOnline = false
        let isMade = try await PlayerProfile().welcome(as: "SwiftFox48")
        XCTAssertFalse(isMade)

        let reopened = PlayerProfile()
        XCTAssertEqual(reopened.wantedName, "SwiftFox48")
        XCTAssertFalse(reopened.wantsWelcome, "asked only once")
        await reopened.settle()
        XCTAssertNil(reopened.me)
        XCTAssertEqual(reopened.wantedName, "SwiftFox48", "still offline")

        FakeRelay.isOnline = true
        await reopened.settle()
        XCTAssertEqual(reopened.me?.name, "SwiftFox48")
        XCTAssertNil(reopened.wantedName)
        XCTAssertTrue(reopened.isQuiet)
        await reopened.settle()
        XCTAssertEqual(FakeRelay.saved.count, 1, "made once")
    }

    func testANoFromTheServerIsSaidAndNotTriedAgain() async {
        FakeRelay.refusal = (403, "This player is suspended.")
        let profile = PlayerProfile()
        do {
            _ = try await profile.welcome(as: "SwiftFox48")
            XCTFail("no answer to show")
        } catch {
            XCTAssertEqual(error.localizedDescription, "This player is suspended.")
        }
        XCTAssertNil(profile.wantedName)
    }

    func testClosedOrLoggedOutItStaysAway() async throws {
        let profile = PlayerProfile()
        profile.skipWelcome()
        XCTAssertFalse(profile.wantsWelcome)
        XCTAssertFalse(PlayerProfile().wantsWelcome, "also after the game is opened again")
        await profile.settle()
        XCTAssertTrue(FakeRelay.saved.isEmpty, "nothing is sent without a yes")

        PlayerPlace.forget("test")
        let other = PlayerProfile()
        try await other.make(name: "Ana", findable: true)
        XCTAssertFalse(other.isQuiet, "made on its own page")
        other.forgetHere()
        XCTAssertTrue(other.needsProfile)
        XCTAssertFalse(other.wantsWelcome)
    }

    func testAQuietPlayerLooksForInvitesNowAndThen() {
        let now = Date()
        XCTAssertTrue(PlayerProfile.isQuietLookDue(last: nil, now: now))
        XCTAssertFalse(PlayerProfile.isQuietLookDue(last: now.addingTimeInterval(-60), now: now))
        XCTAssertTrue(PlayerProfile.isQuietLookDue(last: now.addingTimeInterval(-600), now: now))
    }

    func testPlayStartsTheMapUntilAnotherModeIsPlayed() {
        XCTAssertEqual(LastPlayed.mode, .map)
        LastPlayed.mode = .arcade
        XCTAssertEqual(LastPlayed.mode, .arcade)
    }
}
