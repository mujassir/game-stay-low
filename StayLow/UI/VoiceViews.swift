import SwiftUI

/// Voice chat for an online team (#63): turn it on, mute yourself, or leave it.
struct VoiceCard: View {
    let room: String
    let myID: String
    @ObservedObject private var voice = VoiceChat.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Voice chat")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
                Spacer()
                if voice.state == .connecting {
                    ProgressView().controlSize(.small)
                }
            }
            Text(note)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                switch voice.state {
                case .off, .failed:
                    button(voice.state == .off ? "Join Voice" : "Try Again", icon: "mic.fill", primary: true) {
                        voice.stop()
                        voice.start(code: room, member: myID)
                    }
                case .connecting:
                    button("Leave", icon: "phone.down.fill", primary: false) { voice.stop() }
                case .on:
                    button(voice.isMuted ? "Unmute" : "Mute", icon: voice.isMuted ? "mic.slash.fill" : "mic.fill", primary: voice.isMuted) {
                        voice.setMuted(!voice.isMuted)
                    }
                    button("Leave", icon: "phone.down.fill", primary: false) { voice.stop() }
                }
            }
        }
        .padding(16)
        .background { GameCard(outline: theme.game.accent) }
    }

    private var note: String {
        let others = voice.inVoice.subtracting([myID]).count
        switch voice.state {
        case let .failed(message):
            return message
        case .connecting:
            return "Connecting…"
        case .on:
            if others == 0 { return voice.isMuted ? "You're muted. No one else is in voice yet." : "You're on. No one else is in voice yet." }
            return voice.isMuted ? "You're muted." : "Your team can hear you."
        case .off:
            return others == 0
                ? "Talk with your team while you play."
                : "\(others == 1 ? "1 player is" : "\(others) players are") talking. Join to hear them."
        }
    }

    private func button(_ title: String, icon: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(primary ? theme.primaryButtonText : theme.controlLabel)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: primary ? theme.game.accent : theme.game.key,
            edge: primary ? theme.game.accentEdge : theme.game.keyEdge,
            radius: 12,
            depth: 4
        ))
    }
}

/// On a player's row: in voice. Tap another player's to stop hearing them on this phone.
struct VoiceMemberButton: View {
    let memberID: String
    let isMe: Bool
    @ObservedObject private var voice = VoiceChat.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        if voice.inVoice.contains(memberID) {
            let silenced = voice.silenced.contains(memberID)
            if isMe {
                Image(systemName: voice.isMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityLabel(voice.isMuted ? "You're muted" : "You're in voice")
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
        }
    }
}
