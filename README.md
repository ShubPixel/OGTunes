# OGTunes by Shub Pixel

A **free, open-source music app for Android + Windows** — one Flutter
codebase, like FetchPlay. Millions of legal free songs included, no account,
no ads, no payment.

## Music included (all legal & free)

| Source | What you get | Key needed? |
|---|---|---|
| **Audius** | Millions of tracks, trending, search, full streaming | No |
| **Internet Archive** | Millions of free recordings, live concerts, old music | No |
| **Jamendo** | Creative Commons music | Optional free client ID |
| **My Music** | Your own MP3/audio files from phone or PC | No |

> Copyrighted Bollywood/Hollywood songs are **not** included — no app can
> legally give those free. Everything here is shared by artists themselves,
> Creative Commons, or public archive music. Artist credit and source are
> shown on every song.

App icon / logo: `assets/icon.png` (black + gold OG Tunes logo).
The GitHub builder turns it into the Android and Windows launcher icon automatically.

## Features

- 🔥 Trending songs + genre chips (Electronic, Phonk, Lo-Fi, Gaming, Bengali…)
- 🔍 Search all free sources at once
- ▶️ Play / pause / next / previous / seek / shuffle / repeat-one
- ❤️ Favourites (saved on your device)
- 📁 Play your own music files — they never leave your device
- 🌑 Black + gold OG design

## Try it now (no install)

Open `preview/ogtunes.html` in any browser on Android or Windows.
It is the same app experience with live Audius music.

## Get the Android APK + Windows app (easiest, free)

1. Create a new GitHub repo named `OGTunes` (like your FetchPlay repo).
2. Upload all files from this project to the repo.
3. Open the **Actions** tab → **Build OGTunes** → wait for green ticks.
4. Download **OGTunes-Android-APK** and **OGTunes-Windows** artifacts.
5. Install the APK on your phone / unzip and run `ogtunes.exe` on Windows.

GitHub builds both apps for you — you do not need Flutter on your PC.

Logo PNGs are stored as `assets/*.png.b64` text and decoded automatically
by the GitHub builder. For a local build, first run:

```bash
python3 tools/decode_assets.py assets
```

## Build yourself (optional)

Install [Flutter](https://docs.flutter.dev/get-started/install), then:

```bash
flutter create --org com.shubpixel --project-name ogtunes --platforms=android,windows .
# keep this project's lib/main.dart and pubspec.yaml if asked
flutter pub get
flutter run                 # run on connected phone / Windows
flutter build apk --release # Android APK
flutter build windows --release   # Windows app (run on a Windows PC)
```

Add the internet permission to
`android/app/src/main/AndroidManifest.xml` for the release APK:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
```

## Optional: turn on Jamendo

1. Sign up free at https://devportal.jamendo.com and create an app.
2. Copy your **Client ID**.
3. Paste it in `lib/main.dart` → `kJamendoClientId = 'your-id';`
4. Jamendo's free API is for **non-commercial** use, with artist credit
   (already shown in the app). Keep the app free with no ads to stay within
   their terms, or contact Jamendo for a commercial licence.

## Publish later

- **Microsoft Store / Play Store:** use the release builds above; add your
  own signing key for Play Store / Android updates.
- Keep the source public on GitHub to stay truly open source.

## Licence

MIT — see `LICENSE`. App code is free to use and modify.
Music belongs to its artists under Audius / Jamendo (per-track Creative
Commons) / Internet Archive terms.

Made by **Shub Pixel** ⚡ Play. Build. Level Up.
