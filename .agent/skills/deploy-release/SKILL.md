---
name: deploy-release
description: >-
  Use this skill when the user asks to deploy or publish a new GitHub Release for
  Open Manga Reader, uploading the Android split APKs (armeabi-v7a, arm64-v8a)
  and the Windows Inno Setup installer (windows-setup.exe).
---

# Deploy Release (GitHub Release + Upload APKs & Windows Setup)

Follow this workflow to publish a new GitHub Release matching repository tag conventions (`v<version>`).

## Prerequisites

- GitHub CLI (`gh`) installed and authenticated (`gh auth status`).
- Release artifacts already built via the `build-release` skill.

## Steps

### 1. Read Version & Check Git State

Run from the repository root (`e:\repo\flutter\my_manga_reader`):

```powershell
Select-String -Path pubspec.yaml -Pattern '^version:\s*(.+)$'
git branch --show-current
git status -s
git log -1 --oneline
```

- Tag format is `v<version>` (strip any optional `+build` suffix, e.g. `0.7.7` → `v0.7.7`).
- Confirm the version bump commit is already pushed to `origin/main` before creating the release.

### 2. Verify Required Artifacts

Confirm all 3 artifacts exist and display their sizes before publishing:

```powershell
$artifacts = @(
  "build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk",
  "build/app/outputs/flutter-apk/app-arm64-v8a-release.apk",
  "build/windows/windows-setup.exe"
)
Get-Item $artifacts | Select-Object Name, @{Name='SizeMB';Expression={[math]::Round($_.Length / 1MB, 2)}}, LastWriteTime
```

> If any artifact is missing, stop and inform the user (or run the `build-release` skill first). Do **not** publish a partial release.

### 3. Check GitHub CLI Auth & Existing Tag/Release

```powershell
gh auth status
gh release view v<version>
```

- If `v<version>` **does not exist**, proceed to Step 4.
- If `v<version>` **already exists**, stop and ask the user whether to overwrite the uploaded assets using `gh release upload v<version> <files...> --clobber` or bump to a new version.

### 4. Create GitHub Release & Upload Assets

Publish the release targeting `main` and upload both APKs and `windows-setup.exe`:

```powershell
gh release create v<version> `
  build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk `
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk `
  build/windows/windows-setup.exe `
  --target main `
  --title "v<version>" `
  --generate-notes
```

> If the user asks for a **draft** or **prerelease**, append `--draft` or `--prerelease`.
> If the user provides custom release notes, use `--notes "<notes>"` instead of `--generate-notes`.

### 5. Report Back

Summarize concisely:
- Release tag and URL (from `gh release create` output)
- Uploaded assets and file sizes (MB):
  - `app-armeabi-v7a-release.apk`
  - `app-arm64-v8a-release.apk`
  - `windows-setup.exe`
- Note if `--draft` or `--prerelease` was used
