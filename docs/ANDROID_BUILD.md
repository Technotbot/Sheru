# Android build

`export_presets.cfg` has an **Android** preset: AAB (Play Store), arm64-v8a and armeabi-v7a, min SDK 24, target SDK 35, landscape immersive, package `com.sherubhai.mumbaiorigins` (change it before the first upload; it can never change after).

1. Godot 4.8 editor → Editor → Manage Export Templates → download 4.8 templates.
2. Install Android Studio (or the command-line tools) with SDK Platform 35, Build-Tools 35 and OpenJDK 17. In Godot: Editor Settings → Export → Android, set the Java SDK and Android SDK paths.
3. Project → Install Android Build Template (needed for gradle build and the AdMob plugin).
4. Create an upload keystore:
   `keytool -genkey -v -keystore sheru-upload.keystore -alias sheru -keyalg RSA -keysize 2048 -validity 10000`
   Put its path and password in Project → Export → Android → Keystore → Release. Keep the keystore out of git and back it up.
5. Project → Export → Android → Export Project → `builds/sheru-bhai.aab`.
6. For a quick test on a phone, use the **Android APK** preset (no Gradle, no Android Studio needed). It only needs the 4.8 export templates, `apksigner` and `zipalign` (Build-Tools 36.1.0 folder) and a keystore:
   ```
   export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/path/to/sheru-upload.keystore
   export GODOT_ANDROID_KEYSTORE_RELEASE_USER=sheru
   export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=...
   godot --headless --path . --export-release "Android APK" builds/sheru-bhai.apk
   ```
   Result: a ~52 MB sideloadable APK (arm64 + armv7). The AdMob plugin needs the Gradle preset, so ads only work in the AAB build.

Performance targets (from the plan): 30 FPS on 4 GB phones, install under 300 MB. `Settings.quality_tier()` picks *low* on phones with under 5 GB RAM, which lowers traffic, pedestrians and draw distance.
