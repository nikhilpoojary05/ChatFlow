# R8 is enabled for release builds. These plugins rely on reflection or on
# classes referenced only from the manifest, which R8 cannot see.

# flutter_local_notifications: receivers are named in AndroidManifest.xml and
# it deserialises scheduled notifications with Gson.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# flutter_webrtc / libwebrtc: JNI entry points.
-keep class org.webrtc.** { *; }

# Firebase / Google Play Services models are reflected over.
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Suppress warnings for desugared APIs that R8 reports but Flutter provides.
-dontwarn java.beans.**
-dontwarn org.slf4j.**
