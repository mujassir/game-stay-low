import Foundation
import os

/// Quick Match (#64): wait in the relay's queue for a game mode until it groups us with
/// strangers, then play exactly like a code join. The matchmaker picks the room code and
/// who is captain (whoever waited longest); the captain hosts the room, the others join it.
@MainActor
final class QuickMatch: NSObject, ObservableObject {
    static let shared = QuickMatch()
    private static let log = Logger(subsystem: "com.mujassir.staylow", category: "quickmatch")

    enum State: Equatable {
        case idle
        /// In the queue; `waiting` counts everyone in it, us included.
        case searching(waiting: Int)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    /// The mode to queue for; the captain's lobby starts with it.
    @Published var mode: MatchMode = .survive

    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var retriedToken = false

    var isSearching: Bool {
        if case .searching = state { return true }
        return false
    }

    func find() {
        guard !isSearching else { return }
        retriedToken = false
        state = .searching(waiting: 1)
        Task { await open() }
    }

    func cancel() {
        close()
        state = .idle
    }

    func dismissFailure() {
        if case .failed = state { state = .idle }
    }

    private func open() async {
        let token: String
        do {
            token = try await PlayerIdentity.shared.token()
        } catch {
            fail(error.localizedDescription)
            return
        }
        guard isSearching else { return }
        var components = URLComponents(url: RelayConfig.baseURL.appending(path: "v1/match"), resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.queryItems = [
            URLQueryItem(name: "mode", value: mode.rawValue),
            URLQueryItem(name: "v", value: String(NetMsg.protocolVersion))
        ]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let session = URLSession(configuration: .default)
        let task = session.webSocketTask(with: request)
        self.session = session
        self.task = task
        task.resume()
        Self.log.notice("Quick Match: queueing for \(self.mode.rawValue, privacy: .public)")
        receive(on: task)
    }

    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === task else { return }
                switch result {
                case let .success(.string(text)):
                    self.handle(text)
                    if self.task === task { self.receive(on: task) }
                case .success:
                    self.receive(on: task)
                case .failure:
                    self.dropped(task)
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard text.hasPrefix("!"),
              let event = try? JSONDecoder().decode(Event.self, from: Data(text.dropFirst().utf8))
        else { return }
        switch event.t {
        case "waiting":
            state = .searching(waiting: max(1, event.count ?? 1))
        case "matched":
            guard let code = event.code, let role = event.role else { return }
            Self.log.notice("Quick Match: \(code, privacy: .public) as \(role, privacy: .public), \(event.size ?? 0) players")
            close()
            state = .idle
            NearbyMatch.shared.beginQuickMatch(code: code, isCaptain: role == "host", mode: mode, size: event.size ?? 2)
        case "timeout":
            close()
            fail("No one's playing \(mode.title) right now. Try another game, or share an invite link with a friend.")
        default:
            break
        }
    }

    /// The socket ended without a match: a stale token gets one more try.
    private func dropped(_ task: URLSessionWebSocketTask) {
        let status = (task.response as? HTTPURLResponse)?.statusCode
        close()
        guard isSearching else { return }
        if status == 401, !retriedToken {
            retriedToken = true
            PlayerIdentity.shared.tokenRejected()
            Task { await open() }
            return
        }
        fail(status == nil ? PlayerIdentity.Failure.offline.localizedDescription : "Quick Match isn't available right now.")
    }

    private func fail(_ message: String) {
        close()
        state = .failed(message)
    }

    private func close() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        session?.finishTasksAndInvalidate()
        session = nil
    }

    private struct Event: Decodable {
        let t: String
        let count: Int?
        let code: String?
        let role: String?
        let size: Int?
    }
}
