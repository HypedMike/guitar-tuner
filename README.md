# Guitar Tuner

A simple guitar tuner for Android, built with Flutter. It listens to your guitar through the microphone, detects the pitch, and shows how far you are from the target note.

## Download

Get the latest APK from the [download page](https://github.com/OWNER/REPO/releases/latest) or the repo's **Releases** section. You may need to allow "Install unknown apps" in Android settings.

## Development

Requirements: [Flutter](https://docs.flutter.dev/get-started/install) (stable) and JDK 17.

```sh
flutter pub get
flutter run          # run on a connected device/emulator
flutter test         # run tests
flutter build apk --release
```

The app needs the microphone permission (`RECORD_AUDIO`).

## Project layout

- `lib/main.dart`: UI
- `lib/pitch_detector.dart`: pitch detection from microphone audio
- `lib/tuning.dart`: tunings and note definitions

## Releases (CI/CD)

Every push to `main` triggers [.github/workflows/release.yml](.github/workflows/release.yml), which:

1. Builds a release APK.
2. Publishes a GitHub Release (`vX.Y.Z-buildN`) with `guitar-tuner.apk` attached.
3. Deploys the download page in [site/](site/) to GitHub Pages.

### One-time setup

1. In **Settings → Pages**, set Source to **GitHub Actions**.
2. Create a signing keystore and add it as repo secrets:

   ```sh
   keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   base64 -i release.jks   # paste output into ANDROID_KEYSTORE_BASE64
   ```

   Secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

   Without them, builds are signed with a debug key and can't be installed over a previous release. Never commit the keystore.

To bump the version, edit `version:` in `pubspec.yaml`.
