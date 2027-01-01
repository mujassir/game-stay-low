package com.mujassir.staylow

import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.exifinterface.media.ExifInterface
import androidx.test.core.app.ApplicationProvider
import java.io.ByteArrayOutputStream
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A picture [width] by [height]: red on the left or top, [middle] in its middle square, blue on the right or bottom. */
fun picture(width: Int, height: Int, middle: Int = Color.GREEN, format: Bitmap.CompressFormat = Bitmap.CompressFormat.PNG): ByteArray {
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val side = minOf(width, height)
    Canvas(bitmap).run {
        drawColor(Color.RED)
        val paint = Paint()
        paint.color = Color.BLUE
        drawRect(width / 2f, if (width > height) 0f else height / 2f, width.toFloat(), height.toFloat(), paint)
        if (width < height) drawRect(0f, height / 2f, width.toFloat(), height.toFloat(), paint)
        paint.color = middle
        drawRect((width - side) / 2f, (height - side) / 2f, (width + side) / 2f, (height + side) / 2f, paint)
    }
    return ByteArrayOutputStream().also { bitmap.compress(format, 95, it) }.toByteArray()
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class OwnPhotoTest {
    private fun ImageBitmap.at(x: Int, y: Int) = asAndroidBitmap().getPixel(x, y)
    private fun near(expected: Int, actual: Int) = listOf(Color::red, Color::green, Color::blue).all { kotlin.math.abs(it(expected) - it(actual)) < 24 }

    @Test
    fun theMiddleSquareOfAnyPicture() {
        for ((width, height) in listOf(900 to 600, 600 to 900, 4_000 to 3_000, 512 to 512, 120 to 90, 9_000 to 500)) {
            val square = OwnPhoto.square(picture(width, height))!!
            assertEquals("$width × $height", 512 to 512, square.width to square.height)
            for ((x, y) in listOf(6 to 6, 505 to 6, 6 to 505, 505 to 505, 256 to 256)) assertTrue("$width × $height at $x, $y", near(Color.GREEN, square.at(x, y)))
        }
        assertNull(OwnPhoto.square("no picture".toByteArray()))
        assertNull(OwnPhoto.square(ByteArray(0)))
    }

    /** Cameras save a picture as the sensor sees it, and how to turn it. */
    @Test
    fun aPhotoTakenSidewaysStandsUp() {
        val sideways = Bitmap.createBitmap(600, 600, Bitmap.Config.ARGB_8888).apply {
            // Turned a quarter to the right, its left is the top: the sky.
            Canvas(this).run { drawColor(Color.GREEN); drawRect(0f, 0f, 300f, 600f, Paint().apply { color = Color.BLUE }) }
        }
        val file = File.createTempFile("photo", ".jpg")
        try {
            file.outputStream().use { sideways.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            ExifInterface(file.path).run { setAttribute(ExifInterface.TAG_ORIENTATION, "${ExifInterface.ORIENTATION_ROTATE_90}"); saveAttributes() }
            val square = OwnPhoto.square(file.readBytes())!!
            assertTrue("sky on top", near(Color.BLUE, square.at(100, 50)) && near(Color.BLUE, square.at(450, 50)))
            assertTrue("grass below", near(Color.GREEN, square.at(100, 460)) && near(Color.GREEN, square.at(450, 460)))
        } finally {
            file.delete()
        }
    }

    @Test
    fun clearPartsTurnWhite() {
        val clear = ByteArrayOutputStream().also { Bitmap.createBitmap(600, 600, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        assertEquals(Color.WHITE, OwnPhoto.square(clear)!!.at(256, 256))
    }

    private val red = one(Color.RED)
    private val blue = one(Color.BLUE)
    private fun one(color: Int) = Bitmap.createBitmap(512, 512, Bitmap.Config.ARGB_8888).apply { eraseColor(color) }.asImageBitmap()
    private fun colorOf(image: ImageBitmap?) = image?.at(256, 256)

    @Test
    fun aPhotoIsKeptWithItsPlayer() {
        val mine = MemoryStorage()
        assertNull(OwnPhotos(mine).photo)
        OwnPhotos(mine).pick(OwnPhoto(red))
        val again = OwnPhotos(mine)
        assertTrue("also after the game is opened again", near(Color.RED, colorOf(again.photo)!!))
        assertEquals(512, again.photo!!.width)
        assertNull("not Google's", again.google)
        assertNull("not another player's", OwnPhotos(MemoryStorage()).photo)
        assertEquals("only in the photo's own file", emptyMap<String, String>(), mine.files)

        again.pick(null)
        assertNull(again.photo)
        assertEquals("nothing is left of it", emptySet<String>(), mine.pictures.keys)
    }

    @Test
    fun googlesPhotoNeverReplacesAPickedOne() {
        val mine = MemoryStorage()
        OwnPhotos(mine).takeGoogle(blue)
        assertTrue("there was none", near(Color.BLUE, colorOf(OwnPhotos(mine).photo)!!))

        OwnPhotos(mine).pick(OwnPhoto(red))
        OwnPhotos(mine).takeGoogle(blue)
        assertTrue("theirs stays", near(Color.RED, colorOf(OwnPhotos(mine).photo)!!))
        assertTrue("for the list of accounts", near(Color.BLUE, colorOf(OwnPhotos(mine).google)!!))

        OwnPhotos(mine).takeGoogle(null)
        assertNull("the account is taken off", OwnPhotos(mine).google)
        assertNotNull(OwnPhotos(mine).photo)

        OwnPhotos(mine).pick(OwnPhoto(blue, isGoogle = true))
        assertNotNull(OwnPhotos(mine).google)
        OwnPhotos(mine).forget()
        assertEquals("they left", emptySet<String>(), mine.pictures.keys)
    }

    @Test
    fun theGameMayNotReadThePhonesPhotos() {
        val context = ApplicationProvider.getApplicationContext<android.app.Application>()
        val asked = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty()
        assertEquals(emptyList<String>(), asked.filter { "MEDIA" in it && "READ" in it || "STORAGE" in it || "CAMERA" in it })
    }
}
