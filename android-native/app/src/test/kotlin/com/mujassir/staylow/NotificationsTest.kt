package com.mujassir.staylow

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Looper
import android.provider.Settings
import androidx.compose.ui.test.hasText
import com.mujassir.staylow.device.HeartsAlarm
import com.mujassir.staylow.device.NotifyChannel
import com.mujassir.staylow.device.PushAddress
import com.mujassir.staylow.engine.RunState
import com.mujassir.staylow.progression.Hearts
import com.mujassir.staylow.progression.NotifyKind
import com.mujassir.staylow.progression.Profile
import java.time.Duration
import kotlinx.coroutines.flow.MutableSharedFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.robolectric.Shadows.shadowOf

class NotificationsTest : Shots() {
    private val relay = FakeRelay()
    private val clock = TestClock()
    private val push = object : PushAddress {
        var now: String? = "token-1"
        override suspend fun token() = now
        override val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
    }

    @After
    fun closeRelay() = relay.close()

    private fun start(withPush: Boolean = true, setUp: Profile.() -> Unit = {}): GameModel =
        testGame(clock, parts = testParts(relay = relay.url, push = push.takeIf { withPush })) {
            changeTogether { copy(name = "Ana", profile = """{"id":"7KQ4M2XP","name":"Ana","findable":true,"avatar":"cat"}""") }
            setUp()
        }.also { show(it) }

    private val phone get() = shadowOf(rule.activity.application)
    private fun allow() = phone.grantPermissions(Manifest.permission.POST_NOTIFICATIONS).also {
        shadowOf(rule.activity.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(true)
    }

    private fun refuse() = phone.denyPermissions(Manifest.permission.POST_NOTIFICATIONS).also {
        shadowOf(rule.activity.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(false)
    }

    private fun play(millis: Long) {
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(millis))
        pass(millis)
    }

    private fun wait(what: String, done: () -> Boolean) {
        repeat(300) {
            if (done()) return
            Thread.sleep(10)
            play(50)
        }
        throw AssertionError("never: $what")
    }

    private fun calls(start: String) = synchronized(relay.calls) { relay.calls.filter { it.startsWith(start) } }
    private fun showing(text: String) = rule.onAllNodes(hasText(text, substring = true)).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun tellsTheRelayOnlyWhileAllowed() {
        refuse()
        val ana = start()
        ana.enterForeground()
        play(500)
        assertEquals(emptyList<String>(), calls("PUT") + calls("DELETE /v1/push"))
        assertFalse("Not before Android allows it", ana.together.notifications.isOn(NotifyKind.INVITES))

        allow()
        ana.enterForeground()
        wait("the address") { calls("PUT").size == 1 }
        assertEquals("""PUT /v1/push {"token":"token-1","invites":true,"friends":true,"strangers":false,"platform":"fcm"}""", calls("PUT").single())
        wait("the answer") { ana.device.notify.sent != null }
        ana.enterForeground()
        play(500)
        assertEquals("Once is enough", 1, calls("PUT").size)

        ana.together.notifications.set(NotifyKind.STRANGERS, true)
        wait("the choice") { calls("PUT").size == 2 }
        assertTrue(calls("PUT").last().contains("\"strangers\":true"))
        push.now = "token-2"
        push.changes.tryEmit(Unit)
        wait("the new address") { calls("PUT").size == 3 }
        assertTrue(calls("PUT").last().contains("token-2"))
        wait("the answer") { ana.device.notify.sent?.contains("token-2") == true }

        refuse()
        ana.enterForeground()
        wait("goodbye") { calls("DELETE /v1/push").size == 1 }
        wait("the answer") { ana.device.notify.sent == null }
    }

    @Test
    fun offersOnceAFriendIsAdded() {
        refuse()
        val ana = start()
        ana.enterForeground()
        play(300)
        ana.together.addFriend(SafetyPerson("HHHHHHH2", "Hana"))
        wait("the answer") { ana.together.sheet is Sheet.Added }
        ana.together.sheet = null
        play(500)
        assertTrue(showing("Know when friends invite you?"))
        shot("notifications-offer")
        rule.press("Not Now")
        play(500)
        assertFalse(showing("Know when friends invite you?"))
        assertFalse(ana.together.notifications.asksAndroid)
        ana.together.notifications.offer()
        assertFalse("Not again within a week", ana.together.notifications.isOffering)
        clock.now = clock.now.plusSeconds(8 * 86_400)
        ana.together.notifications.offer()
        ana.together.notifications.answerOffer(true)
        assertTrue(ana.together.notifications.asksAndroid)
    }

    @Test
    fun offersOnceARequestIsAccepted() {
        refuse()
        val ana = start()
        relay.waiting = """{"requests":[{"id":"CCCCCCC2","name":"Chidi"}]}"""
        ana.enterForeground()
        wait("the request") { showing("Chidi wants to be friends") }
        play(300)
        relay.waiting = "{}"
        rule.press("Accept")
        wait("our question") { showing("Know when friends invite you?") }
    }

    @Test
    fun aRefusalLeadsToTheSettings() {
        refuse()
        val ana = start { changeNotify { copy(asked = true) } }
        ana.enterForeground()
        ana.open(Screen.SETTINGS)
        play(500)
        shot("settings-notifications")
        while (phone.nextStartedActivity != null) continue
        ana.together.notifications.set(NotifyKind.HEARTS, true)
        assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, phone.nextStartedActivity.action)
        assertFalse(ana.together.notifications.isOn(NotifyKind.HEARTS))
    }

    @Test
    fun withoutFirebaseOnlyHeartsAreLeft() {
        allow()
        val ana = start(withPush = false)
        ana.enterForeground()
        play(300)
        assertEquals(listOf(NotifyKind.HEARTS), ana.together.notifications.kinds)
        assertEquals(emptyList<String>(), calls("PUT"))
    }

    @Test
    fun setsAnAlarmForFullHearts() {
        allow()
        val ana = start { passLevels(16); repeat(5) { spendHeart() } }
        ana.enterForeground()
        val alarms = shadowOf(rule.activity.getSystemService(AlarmManager::class.java))
        assertNull("Off until asked for", alarms.nextScheduledAlarm)
        ana.together.notifications.set(NotifyKind.HEARTS, true)
        assertEquals(clock.now.toEpochMilli() + Hearts.MAX * Hearts.REFILL_MS, alarms.nextScheduledAlarm!!.triggerAtMs)
        ana.outOfHearts = true
        ana.open(Screen.MAP)
        play(500)
        shot("out-of-hearts-told")
        ana.together.notifications.set(NotifyKind.HEARTS, false)
        assertNull(alarms.nextScheduledAlarm)

        // It goes off: only a closed game says so.
        val shown = rule.activity.getSystemService(NotificationManager::class.java)
        NotifyChannel.create(rule.activity)
        HeartsAlarm().onReceive(rule.activity, Intent())
        assertEquals(0, shown.activeNotifications.size)
        ana.enterBackground()
        HeartsAlarm().onReceive(rule.activity, Intent())
        assertEquals("hearts", shown.activeNotifications.single().notification.channelId)
        ana.enterForeground()
        assertEquals(0, shown.activeNotifications.size)
    }

    @Test
    fun aTappedInviteAsksFirst() {
        val ana = start()
        relay.waiting = """{"invites":[{"id":"DDDDDDD2","name":"Dee","code":"BBBBBB","friend":true},{"id":"BBBBBBB2","name":"Bo","code":"AAAAAA","friend":true}]}"""
        ana.startArcade()
        play(4_000)
        ana.pause()
        assertEquals(RunState.PAUSED, ana.runState)
        ana.together.notifications.open("invite", "BBBBBBB2", "Bo")
        wait("the question") { showing("Bo invites you to play") }
        play(300)
        rule.press("Join")
        wait("the yes") { calls("DELETE /v1/invites/BBBBBBB2").isNotEmpty() }
        assertEquals("The run is left for the game", RunState.TITLE to Screen.ARCADE, ana.runState to ana.screen)
    }

    @Test
    fun aTappedInviteMayBeOver() {
        val ana = start()
        ana.together.notifications.open("invite", "BBBBBBB2", "Bo")
        wait("the news") { showing("Bo’s invite has ended") }
        play(300)
        shot("invite-ended")
        rule.press("OK")
        play(300)
        assertNull(ana.together.notifications.endedInvite)
    }

    @Test
    fun aTappedRequestOpensTheList() {
        val ana = start()
        // The notification list has the request with its buttons, and a new friend with Invite.
        ana.together.notifications.open("request", "CCCCCCC2", "Chidi")
        assertEquals(Screen.NOTIFICATIONS, ana.screen)
        ana.open(Screen.HOME)
        ana.together.notifications.open("accepted", "CCCCCCC2", "Chidi")
        assertEquals(Screen.NOTIFICATIONS, ana.screen)
        ana.open(Screen.HOME)
        // Anyone can open the game with these.
        ana.together.notifications.open("request", "../x", null)
        ana.together.notifications.open("news", "CCCCCCC2", null)
        assertEquals(Screen.HOME, ana.screen)
    }
}
