import AVFoundation
import Foundation

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    enum Track: String, CaseIterable {
        /// While a run is moving (and its countdown).
        case game = "bgm_game"
        /// Every other screen: menus, tutorial, pause and Game Over.
        case menu = "bgm_menu"

        /// Levels even out the tracks' different mastering.
        var volume: Float {
            switch self {
            case .game: return 1
            case .menu: return 0.9
            }
        }
    }

    private static let fadeDuration: TimeInterval = 0.6
    /// From dying to the music coming back; covers the death sound.
    private static let deathPause: TimeInterval = 5

    private var players: [Track: AVAudioPlayer] = [:]
    private var topDeathPlayer: AVAudioPlayer?
    private var bottomDeathPlayer: AVAudioPlayer?
    private var burstPlayer: AVAudioPlayer?
    private var current: Track = .menu
    private var gameRate: Float = 1
    private var fadeOutTask: Task<Void, Never>?
    /// Waits out the pause after dying.
    private var deathTask: Task<Void, Never>?
    private var isConfigured = false

    private init() {}

    /// Switches to `track`, fading the other one out. Silent while music is off.
    func play(_ track: Track) {
        deathTask?.cancel()
        current = track
        guard AppSettings.shared.musicEnabled else { return }
        startCurrent()
    }

    /// Death sound once, then the menu track after a pause (sooner if a new run starts).
    func playDeath(atBottom: Bool) {
        deathTask?.cancel()
        current = .menu
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        guard let deathPlayer = atBottom ? bottomDeathPlayer : topDeathPlayer else { return startCurrent() }
        fadeOut(players.values.filter(\.isPlaying), duration: 0.15)
        deathPlayer.currentTime = 0
        deathPlayer.play()
        deathTask = Task {
            try? await Task.sleep(for: .seconds(Self.deathPause))
            guard !Task.isCancelled else { return }
            startCurrent()
        }
    }

    /// The game track plays 4% faster every two levels (3, 5, 7…), up to 1.2× from level 11.
    func setGameLevel(_ level: Int) {
        gameRate = min(1 + 0.04 * Float((level - 1) / 2), 1.2)
        players[.game]?.rate = gameRate
    }

    /// Burst sound over the music.
    func playBurst() {
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        burstPlayer?.currentTime = 0
        burstPlayer?.play()
    }

    func setBGMEnabled(_ enabled: Bool) {
        if enabled {
            startCurrent()
        } else {
            fadeOutTask?.cancel()
            deathTask?.cancel()
            topDeathPlayer?.stop()
            bottomDeathPlayer?.stop()
            burstPlayer?.stop()
            players.values.forEach { $0.pause() }
        }
    }

    private func startCurrent() {
        prepare()
        fadeOutTask?.cancel()

        if let player = players[current] {
            if !player.isPlaying {
                player.volume = 0
                player.play()
            }
            player.setVolume(current.volume, fadeDuration: Self.fadeDuration)
        }

        fadeOut(players.filter { $0.key != current && $0.value.isPlaying }.map(\.value), duration: Self.fadeDuration)
    }

    private func fadeOut(_ fading: [AVAudioPlayer], duration: TimeInterval) {
        fadeOutTask?.cancel()
        fading.forEach { $0.setVolume(0, fadeDuration: duration) }
        fadeOutTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            fading.forEach { $0.pause() }
        }
    }

    private func prepare() {
        guard !isConfigured else { return }
        isConfigured = true

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Non-fatal — game still plays without audio session.
        }

        for track in Track.allCases {
            players[track] = player(track.rawValue, changesSpeed: track == .game)
            players[track]?.numberOfLoops = -1
        }
        players[.game]?.rate = gameRate
        topDeathPlayer = player("sfx_death")
        bottomDeathPlayer = player("sfx_death_bottom")
        burstPlayer = player("sfx_burst")
    }

    private func player(_ name: String, changesSpeed: Bool = false) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.enableRate = changesSpeed
        player.prepareToPlay()
        return player
    }
}
