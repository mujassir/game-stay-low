import Foundation
import UIKit

/// The live line to the relay for invites and friend requests: a WebSocket kept while the app is
/// open, so they show at once and not at the next look. The relay sends what `GET v1/invites`
/// would say whenever it changes. Without a line the app looks every second or so (`inviteWait`).
@MainActor
final class InviteLine {
    enum End: Equatable {
        /// It worked until now.
        case dropped
        /// Never got in; the status is nil when there was no answer.
        case refused(Int?)
    }

    private(set) var isOpen = false {
        didSet { if isOpen != oldValue { onChange?(isOpen) } }
    }
    var onChange: ((Bool) -> Void)?
    var onText: ((String) -> Void)?

    private var socket: URLSessionWebSocketTask?
    private var inBackground = false

    init() {
        // iOS would leave a dead line behind; the relay should know we're gone.
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.inBackground = true
                self?.close()
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.inBackground = false }
        }
    }

    /// Keeps a line while `wanted`, until the task is cancelled.
    func run(while wanted: @MainActor () -> Bool) async {
        var misses = 0
        while !Task.isCancelled {
            guard wanted(), !inBackground else {
                misses = 0
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            let end = await connect()
            if inBackground { continue }
            misses = end == .dropped ? 0 : misses + 1
            if end == .refused(401) { PlayerIdentity.shared.tokenRejected() }
            try? await Task.sleep(for: .seconds(Self.retryWait(after: end, misses: misses, chance: .random(in: 0...1))))
        }
    }

    func close() {
        socket?.cancel(with: .goingAway, reason: nil)
    }

    /// Seconds. `chance`, 0 to 1, spreads the phones out: a relay update drops every line at once.
    nonisolated static func retryWait(after end: End, misses: Int, chance: Double) -> Double {
        switch end {
        case .dropped: return 0.5 + 4 * chance
        // An older relay without lines, no profile there, or suspended: it won't change soon.
        case .refused(403), .refused(404): return 60 + 30 * chance
        case .refused: return min(pow(2, Double(misses)), 30) * (0.5 + 0.5 * chance)
        }
    }

    /// One line from start to end.
    private func connect() async -> End {
        guard let token = try? await PlayerIdentity.shared.token() else { return .refused(nil) }
        guard !Task.isCancelled, !inBackground else { return .dropped }
        var request = URLRequest(url: RelayConfig.inboxURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        // The line is quiet for hours; `watch` finds the dead ones.
        request.timeoutInterval = 24 * 60 * 60
        let session = URLSession(configuration: .ephemeral)
        let socket = session.webSocketTask(with: request)
        self.socket = socket
        socket.resume()
        let watch = Task { await self.watch(socket) }
        var worked = false
        await withTaskCancellationHandler {
            do {
                while true {
                    if case let .string(text) = try await socket.receive() {
                        isOpen = true
                        onText?(text)
                    }
                }
            } catch {}
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
        worked = isOpen
        watch.cancel()
        self.socket = nil
        isOpen = false
        session.invalidateAndCancel()
        return worked ? .dropped : .refused((socket.response as? HTTPURLResponse)?.statusCode)
    }

    /// The first ping's answer says we're in; one without an answer ends the line. The relay
    /// doesn't count pings.
    private func watch(_ socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            let ping = Ping()
            socket.sendPing { error in
                guard error == nil else { return }
                Task { @MainActor in
                    ping.answered = true
                    if self.socket === socket { self.isOpen = true }
                }
            }
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            guard ping.answered else {
                socket.cancel(with: .goingAway, reason: nil)
                return
            }
            try? await Task.sleep(for: .seconds(12))
        }
    }

    @MainActor
    private final class Ping {
        var answered = false
    }
}
