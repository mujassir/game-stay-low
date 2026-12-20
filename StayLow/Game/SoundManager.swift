import AVFoundation
import Foundation

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    /// The same track plays everywhere; only a run speeds it up.
    enum Mode {
        /// While a run is moving (and its countdown).
        case game
        /// Every other screen: menus, tutorial, pause and Game Over.
        case menu
    }

    /// Loudest music volume; the Settings slider scales it.
    private static let fullMusicVolume: Float = 0.9
    private static let fadeDuration: TimeInterval = 0.6
    /// From dying to the music coming back; covers the death sound.
    private static let deathPause: TimeInterval = 5

    /// Pickups can come in quick bursts; closer ones share one sound.
    private static let pickupInterval: TimeInterval = 0.06

    private var musicPlayer: AVAudioPlayer?
    private var topDeathPlayer: AVAudioPlayer?
    private var bottomDeathPlayer: AVAudioPlayer?
    private var burstPlayer: AVAudioPlayer?
    /// Taken in turn so quick pickups overlap instead of cutting each other off.
    private var pickupPlayers: [AVAudioPlayer] = []
    private var nextPickupPlayer = 0
    private var lastPickupTime: TimeInterval = 0
    private let effectsQueue = DispatchQueue(label: "staylow.effects", qos: .userInteractive)
    private var mode: Mode = .menu
    private var gameRate: Float = 1
    private var fadeOutTask: Task<Void, Never>?
    /// Waits out the pause after dying.
    private var deathTask: Task<Void, Never>?
    private var isConfigured = false

    private init() {}

    /// Plays the music at `mode`'s speed. Silent while music is off.
    func play(_ mode: Mode) {
        deathTask?.cancel()
        self.mode = mode
        guard AppSettings.shared.musicEnabled else { return }
        startCurrent()
    }

    /// Death sound once at the Background music volume, then the music at normal speed after a pause (sooner if a new run starts).
    func playDeath(atBottom: Bool) {
        deathTask?.cancel()
        mode = .menu
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        guard let deathPlayer = atBottom ? bottomDeathPlayer : topDeathPlayer else { return startCurrent() }
        fadeOutMusic(duration: 0.15)
        deathPlayer.volume = Float(AppSettings.shared.musicVolume)
        deathPlayer.currentTime = 0
        deathPlayer.play()
        deathTask = Task {
            try? await Task.sleep(for: .seconds(Self.deathPause))
            guard !Task.isCancelled else { return }
            startCurrent()
        }
    }

    /// In a run the music plays 4% faster every two levels (3, 5, 7…), up to 1.2× from level 11.
    func setGameLevel(_ level: Int) {
        gameRate = min(1 + 0.04 * Float((level - 1) / 2), 1.2)
        applyRate()
    }

    /// Ring, gem, Magnet or Slowdown pickup, over the music.
    func playPickup() {
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        let now = ProcessInfo.processInfo.systemUptime
        let volume = Float(AppSettings.shared.pickupVolume)
        guard volume > 0, !pickupPlayers.isEmpty, now - lastPickupTime >= Self.pickupInterval else { return }
        lastPickupTime = now
        let player = pickupPlayers[nextPickupPlayer]
        nextPickupPlayer = (nextPickupPlayer + 1) % pickupPlayers.count
        restart(player, volume: volume)
    }

    /// Starting a player can block for tens of milliseconds, so it happens off the main thread
    /// to keep the ball moving.
    private func restart(_ player: AVAudioPlayer, volume: Float = 1) {
        effectsQueue.async {
            player.volume = volume
            player.currentTime = 0
            player.play()
        }
    }

    /// Burst sound over the music.
    func playBurst() {
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        if let burstPlayer { restart(burstPlayer) }
    }

    func setBGMEnabled(_ enabled: Bool) {
        if enabled {
            startCurrent()
        } else {
            fadeOutTask?.cancel()
            deathTask?.cancel()
            topDeathPlayer?.stop()
            bottomDeathPlayer?.stop()
            let effects = pickupPlayers + [burstPlayer].compactMap { $0 }
            effectsQueue.async { effects.forEach { $0.stop() } }
            musicPlayer?.pause()
        }
    }

    private func startCurrent() {
        prepare()
        fadeOutTask?.cancel()
        fadingOut = false

        applyRate()
        guard let musicPlayer else { return }
        if !musicPlayer.isPlaying {
            musicPlayer.volume = 0
            musicPlayer.play()
        }
        musicPlayer.setVolume(musicVolume, fadeDuration: Self.fadeDuration)
    }

    private var musicVolume: Float {
        Self.fullMusicVolume * Float(AppSettings.shared.musicVolume) * (isDucked ? Self.duckedLevel : 1)
    }

    /// Music this much quieter while someone talks in voice chat.
    private static let duckedLevel: Float = 0.2
    private var isDucked = false
    /// Music fading to silence: ducking leaves it alone.
    private var fadingOut = false

    /// Voice chat: someone started or stopped talking.
    func setDucked(_ ducked: Bool) {
        guard ducked != isDucked else { return }
        isDucked = ducked
        guard let musicPlayer, musicPlayer.isPlaying, !fadingOut else { return }
        musicPlayer.setVolume(musicVolume, fadeDuration: ducked ? 0.25 : 0.8)
    }

    /// Follows the Settings slider while the music plays.
    func applyMusicVolume() {
        guard let musicPlayer, musicPlayer.isPlaying else { return }
        musicPlayer.volume = musicVolume
    }

    private func applyRate() {
        musicPlayer?.rate = mode == .game ? gameRate : 1
    }

    private func fadeOutMusic(duration: TimeInterval) {
        fadeOutTask?.cancel()
        fadingOut = true
        musicPlayer?.setVolume(0, fadeDuration: duration)
        fadeOutTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            musicPlayer?.pause()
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

        musicPlayer = player("bgm_menu", changesSpeed: true)
        musicPlayer?.numberOfLoops = -1
        topDeathPlayer = player("sfx_death")
        bottomDeathPlayer = player("sfx_death_bottom")
        burstPlayer = player("sfx_burst")
        pickupPlayers = (0..<4).compactMap { _ in player("sfx_pickup") }
    }

    private func player(_ name: String, changesSpeed: Bool = false) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.enableRate = changesSpeed
        player.prepareToPlay()
        return player
    }
}
