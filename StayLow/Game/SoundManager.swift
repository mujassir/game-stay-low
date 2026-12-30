import AVFoundation
import Foundation
import UIKit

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
    private nonisolated static let fadeDuration: TimeInterval = 0.6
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
    /// A passed level's first, second and third star, each higher.
    private var starPlayers: [AVAudioPlayer] = []
    private var winPlayer: AVAudioPlayer?
    private var nextPickupPlayer = 0
    private var lastPickupTime: TimeInterval = 0
    private let effectsQueue = DispatchQueue(label: "staylow.effects", qos: .userInteractive)
    private var mode: Mode = .menu
    private var gameRate: Float = 1
    private var fadeOutTask: Task<Void, Never>?
    /// Waits out the pause after dying.
    private var deathTask: Task<Void, Never>?
    private var isConfigured = false
    /// The music should be heard now: iOS pauses it for a call, or when voice chat changes the audio.
    private var wantsMusic = false
    private var audioCheck: Task<Void, Never>?

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            guard type == .ended else { return }
            MainActor.assumeIsolated { self?.audioSessionChanged() }
        }
        for name in [AVAudioSession.routeChangeNotification, UIApplication.didBecomeActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.audioSessionChanged() }
            }
        }
    }

    /// The phone's audio changed under us (voice chat, headphones, a call): once it settles,
    /// the music goes on if it was stopped.
    func audioSessionChanged() {
        audioCheck?.cancel()
        audioCheck = Task {
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled, wantsMusic, let musicPlayer else { return }
            let volume = musicVolume
            effectsQueue.async {
                guard !musicPlayer.isPlaying else { return }
                try? AVAudioSession.sharedInstance().setActive(true)
                musicPlayer.volume = 0
                musicPlayer.play()
                musicPlayer.setVolume(volume, fadeDuration: Self.fadeDuration)
            }
        }
    }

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

    /// The `number`th star of a passed level lands, 1 to 3.
    func playStar(_ number: Int) {
        playReward { starPlayers.indices.contains(number - 1) ? starPlayers[number - 1] : nil }
    }

    /// All three stars, a boss beaten or a new zone.
    func playWin() {
        playReward { winPlayer }
    }

    /// Follows the pickups' volume in Settings.
    private func playReward(_ player: () -> AVAudioPlayer?) {
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        let volume = Float(AppSettings.shared.pickupVolume)
        guard volume > 0, let player = player() else { return }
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

    /// A life lost: the death sound, softer, while the run and its music go on.
    func playLifeLost() {
        guard AppSettings.shared.musicEnabled else { return }
        prepare()
        if let topDeathPlayer { restart(topDeathPlayer, volume: 0.7 * Float(AppSettings.shared.musicVolume)) }
    }

    func setBGMEnabled(_ enabled: Bool) {
        if enabled {
            startCurrent()
        } else {
            fadeOutTask?.cancel()
            deathTask?.cancel()
            topDeathPlayer?.stop()
            bottomDeathPlayer?.stop()
            let effects = pickupPlayers + starPlayers + [burstPlayer, winPlayer].compactMap { $0 }
            wantsMusic = false
            let musicPlayer = musicPlayer
            effectsQueue.async {
                effects.forEach { $0.stop() }
                musicPlayer?.pause()
            }
        }
    }

    private func startCurrent() {
        prepare()
        fadeOutTask?.cancel()
        fadingOut = false

        applyRate()
        guard let musicPlayer else { return }
        wantsMusic = true
        let volume = musicVolume
        // Off the main thread like the effects: slow while voice chat changes the audio.
        effectsQueue.async {
            if !musicPlayer.isPlaying {
                musicPlayer.volume = 0
                musicPlayer.play()
            }
            musicPlayer.setVolume(volume, fadeDuration: Self.fadeDuration)
        }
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
        guard let musicPlayer, wantsMusic, !fadingOut else { return }
        let volume = musicVolume
        effectsQueue.async { musicPlayer.setVolume(volume, fadeDuration: ducked ? 0.25 : 0.8) }
    }

    /// Follows the Settings slider while the music plays.
    func applyMusicVolume() {
        guard let musicPlayer, wantsMusic else { return }
        let volume = musicVolume
        effectsQueue.async { musicPlayer.volume = volume }
    }

    private func applyRate() {
        guard let musicPlayer else { return }
        let rate = mode == .game ? gameRate : 1
        effectsQueue.async { musicPlayer.rate = rate }
    }

    private func fadeOutMusic(duration: TimeInterval) {
        fadeOutTask?.cancel()
        fadingOut = true
        wantsMusic = false
        guard let musicPlayer else { return }
        effectsQueue.async { musicPlayer.setVolume(0, fadeDuration: duration) }
        fadeOutTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            effectsQueue.async { musicPlayer.pause() }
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
        starPlayers = (1...3).compactMap { player("sfx_star\($0)") }
        winPlayer = player("sfx_win")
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
