# kotlinx.serialization, Compose, Media3 and Play services bring their own rules.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# WebRTC's native half calls these by name.
-keep class org.webrtc.** { *; }
-dontwarn org.webrtc.**

# JmDNS logs through SLF4J, which has nothing to log to here.
-dontwarn org.slf4j.**
