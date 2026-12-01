import AVFoundation
import Foundation

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    private var bgmPlayer: AVAudioPlayer?
    private var isConfigured = false

    private init() {}

    func prepare() {
        guard !isConfigured else { return }
        isConfigured = true

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Non-fatal — game still plays without audio session.
        }

        guard let url = Bundle.main.url(forResource: "bgm_stay_low", withExtension: "m4a") else {
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = 0.45
            player.prepareToPlay()
            bgmPlayer = player
        } catch {
            bgmPlayer = nil
        }
    }

    func startBGM() {
        prepare()
        guard AppSettings.shared.musicEnabled else { return }
        guard let bgmPlayer, !bgmPlayer.isPlaying else { return }
        bgmPlayer.play()
    }

    func stopBGM() {
        bgmPlayer?.stop()
    }

    func setBGMEnabled(_ enabled: Bool) {
        prepare()
        if enabled {
            bgmPlayer?.play()
        } else {
            bgmPlayer?.pause()
        }
    }
}
