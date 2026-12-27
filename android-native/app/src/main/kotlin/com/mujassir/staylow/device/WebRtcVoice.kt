package com.mujassir.staylow.device

import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.mujassir.staylow.net.MainThread
import com.mujassir.staylow.net.VoiceEngine
import java.io.IOException
import java.util.concurrent.Executors
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.DataChannel
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RTCStatsReport
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.audio.JavaAudioDeviceModule

/** One WebRTC connection to the voice server: our microphone out, everyone else's in. Nothing is recorded. */
class WebRtcVoice(context: Context, private val main: MainThread, private val onEvent: (VoiceEngine.Event) -> Unit) : PhoneVoice {
    private val app = context.applicationContext
    private val route = VoiceRoute(app)

    /** WebRTC's calls can take a while, so they stay off the main thread, in order. */
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "voice").apply { isDaemon = true } }
    private val onWorker = worker.asCoroutineDispatcher()

    private val devices by lazy {
        PeerConnectionFactory.initialize(PeerConnectionFactory.InitializationOptions.builder(app).createInitializationOptions())
        JavaAudioDeviceModule.builder(app)
            .setUseHardwareAcousticEchoCanceler(JavaAudioDeviceModule.isBuiltInAcousticEchoCancelerSupported())
            .setUseHardwareNoiseSuppressor(JavaAudioDeviceModule.isBuiltInNoiseSuppressorSupported())
            .createAudioDeviceModule()
    }
    private val factory by lazy { PeerConnectionFactory.builder().setAudioDeviceModule(devices).createPeerConnectionFactory() }

    private var connection: PeerConnection? = null
    private var source: AudioSource? = null
    private var mic: AudioTrack? = null
    @Volatile
    private var gathered = CompletableDeferred<Unit>()
    private var inBackground = false

    /** The open connection's; an older one's news no longer counts. Main thread. */
    private var watcher: Watcher? = null

    override suspend fun start(sendMic: Boolean): VoiceEngine.Offer? {
        route.take()
        val watcher = Watcher().also { this.watcher = it }
        return withContext(onWorker) {
            close()
            val config = PeerConnection.RTCConfiguration(listOf(PeerConnection.IceServer.builder(STUN).createIceServer())).apply {
                sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
                bundlePolicy = PeerConnection.BundlePolicy.MAXBUNDLE
            }
            val connection = factory.createPeerConnection(config, watcher) ?: return@withContext null
            this@WebRtcVoice.connection = connection
            val sendOnly = RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_ONLY)
            if (sendMic) {
                source = factory.createAudioSource(MediaConstraints())
                mic = factory.createAudioTrack("mic", source)
                connection.addTransceiver(mic, sendOnly)
            } else {
                // Nothing to send, so Android is never asked for a microphone we may not use.
                connection.addTransceiver(MediaStreamTrack.MediaType.MEDIA_TYPE_AUDIO, sendOnly)
            }
            applyBackground()
            val offer = connection.make { createOffer(it, MediaConstraints()) }
            val sdp = connection.settle(offer)
            VoiceEngine.Offer(sdp, connection.transceivers.first().mid ?: "0")
        }
    }

    override suspend fun accept(answer: String) = withContext(onWorker) {
        connection?.set { setRemoteDescription(it, SessionDescription(SessionDescription.Type.ANSWER, answer)) }
        Unit
    }

    override suspend fun answer(offer: String): String = withContext(onWorker) {
        val connection = connection ?: throw IOException("voice is closed")
        connection.set { setRemoteDescription(it, SessionDescription(SessionDescription.Type.OFFER, offer)) }
        connection.settle(connection.make { createAnswer(it, MediaConstraints()) })
    }

    /** Uses [description], and gives it back with this phone's addresses in it. */
    private suspend fun PeerConnection.settle(description: SessionDescription): String {
        gathered = CompletableDeferred()
        set { setLocalDescription(it, description) }
        if (iceGatheringState() != PeerConnection.IceGatheringState.COMPLETE) withTimeoutOrNull(GATHER_MS) { gathered.await() }
        return localDescription?.description ?: description.description
    }

    override fun setMicOn(on: Boolean) = worker.execute { mic?.setEnabled(on) }

    override fun setVolume(mid: String, volume: Double) = worker.execute {
        val receiver = connection?.transceivers?.firstOrNull { it.mid == mid }?.receiver
        (receiver?.track() as? AudioTrack)?.setVolume(volume)
    }

    override suspend fun levels(): Map<String, Double> {
        val report = CompletableDeferred<RTCStatsReport>()
        val asked = withContext(onWorker) { connection?.getStats { report.complete(it) } }
        if (asked == null) return emptyMap()
        return withTimeoutOrNull(STATS_MS) { report.await() }?.statsMap.orEmpty().values
            .filter { it.type == "inbound-rtp" }
            .mapNotNull { stats -> (stats.members["mid"] as? String)?.let { it to ((stats.members["audioLevel"] as? Double) ?: 0.0) } }
            .toMap()
    }

    override fun stop() {
        watcher = null
        route.giveBack()
        worker.execute(::close)
    }

    override fun setInBackground(value: Boolean) = worker.execute {
        inBackground = value
        if (connection != null) applyBackground()
    }

    private fun applyBackground() {
        devices.setMicrophoneMute(inBackground)
        devices.setSpeakerMute(inBackground)
    }

    private fun close() {
        connection?.dispose()
        connection = null
        mic?.dispose()
        mic = null
        source?.dispose()
        source = null
    }

    private inner class Watcher : PeerConnection.Observer {
        private fun report(event: VoiceEngine.Event) = main.post { if (watcher === this) onEvent(event) }

        override fun onTrack(transceiver: RtpTransceiver) = report(VoiceEngine.Event.RECEIVING)

        override fun onIceGatheringChange(state: PeerConnection.IceGatheringState) {
            if (state == PeerConnection.IceGatheringState.COMPLETE) gathered.complete(Unit)
        }

        override fun onConnectionChange(state: PeerConnection.PeerConnectionState) {
            when (state) {
                PeerConnection.PeerConnectionState.CONNECTED -> report(VoiceEngine.Event.CONNECTED)
                PeerConnection.PeerConnectionState.FAILED -> report(VoiceEngine.Event.FAILED)
                else -> Unit
            }
        }

        override fun onSignalingChange(state: PeerConnection.SignalingState) {}
        override fun onIceConnectionChange(state: PeerConnection.IceConnectionState) {}
        override fun onIceConnectionReceivingChange(receiving: Boolean) {}
        override fun onIceCandidate(candidate: IceCandidate) {}
        override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>) {}
        override fun onAddStream(stream: MediaStream) {}
        override fun onRemoveStream(stream: MediaStream) {}
        override fun onDataChannel(channel: DataChannel) {}
        override fun onRenegotiationNeeded() {}
    }

    private class Waiter : SdpObserver {
        val made = CompletableDeferred<SessionDescription>()
        val set = CompletableDeferred<Unit>()
        override fun onCreateSuccess(description: SessionDescription) { made.complete(description) }
        override fun onSetSuccess() { set.complete(Unit) }
        override fun onCreateFailure(error: String?) { made.completeExceptionally(IOException(error)) }
        override fun onSetFailure(error: String?) { set.completeExceptionally(IOException(error)) }
    }

    private suspend fun PeerConnection.make(work: PeerConnection.(SdpObserver) -> Unit): SessionDescription =
        Waiter().also { work(it) }.made.await()

    private suspend fun PeerConnection.set(work: PeerConnection.(SdpObserver) -> Unit) = Waiter().also { work(it) }.set.await()

    private companion object {
        const val STUN = "stun:stun.cloudflare.com:3478"
        const val GATHER_MS = 1_500L
        const val STATS_MS = 1_000L
    }
}

/** Voice through a headset when there is one, else the loudspeaker, and the phone as it was afterwards. Main thread. */
private class VoiceRoute(context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var held = false
    private val changes = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) = choose()
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) = choose()
    }

    fun take() {
        if (held) return
        held = true
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        // Reports the devices there are now at once, which chooses one.
        audio.registerAudioDeviceCallback(changes, Handler(Looper.getMainLooper()))
    }

    fun giveBack() {
        if (!held) return
        held = false
        audio.unregisterAudioDeviceCallback(changes)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audio.clearCommunicationDevice()
        } else {
            setOldRoute(speaker = false, bluetooth = false)
        }
        audio.mode = AudioManager.MODE_NORMAL
    }

    private fun choose() {
        if (!held) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = audio.availableCommunicationDevices
            val best = HEADSETS.firstNotNullOfOrNull { type -> devices.firstOrNull { it.type == type } }
                ?: devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER } ?: return
            if (audio.communicationDevice?.id != best.id) runCatching { audio.setCommunicationDevice(best) }
        } else {
            val types = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
            val bluetooth = AudioDeviceInfo.TYPE_BLUETOOTH_SCO in types
            setOldRoute(speaker = !bluetooth && HEADSETS.none { it in types }, bluetooth = bluetooth)
        }
    }

    /** Before Android 12. */
    @Suppress("DEPRECATION")
    private fun setOldRoute(speaker: Boolean, bluetooth: Boolean) {
        if (bluetooth != audio.isBluetoothScoOn) runCatching { if (bluetooth) audio.startBluetoothSco() else audio.stopBluetoothSco() }
        audio.isBluetoothScoOn = bluetooth
        audio.isSpeakerphoneOn = speaker
    }

    private companion object {
        val HEADSETS = listOfNotNull(
            AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_USB_HEADSET,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) AudioDeviceInfo.TYPE_BLE_HEADSET else null,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        )
    }
}
