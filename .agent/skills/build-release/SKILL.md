---
name: build-release
description: >-
  Use this skill when the user asks to build release artifacts for Open Manga Reader:
  bump the version in pubspec.yaml and openmangareader_setup.iss, build Android APKs
  split per ABI (android-arm and android-arm64 only), build the Windows desktop release
  and Inno Setup installer (output in build/windows), then commit and push.
---

# Build Release (Bump Version, Android ARM/ARM64 Split APK, Windows + Installer, Push)

Follow this workflow in order and report the new version, exact artifact paths/sizes, and commit hash.

## Steps

### 1. Pre-flight Check

Run from the repository root (`e:\repo\flutter\my_manga_reader`):

- Verify `.env` exists (required by `pubspec.yaml` assets):
  ```powershell
  Test-Path .env
  ```
- Run `flutter pub get` only if dependencies changed or `.dart_tool` is missing.
- Ensure there are no analyzer errors before building:
  ```powershell
  flutter analyze
  ```

> If `.env` is missing, stop and notify the user instead of building a broken artifact.

### 2. Bump Version

Read `version:` in `pubspec.yaml` and bump it **before** building:
- Default to a **patch** bump (e.g., `0.7.6` → `0.7.7`, or `0.7.6+12` → `0.7.7+13` if a build number is present), unless the user specifies `minor`, `major`, or an exact version.
- Also update the default `#define MyAppVersion "..."` value in `openmangareader_setup.iss` (without the `+build` suffix) so the installer script stays in sync with `pubspec.yaml`.
- Confirm both updated lines.

### 3. Build Android APK (Split per ABI: ARM & ARM64 Only)

Target only `android-arm` (`armeabi-v7a`) and `android-arm64` (`arm64-v8a`) — do **not** include `android-x64`:

```powershell
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

Expected outputs:
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk`
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`

### 4. Build Windows Release

Only proceed after the Android build succeeds:

```powershell
flutter build windows --release
```

Expected output directory:
- `build/windows/x64/runner/Release/`

### 5. Build Windows Installer (Inno Setup)

Compile `openmangareader_setup.iss` into `build/windows/windows-setup.exe` using the helper script (automatically reads the version from `pubspec.yaml`):

```powershell
pwsh -NoProfile -File scripts/build_windows_installer.ps1
```

Expected output:
- `build/windows/windows-setup.exe`

### 6. Verify Artifacts

Confirm the generated artifacts exist and display their sizes:

```powershell
Get-Item build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk, build/app/outputs/flutter-apk/app-arm64-v8a-release.apk, build/windows/windows-setup.exe | Select-Object Name, @{Name='SizeMB';Expression={[math]::Round($_.Length / 1MB, 2)}}, LastWriteTime
Get-ChildItem build/windows/x64/runner/Release/*.exe | Select-Object Name, @{Name='SizeMB';Expression={[math]::Round($_.Length / 1MB, 2)}}, LastWriteTime
```

### 7. Commit & Push

Only run after Android, Windows, and installer builds all succeed:

```powershell
git add pubspec.yaml openmangareader_setup.iss
git commit -m "chore(release): bump version to v<new-version>"
git push
```

> Do not stage `build/` artifacts or unrelated dirty files unless explicitly requested.

### 8. Report Back

Report back concisely with:
- Previous → new version in `pubspec.yaml` and `openmangareader_setup.iss`
- Build status for Android (`armeabi-v7a`, `arm64-v8a`), Windows release, and Inno Setup installer
- Exact artifact paths and file sizes (MB)
- Commit hash and push status
- Any warnings or errors encountered (if a build fails, report the error and do **not** commit or push)
