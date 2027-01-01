package com.mujassir.staylow

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.net.Uri
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.graphics.createBitmap
import androidx.exifinterface.media.ExifInterface
import com.mujassir.staylow.device.GoogleAccount
import com.mujassir.staylow.net.AccountProof
import com.mujassir.staylow.net.GooglePhoto
import com.mujassir.staylow.net.RelayFailure
import com.mujassir.staylow.progression.Storage
import java.io.ByteArrayOutputStream
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * The player's own photo, instead of their avatar. It stays on this phone: only its player sees it, and the relay
 * and the other players know the avatar.
 */
class OwnPhoto(
    val image: ImageBitmap,
    /** From their Google account, not from the photos on this phone. */
    val isGoogle: Boolean = false,
) {
    companion object {
        /** The middle of any picture, [GooglePhoto.SIDE] across; null when it isn't one. */
        fun square(bytes: ByteArray): ImageBitmap? {
            val about = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, about)
            val width = about.outWidth
            val height = about.outHeight
            if (width <= 0 || height <= 0) return null
            val side = GooglePhoto.SIDE
            // No larger than it has to be, and a very long one stays within bounds.
            var step = 1
            while (minOf(width, height) / (step * 2) >= side || width.toLong() * height / (step * step) > MOST_PIXELS) step *= 2
            val whole = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = step }) ?: return null
            val square = createBitmap(side, side)
            val place = Matrix().apply {
                setTranslate(-whole.width / 2f, -whole.height / 2f)
                postConcat(upright(bytes))
                val scale = side.toFloat() / minOf(whole.width, whole.height)
                postScale(scale, scale)
                postTranslate(side / 2f, side / 2f)
            }
            Canvas(square).run {
                // A JPEG has no clear parts.
                drawColor(Color.WHITE)
                drawBitmap(whole, place, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
            }
            whole.recycle()
            return square.shown()
        }

        /** How a camera held sideways says to turn its picture. */
        private fun upright(bytes: ByteArray) = Matrix().apply {
            val way = try {
                ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
            } catch (_: IOException) {
                ExifInterface.ORIENTATION_NORMAL
            }
            when (way) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> setScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { setRotate(90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { setRotate(270f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(270f)
            }
        }

        /** The one the player chose in Android's photo picker. Throws [RelayFailure] for the page to show. */
        suspend fun chosen(from: ContentResolver, at: Uri): OwnPhoto = withContext(Dispatchers.IO) {
            val bytes = try {
                from.openInputStream(at)?.use { it.readBytes() }
            } catch (_: IOException) {
                null
            } catch (_: SecurityException) {
                null
            }
            OwnPhoto(bytes?.let(::square) ?: throw RelayFailure.Refused("Couldn’t open that photo. Try another one."))
        }

        private const val MOST_PIXELS = 16_000_000L
    }
}

/** Mipmaps keep it smooth at 24 dp. */
private fun Bitmap.shown(): ImageBitmap = apply { setHasMipMap(true) }.asImageBitmap()

/** One player's photos, among their own things in [storage], so they go when those do. No backup includes them. */
@Stable
class OwnPhotos(private val storage: Storage) {
    /** Shown to the player instead of their avatar. */
    var photo by mutableStateOf(read(storage))
        private set

    /** Their Google account's, for the list of accounts. Also when they show another one. */
    var google by mutableStateOf(read(storage, GOOGLE))
        private set

    /** The player's choice; null takes it off. */
    fun pick(new: OwnPhoto?) {
        photo = new?.image
        write(FILE, new?.image)
        if (new?.isGoogle == true) keepGoogle(new.image)
    }

    private fun keepGoogle(image: ImageBitmap?) {
        google = image
        write(GOOGLE, image)
    }

    /** From signing in with Google; null when the account is taken off. It never replaces one they picked. */
    fun takeGoogle(image: ImageBitmap?) {
        keepGoogle(image)
        if (image != null && photo == null) pick(OwnPhoto(image, isGoogle = true))
    }

    /** The same, from a sign-in that worked. Without its photo that is as good. */
    suspend fun takeGoogle(proof: AccountProof, from: GoogleAccount?) {
        val address = proof.photo ?: return
        val image = try {
            from?.photo(address)
        } catch (_: RelayFailure) {
            null
        }
        if (image != null) takeGoogle(image)
    }

    /** They are gone, or someone else from now on. */
    fun forget() {
        pick(null)
        keepGoogle(null)
    }

    private fun write(name: String, image: ImageBitmap?) = storage.writeBytes(
        name, image?.let { ByteArrayOutputStream().apply { it.asAndroidBitmap().compress(Bitmap.CompressFormat.JPEG, 85, this) }.toByteArray() },
    )

    companion object {
        const val FILE = "photo.jpg"
        const val GOOGLE = "google-photo.jpg"

        fun read(storage: Storage, name: String = FILE): ImageBitmap? =
            storage.readBytes(name)?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }?.shown()
    }
}
