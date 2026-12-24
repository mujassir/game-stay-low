import SwiftUI

/// Voice chat in play (#63): one mic toggle, mute and unmute. Voice itself is on by default.
struct VoiceMicButton: View {
    @ObservedObject private var voice = VoiceChat.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        if voice.isActive {
            let muted = voice.isMuted
            Button {
                Haptics.ui()
                voice.setMuted(!muted)
            } label: {
                Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(muted ? theme.mutedText : theme.game.text)
                    .frame(width: 40, height: 38)
                    .opacity(voice.state == .connecting ? 0.5 : 1)
            }
            .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 13, depth: 3))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .disabled(voice.micDenied)
            .accessibilityLabel(voice.micDenied ? "Microphone not allowed" : (muted ? "Unmute" : "Mute"))
        }
    }
}

/// On a player's row in voice. Your own: tap to mute or unmute your mic. Another
/// player's: tap to stop (or start again) hearing them on this phone.
struct VoiceMemberButton: View {
    let memberID: String
    let isMe: Bool
    @ObservedObject private var voice = VoiceChat.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        if voice.inVoice.contains(memberID) {
            let silenced = voice.silenced.contains(memberID)
            if isMe {
                Button {
                    Haptics.ui()
                    voice.setMuted(!voice.isMuted)
                } label: {
                    Image(systemName: voice.isMuted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(voice.isMuted ? theme.mutedText : theme.game.accentInk)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(voice.micDenied)
                .accessibilityLabel(voice.micDenied ? "Microphone not allowed" : (voice.isMuted ? "Unmute" : "Mute"))
            } else {
                Button {
                    Haptics.ui()
                    voice.setSilenced(memberID, !silenced)
                } label: {
                    Image(systemName: silenced ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(silenced ? theme.mutedText : theme.game.accentInk)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(silenced ? "Hear this player" : "Stop hearing this player")
            }
        } else if !voice.inVoice.isEmpty {
            // Keeps everyone's buttons in one column.
            Color.clear.frame(width: 36, height: 1)
        }
    }
}
