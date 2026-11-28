# Beatpulse Android video decoder

Android videos are decoded with `MediaCodec` and converted to RGBA frames for Godot. The decoder
is intentionally Android-only; desktop and iOS continue using their existing video paths.

## Build the Android plugin

The plugin requires Android Studio or a compatible Gradle installation, Java 17, and Android SDK
platform 36. From the repository root, build both AAR variants:

```sh
cd android/beatpulse-video-plugin
gradle :plugin:copyDebugAar :plugin:copyReleaseAar
```

The build copies the AARs into this add-on's `bin/debug` and `bin/release` folders. Then open the
Godot project, install the Android build template from Project > Install Android Build Template,
keep **Beatpulse Android Video** enabled under Project > Project Settings > Plugins, and export
Android with Gradle build enabled. The Android export preset is configured for this.

The APK needs an Android device to validate codec support. Android only guarantees a subset of
containers and codecs; unsupported files report a playback error rather than being passed to the
Ogg Theora decoder.
