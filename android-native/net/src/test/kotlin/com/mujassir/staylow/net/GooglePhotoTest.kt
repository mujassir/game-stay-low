package com.mujassir.staylow.net

import java.util.Base64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Ported from StayLowTests/AccountLinksTests.swift. */
class GooglePhotoTest {
    private fun token(claims: String) = "e30." + Base64.getUrlEncoder().withoutPadding().encodeToString(claims.toByteArray()) + ".c2ln"
    private fun photo(picture: String) = GooglePhoto.address(token("""{"nonce":"n1","picture":"$picture","email":"a@b.c"}"""), "n1")

    @Test
    fun thePhotoComesFromThisSignInAndFromGoogle() {
        assertEquals("a larger one", "https://lh3.googleusercontent.com/a/ACg8oc=s512-c", photo("https://lh3.googleusercontent.com/a/ACg8oc=s96-c"))
        assertEquals("https://lh3.googleusercontent.com/a/ACg8oc", photo("https://lh3.googleusercontent.com/a/ACg8oc"))
        assertNull(photo("http://lh3.googleusercontent.com/a/ACg8oc"))
        assertNull(photo("https://example.com/googleusercontent.com"))
        assertNull(photo("https://notgoogleusercontent.com/a"))
        assertNull(photo("no address at all"))
        assertNull("another sign-in", GooglePhoto.address(token("""{"nonce":"other","picture":"https://lh3.googleusercontent.com/a/b"}"""), "n1"))
        assertNull("an account without one", GooglePhoto.address(token("""{"nonce":"n1"}"""), "n1"))
        assertNull(GooglePhoto.address("nonsense", "n1"))
        assertNull(GooglePhoto.address("a.b.c", "n1"))
    }
}
