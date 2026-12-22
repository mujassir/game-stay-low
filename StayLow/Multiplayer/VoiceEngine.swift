import AVFoundation
import Foundation
import WebRTC

/// One WebRTC connection for voice chat (#63) and the phone's audio session with it.
/// Everything here can block for a good part of a second (starting the microphone, closing
/// a connection), so it all runs on one queue of its own, never on the main thread.
actor VoiceEngine {
    /// Shared by every engine: an old connection closes before the next one opens.
    private static let queue = DispatchSerialQueue(label: "staylow.voice", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { Self.queue.asUnownedSerialExecutor() }

    /// Slow to make, so made once and kept.
    private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        return RTCPeerConnectionFactory()
    }()
    private static let iceServers = ["stun:stun.cloudflare.com:3478"]
    private static let noConstraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    enum Event: Sendable {
        case connected
        case failed
        /// Another player's track started: apply who we hear and how loud.
        case receiving
    }

    private var connection: RTCPeerConnection?
    private var mic: RTCAudioTrack?
    private var observer: Observer?

    /// Sets up the audio, the connection and our microphone. Returns the offer for the SFU.
    func open(muted: Bool, onEvent: @escaping @Sendable (Event) -> Void) async throws -> (offer: String, mid: String) {
        activateAudio()
        let config = RTCConfiguration()
        config.iceServers = [RTCIceServer(urlStrings: Self.iceServers)]
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        let observer = Observer(onEvent: onEvent)
        guard let connection = Self.factory.peerConnection(with: config, constraints: Self.noConstraints, delegate: observer) else {
            throw VoiceError.server(nil)
        }
        self.observer = observer
        self.connection = connection
        let mic = Self.factory.audioTrack(with: Self.factory.audioSource(with: Self.noConstraints), trackId: "mic")
        mic.isEnabled = !muted
        self.mic = mic
        let sendOnly = RTCRtpTransceiverInit()
        sendOnly.direction = .sendOnly
        guard let transceiver = connection.addTransceiver(with: mic, init: sendOnly) else { throw VoiceError.server(nil) }
        let offer = try await connection.makeOffer()
        try await connection.applyLocal(offer)
        return (try await gatheredDescription(), transceiver.mid)
    }

    func accept(answer: String) async throws {
        guard let connection else { throw CancellationError() }
        try await connection.applyRemote(RTCSessionDescription(type: .answer, sdp: answer))
    }

    /// Our answer to the SFU's offer of more tracks.
    func answer(to offer: String) async throws -> String {
        guard let connection else { throw CancellationError() }
        try await connection.applyRemote(RTCSessionDescription(type: .offer, sdp: offer))
        let answer = try await connection.makeAnswer()
        try await connection.applyLocal(answer)
        return try await gatheredDescription()
    }

    func setMuted(_ muted: Bool) {
        mic?.isEnabled = !muted
    }

    /// Everyone's volume, and the tracks (by mid) this phone doesn't want to hear.
    func setHearing(volume: Double, silenced: Set<String>) {
        for transceiver in connection?.transceivers ?? [] {
            guard let track = transceiver.receiver.track as? RTCAudioTrack else { continue }
            track.isEnabled = !silenced.contains(transceiver.mid)
            track.source.volume = volume
        }
    }

    /// Loudest incoming voice (0…1), from WebRTC's stats.
    func loudest(except silenced: Set<String>) async -> Double {
        guard let connection else { return 0 }
        return await withCheckedContinuation { continuation in
            connection.statistics { report in
                let levels = report.statistics.values.compactMap { stat -> Double? in
                    guard stat.type == "inbound-rtp", (stat.values["kind"] as? String) == "audio",
                          !silenced.contains(stat.values["mid"] as? String ?? "")
                    else { return nil }
                    return (stat.values["audioLevel"] as? NSNumber)?.doubleValue
                }
                continuation.resume(returning: levels.max() ?? 0)
            }
        }
    }

    /// Ends the connection and gives the audio back to the game.
    func close() {
        guard let connection else { return }
        self.connection = nil
        mic = nil
        connection.close()
        observer = nil
        restoreAudio()
    }

    /// The local SDP with its candidates: all of them, or those found in a second and a half.
    private func gatheredDescription() async throws -> String {
        for _ in 0..<30 where connection?.iceGatheringState != .complete {
            try await Task.sleep(for: .milliseconds(50))
        }
        guard let local = connection?.localDescription else { throw CancellationError() }
        return local.sdp
    }

    // MARK: - Audio session

    /// Voice wants the mic and echo cancellation; game sounds keep playing alongside.
    /// Again on return to the app: iOS doesn't let the mic start in the background.
    func activateAudio() {
        let config = RTCAudioSessionConfiguration.webRTC()
        config.category = AVAudioSession.Category.playAndRecord.rawValue
        config.mode = AVAudioSession.Mode.voiceChat.rawValue
        config.categoryOptions = [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
        RTCAudioSessionConfiguration.setWebRTC(config)
        let session = RTCAudioSession.sharedInstance()
        session.lockForConfiguration()
        try? session.setConfiguration(config, active: true)
        session.unlockForConfiguration()
    }

    /// Back to the game's own setting (SoundManager): ambient, mixed with other audio.
    private func restoreAudio() {
        let session = RTCAudioSession.sharedInstance()
        session.lockForConfiguration()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        session.unlockForConfiguration()
    }

    /// WebRTC's callbacks, from its own threads.
    private final class Observer: NSObject, RTCPeerConnectionDelegate {
        let onEvent: @Sendable (Event) -> Void

        init(onEvent: @escaping @Sendable (Event) -> Void) {
            self.onEvent = onEvent
        }

        func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
            switch newState {
            case .connected: onEvent(.connected)
            case .failed: onEvent(.failed)
            default: break
            }
        }

        func peerConnection(_ peerConnection: RTCPeerConnection, didStartReceivingOn transceiver: RTCRtpTransceiver) {
            onEvent(.receiving)
        }

        func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
        func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
        func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}
    }
}

enum VoiceError: Error {
    /// The relay or the SFU had a problem; the HTTP status when there was one.
    case server(Int?)
    /// Voice is off on the relay: no use asking again.
    case unavailable
}

/// The completion-handler calls, awaited.
private extension RTCPeerConnection {
    static let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    func makeOffer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            offer(for: Self.constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) } else { continuation.resume(throwing: error ?? VoiceError.server(nil)) }
            }
        }
    }

    func makeAnswer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            answer(for: Self.constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) } else { continuation.resume(throwing: error ?? VoiceError.server(nil)) }
            }
        }
    }

    func applyLocal(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            setLocalDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    func applyRemote(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            setRemoteDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}
