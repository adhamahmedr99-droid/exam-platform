# MEDAD native apps: teacher + student (Flutter)

The real Flutter source that built the live apps: teacher 4.3.7 (versionCode arm32 9032 / arm64 10032)
and student 4.3.2 (arm32 9033 / arm64 10033). It replaces the old `native-src-*.txt` dumps, which
stopped at the 26 Nov v4.0 snapshot and cost us the ability to rebuild for two weeks.

## Layout
- `lib/main_teacher.dart`, `lib/main_student.dart` — the two entry points (flavors teacher/student).
- `lib/src/` — shared core: Supabase client, theme and dark mode, updater, helpers, badges, governorates.
- `lib/teacher/`, `lib/student/` — screens per app.
- `android/` — Gradle project, one applicationId per flavor.

## Build
1. Flutter 3.50.1 / Dart 3.14.0 — the version the live builds used.
2. `flutter pub get`
3. Signing: create `android/app/key.properties`:
   ```
   storePassword=...
   keyPassword=...
   keyAlias=examapps
   storeFile=/absolute/path/to/exam-apps-release.p12
   ```
   The build stops without it on purpose; there is no debug-signing fallback.
   The release keystore `exam-apps-release.p12` is in Adham's Google Drive, and its password
   is the "exam-apps-release-key" login in the vault.
4. Build:
   ```
   flutter build apk --release --flavor teacher -t lib/main_teacher.dart --split-per-abi
   flutter build apk --release --flavor student -t lib/main_student.dart --split-per-abi
   ```
   `--split-per-abi` is what produces the +1000 (arm32) / +2000 (arm64) versionCodes the
   in-app updater reads from `app-version.json`.

## Versions
`pubspec.yaml` carries the teacher version (4.3.7+8032). For a student build set
`version: 4.3.2+8033` first; both apps ship from this one tree.

## Assets
- `assets/fonts/`: all four IBM Plex Sans Arabic weights and `Cairo.ttf` (both OFL, from Google Fonts).
- Launcher icon: `mipmap-*/ic_launcher.png` are generated from the Midad logo at the repo root
  (`icon-512.png`). The shipped APKs use the same mark as adaptive icons; if you need the exact
  shipped icon set, rebuild it from the logo rather than copying the obfuscated `res/` names out of an APK.

## Notes
- `kVodafoneCashNumber` in `lib/src/core.dart` is a placeholder in this public copy. The real
  number is supplied in the private build; never commit it here.
- The updater reads `https://adhamahmedr99-droid.github.io/exam-platform/app-version.json`,
  picks the per-ABI entry through the `exam/abi` method channel (`MainActivity.kt`), and installs
  with `ota_update`.
- This tree was reconstructed from the build agent's recorded edits and verified with
  `flutter analyze` (0 errors) and against the shipped APKs' string tables. If you change it,
  commit it — that is the whole point of this folder.

## What the first build taught us
The 26 Nov snapshot never carried the Android `res/` tree, so the first build failed on
`style/LaunchTheme`, `style/NormalTheme`, `drawable/launch_background` and `mipmap/ic_launcher`.
All of it was rebuilt: `values/styles.xml` and `values-night/styles.xml` plus the launch
drawables come from the standard Flutter template, and `mipmap-*/ic_launcher.png` are generated
from the Midad logo at the repo root. Nothing in `res/` is app-specific, but treat it as
reconstructed rather than original.
