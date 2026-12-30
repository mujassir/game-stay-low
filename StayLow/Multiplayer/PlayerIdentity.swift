import CryptoKit
import DeviceCheck
import Foundation
import Security
import UIKit

/// Who this phone is to the relay (#62), with no sign-in screen: an App Attest key made on
/// this device, registered once with the relay, and a token from it kept in the Keychain.
/// The relay doesn't need Game Center. Simulators (no App Attest) use the relay's dev
/// sign-in, which only staging and local servers allow.
@MainActor
final class PlayerIdentity {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = PlayerIdentity()

    /// Whose, on this phone. Each has a key of their own, so the relay sees as many players.
    let owner: String

    init(owner: String = PlayerPlace.playing) { self.owner = owner }

    enum Failure: LocalizedError, Equatable {
        case offline
        case rejected(String)
        case server
        /// The relay said no in words meant for the player.
        case refused(String)

        /// A relay older than the app: it has no such call.
        var isUnknownRoute: Bool { self == .refused("not found") }

        var errorDescription: String? {
            switch self {
            case .offline: return "Couldn't reach the Stay Low server. Check your internet connection."
            case let .rejected(reason): return "The Stay Low server didn't accept this device (\(reason))."
            case .server: return "The Stay Low server had a problem. Try again in a moment."
            case let .refused(reason): return reason
            }
        }
    }

    private struct Stored: Codable {
        let token: String
        let playerId: String
        let expiresAt: TimeInterval
    }

    private var inFlight: Task<String, Error>?

    /// The relay's id for this player, once signed in.
    var playerId: String? { load()?.playerId }

    /// A token for the relay: the saved one while it's good, else a new one.
    func token(refresh: Bool = false) async throws -> String {
        if !refresh, let stored = load(), stored.expiresAt > Date().timeIntervalSince1970 + 3600 {
            return stored.token
        }
        if let inFlight { return try await inFlight.value }
        let task = Task { try await self.signIn() }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    private func signIn() async throws -> String {
        let service = DCAppAttestService.shared
        let result: Stored
        if service.isSupported {
            result = try await attestedSignIn(service)
        } else {
            result = try await post("v1/player/dev", ["deviceId": deviceId()])
        }
        save(result)
        return result.token
    }

    private func attestedSignIn(_ service: DCAppAttestService) async throws -> Stored {
        if let keyId = Keychain.read(keyIdAccount) {
            do {
                // A key registered before: sign a fresh challenge with it.
                let challenge = try await fetchChallenge()
                let assertion = try await service.generateAssertion(keyId, clientDataHash: Self.hash(challenge))
                return try await post("v1/token", [
                    "keyId": keyId,
                    "assertion": assertion.base64EncodedString(),
                    "challenge": challenge
                ])
            } catch let error as DCError where error.code == .invalidKey {
                // Reinstalled (the Keychain kept the id, iOS dropped the key): a new key.
            } catch Failure.rejected {
                // The relay doesn't know or accept that key any more: a new key.
            }
            Keychain.delete(keyIdAccount)
        }
        let keyId = try await service.generateKey()
        let challenge = try await fetchChallenge()
        let attestation: Data
        do {
            attestation = try await service.attestKey(keyId, clientDataHash: Self.hash(challenge))
        } catch {
            throw Failure.rejected("App Attest: \(error.localizedDescription)")
        }
        let result: Stored = try await post("v1/player", [
            "keyId": keyId,
            "attestation": attestation.base64EncodedString(),
            "challenge": challenge
        ])
        Keychain.write(keyId, account: keyIdAccount)
        return result
    }

    /// A fresh challenge from the relay: for App Attest here, and for a sign-in to link (`AccountLinks`).
    func fetchChallenge() async throws -> String {
        struct Reply: Decodable { let challenge: String }
        let reply: Reply = try await request(URLRequest(url: RelayConfig.baseURL.appending(path: "v1/challenge")))
        return reply.challenge
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: String]) async throws -> T {
        var request = URLRequest(url: RelayConfig.baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await self.request(request)
    }

    private func request<T: Decodable>(_ request: URLRequest) async throws -> T {
        var request = request
        request.timeoutInterval = 10
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Failure.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200:
            guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw Failure.server }
            return value
        case 400..<500:
            throw Failure.rejected((try? JSONDecoder().decode(Problem.self, from: data))?.error ?? "\(status)")
        default:
            throw Failure.server
        }
    }

    /// A call to the relay as this player (#71). An old token gets one retry with a new one.
    func call<Reply: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], body: (some Encodable)? = String?.none) async throws -> Reply {
        let url = RelayConfig.baseURL.appending(path: path)
        var request = URLRequest(url: query.isEmpty ? url : url.appending(queryItems: query))
        request.httpMethod = method
        request.timeoutInterval = 10
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        for attempt in 0..<2 {
            request.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization")
            guard let (data, response) = try? await URLSession.shared.data(for: request) else {
                try Task.checkCancellation()
                throw Failure.offline
            }
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200:
                guard let value = try? JSONDecoder().decode(Reply.self, from: data) else { throw Failure.server }
                return value
            case 401 where attempt == 0:
                tokenRejected()
            case 400..<500:
                guard let problem = try? JSONDecoder().decode(Problem.self, from: data) else { throw Failure.server }
                throw Failure.refused(problem.error)
            default:
                throw Failure.server
            }
        }
        throw Failure.server
    }

    private struct Problem: Decodable { let error: String }

    /// What App Attest signs: SHA-256 of the challenge, as the relay checks it.
    private static func hash(_ challenge: String) -> Data {
        Data(SHA256.hash(data: Data(challenge.utf8)))
    }

    /// Simulators: a random id kept in the Keychain (the relay hashes it).
    private func deviceId() -> String {
        if let id = Keychain.read(deviceIdAccount) { return id }
        let id = UUID().uuidString
        Keychain.write(id, account: deviceIdAccount)
        return id
    }

    private var keyIdAccount: String { PlayerPlace.account(Keychain.keyId, of: owner) }
    private var tokenAccount: String { PlayerPlace.account(Keychain.token, of: owner) }
    private var deviceIdAccount: String { PlayerPlace.account(Keychain.deviceId, of: owner) }

    private func load() -> Stored? {
        guard let text = Keychain.read(tokenAccount) else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: Data(text.utf8))
    }

    private func save(_ stored: Stored) {
        guard let data = try? JSONEncoder().encode(stored) else { return }
        Keychain.write(String(decoding: data, as: UTF8.self), account: tokenAccount)
    }

    /// The saved token stopped working (the relay said so): forget it.
    func tokenRejected() {
        Keychain.delete(tokenAccount)
    }
}

/// Where the relay is: `-relayURL http://localhost:8787` as a launch argument for a local
/// `wrangler dev`, else the build's `StayLowRelayURL` (staging for Debug, production for Release).
enum RelayConfig {
    static var baseURL: URL {
        if let override = UserDefaults.standard.string(forKey: "relayURL"), let url = URL(string: override) {
            return url
        }
        let configured = Bundle.main.object(forInfoDictionaryKey: "StayLowRelayURL") as? String
        return URL(string: configured ?? "") ?? URL(string: "https://staylow-relay.invalid")!
    }

    /// The live line for invites.
    static var inboxURL: URL { webSocket("v1/inbox").url! }

    private static func webSocket(_ path: String) -> URLComponents {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        return components
    }

    static func roomURL(code: String, role: RelayClient.Role, member: String) -> URL {
        var components = webSocket("v1/rooms/\(code)")
        components.queryItems = [URLQueryItem(name: "role", value: role.rawValue), URLQueryItem(name: "member", value: member),
                                 // The other guests' balls straight from the relay, not by way of the captain.
                                 URLQueryItem(name: "copies", value: "1")]
        return components.url!
    }
}

/// This device's Keychain, for the relay's key id and token. Not synced to other devices:
/// an App Attest key belongs to one device.
enum Keychain {
    private static let service = "com.mujassir.staylow.relay"

    // What each player has here, named by `PlayerPlace.account`.
    static let keyId = "appAttestKeyId"
    static let token = "relayToken"
    static let deviceId = "devDeviceId"
    static let secret = "profileSecret"
    static let playerAccounts = [keyId, token, deviceId, secret]

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// `movesToNewPhone`: goes along when the player sets up a new iPhone from this one.
    static func write(_ value: String, account: String, movesToNewPhone: Bool = false) {
        delete(account)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: movesToNewPhone ? kSecAttrAccessibleAfterFirstUnlock : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(value.utf8)
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
