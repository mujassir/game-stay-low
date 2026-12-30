# kotlinx.serialization, Compose, Media3 and Play services bring their own rules.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# WebRTC's native half calls these by name.
-keep class org.webrtc.** { *; }
# Its start-up looks for org.jni_zero.JniZero: without it the app closes when voice starts.
-keep class org.jni_zero.** { *; }
-dontwarn org.webrtc.**
# Named in a method nobody calls, and not in the library.
-dontwarn org.jni_zero.JniZeroJni

# JmDNS logs through SLF4J, which has nothing to log to here.
-dontwarn org.slf4j.**

# Google sign-in looks for its half by name.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
