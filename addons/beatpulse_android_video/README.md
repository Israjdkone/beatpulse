# Beatpulse Android video decoder

Android videos are decoded with `MediaCodec` and converted to RGBA frames for Godot. The Android
plugin also opens the system document picker to import `.osz` maps and `.osk` skins into Beatpulse,
and requests the device's highest supported display refresh rate. The system document picker works
without broad storage permission: selected files are copied to Beatpulse and imported from there.
If all-files access is already granted, imports can be stored in
`/storage/emulated/0/Beatpulse`; otherwise Beatpulse uses private `user://` storage. Android does
not allow moving the installed application itself into `/storage/`; this folder is for user content.
Each decoded frame carries its dimensions and RGBA pixels in one snapshot, preventing resolution
changes from pairing pixels with stale dimensions. Android playback follows the source timestamps
instead of imposing a lower fixed frame-rate cap and downsamples to at most 480 pixels on the long
edge to keep conversion and texture uploads within the source cadence.

## Rendering and frame pacing

The project uses the Vulkan Mobile renderer on desktop and Android. The presentation selector keeps
VSync, Mailbox, and fully disabled modes separate from the FPS cap. On the local Linux test setup,
Mailbox measured 282-360 FPS on a 75 Hz display; fully disabled VSync remained limited to the
display refresh rate by the platform.

All-files access is a restricted permission on Google Play. It is intended here for the sideloaded
APK; publishing on Google Play may require keeping private storage and SAF-only imports instead.

## Build the Android plugin

The plugin requires Android Studio or a compatible Gradle installation, Java 17, and Android SDK
platform 36 and Build-Tools 36.1. From the repository root, build both AAR variants:

```sh
android/build/gradlew -p android/beatpulse-video-plugin :plugin:copyDebugAar :plugin:copyReleaseAar
```

The build copies the AARs into this add-on's `bin/debug` and `bin/release` folders. Then open the
Godot project, install the Android build template from Project > Install Android Build Template,
keep **Beatpulse Android Video** enabled under Project > Project Settings > Plugins, and export
Android with Gradle build enabled. The Android export preset is configured for this.

The APK needs an Android device to validate codec support. Beatpulse uses Android's `MediaExtractor`
and `MediaCodec` for supported containers. AVI files containing H.264 are demuxed by the plugin
because Android's `MediaExtractor` does not recognize AVI; other unsupported container/codec
combinations report a decoder error instead of being passed to the Ogg Theora decoder.

On Android, the integrated system file picker imports maps and skins without broad storage access.
The options panel can also request all-files access for users who want their content under
`/storage/emulated/0/Beatpulse/mapas` and `/storage/emulated/0/Beatpulse/skins`.
