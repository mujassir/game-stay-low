import Foundation

/// One WebSocket to a relay room (#62). The captain hosts the room; guests join it with its
/// code. NetMsg lines go through unchanged: a guest's go to the captain tagged with the
/// guest's short peer id, and the captain addresses each guest by that id. Not final: tests join
/// phones through a room in memory.
@MainActor
class RelayClient: NSObject {
    enum Role: String {
        case host
        case guest
    }

    enum Event: Equatable {
        /// Host: the room is ours, friends can join with the code.
        case hosting
        /// Guest: in the room; `peer` is how the captain knows us.
        case welcome(peer: String)
        /// Host: a guest came in.
        case join(peer: String, copies: Bool)
        /// Host: a guest left.
        case left(peer: String)
        /// Guest: the captain left, the room is closed.
        case hostLeft
        /// Everyone: who's in the room's voice chat now (#63).
        case voice([VoicePeer])
        /// Everyone: public player IDs by id in the game, to report or block (#66).
        case players([String: String])
        /// The room said no: "notFound", "full", "taken", "noProfile", "suspended" or "unavailable".
        case refused(String)
        /// A NetMsg line: from a guest (`peer`) for the captain, or from the captain (nil).
        case line(peer: String?, String)
        /// Gone, for whatever reason (refusals and host left come first). `reason` when
        /// we never got in, to show the player.
        case closed(reason: String?)
    }

    let code: String
    let role: Role
    /// Our id in the game (MatchPlayer.id).
    let member: String
    var onEvent: ((Event) -> Void)?

    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var isClosed = false
    private var opened = false
    private var retriedToken = false

    init(code: String, role: Role, member: String) {
        self.code = code
        self.role = role
        self.member = member
    }

    func connect() {
        Task { await open() }
    }

    private func open() async {
        let token: String
        do {
            token = try await PlayerIdentity.shared.token()
        } catch {
            finish(reason: error.localizedDescription)
            return
        }
        guard !isClosed else { return }
        var request = URLRequest(url: RelayConfig.roomURL(code: code, role: role, member: member))
        request.timeoutInterval = 10
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        let task = session.webSocketTask(with: request)
        self.session = session
        self.task = task
        task.resume()
        receive(on: task)
    }

    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, self.task === task else { return }
                switch result {
                case let .success(.string(text)):
                    self.opened = true
                    self.handle(text)
                    self.receive(on: task)
                case .success:
                    self.receive(on: task)
                case .failure:
                    self.failed(task)
                }
            }
        }
    }

    private func failed(_ task: URLSessionWebSocketTask) {
        guard !isClosed else { return }
        // Turned away before the room answered: maybe an old token. Once with a new one.
        let status = (task.response as? HTTPURLResponse)?.statusCode
        if !opened, status == 401, !retriedToken {
            retriedToken = true
            PlayerIdentity.shared.tokenRejected()
            self.task = nil
            session?.invalidateAndCancel()
            Task { await open() }
            return
        }
        finish(reason: opened ? nil : (status == nil ? PlayerIdentity.Failure.offline.localizedDescription : PlayerIdentity.Failure.server.localizedDescription))
    }

    private func handle(_ text: String) {
        if text.hasPrefix("!") {
            guard let data = text.dropFirst().data(using: .utf8),
                  let event = try? JSONDecoder().decode(RelayEvent.self, from: data)
            else { return }
            switch event.t {
            case "hosting": emit(.hosting)
            case "welcome": event.peer.map { emit(.welcome(peer: $0)) }
            case "join": event.peer.map { emit(.join(peer: $0, copies: event.copies == true)) }
            case "left": event.peer.map { emit(.left(peer: $0)) }
            case "hostLeft": emit(.hostLeft)
            case "voice": emit(.voice(event.peers ?? []))
            case "players":
                emit(.players(Dictionary((event.players ?? []).map { ($0.member, $0.id) }) { $1 }))
            case "error": emit(.refused(event.error ?? "unknown"))
            default: break
            }
            return
        }
        if role == .host {
            guard let space = text.firstIndex(of: " ") else { return }
            emit(.line(peer: String(text[..<space]), String(text[text.index(after: space)...])))
        } else {
            emit(.line(peer: nil, text))
        }
    }

    private struct RelayEvent: Decodable {
        let t: String
        let peer: String?
        let copies: Bool?
        let error: String?
        let peers: [VoicePeer]?
        let players: [Player]?

        struct Player: Decodable {
            let member: String
            let id: String
        }
    }

    /// A NetMsg line (no newline). The captain names the guest, or "*" for all.
    func send(_ line: String, to peer: String? = nil) {
        guard let task, !isClosed else { return }
        let frame = role == .host ? "\(peer ?? "*") \(line)" : line
        task.send(.string(frame)) { _ in }
    }

    /// Captain: that guest is out of the room.
    func kick(_ peer: String) {
        guard let task, !isClosed, role == .host else { return }
        task.send(.string(#"!{"t":"kick","peer":"\#(peer)"}"#)) { _ in }
    }

    /// Leaves the room (the captain's leaving closes it for everyone).
    func close() {
        guard !isClosed else { return }
        isClosed = true
        onEvent = nil
        task?.cancel(with: .normalClosure, reason: nil)
        session?.finishTasksAndInvalidate()
        task = nil
    }

    private func finish(reason: String?) {
        guard !isClosed else { return }
        isClosed = true
        task?.cancel(with: .normalClosure, reason: nil)
        session?.finishTasksAndInvalidate()
        task = nil
        let handler = onEvent
        onEvent = nil
        handler?(.closed(reason: reason))
    }

    private func emit(_ event: Event) {
        onEvent?(event)
    }
}

extension RelayClient: URLSessionWebSocketDelegate {
    nonisolated func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        MainActor.assumeIsolated {
            guard webSocketTask === self.task else { return }
            self.opened = true
        }
    }

    nonisolated func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                                didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        MainActor.assumeIsolated {
            guard webSocketTask === self.task else { return }
            self.finish(reason: nil)
        }
    }
}
