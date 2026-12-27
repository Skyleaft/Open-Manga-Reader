param(
    [string]$Version
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$IssFile = Join-Path $RepoRoot "openmangareader_setup.iss"
$PubspecFile = Join-Path $RepoRoot "pubspec.yaml"
$ReleaseExe = Join-Path $RepoRoot "build\windows\x64\runner\Release\my_manga_reader.exe"
$OutputDir = Join-Path $RepoRoot "build\windows"
$OutputExe = Join-Path $OutputDir "windows-setup.exe"

if (-not (Test-Path $IssFile)) {
    throw "Inno Setup script not found: $IssFile"
}

if (-not (Test-Path $ReleaseExe)) {
    throw "Windows release build not found: $ReleaseExe. Run 'flutter build windows --release' first."
}

if ([string]::IsNullOrWhiteSpace($Version)) {
    $VersionLine = Select-String -Path $PubspecFile -Pattern '^version:\s*(.+)$' | Select-Object -First 1
    if (-not $VersionLine) {
        throw "Could not read version from $PubspecFile"
    }
    $RawVersion = $VersionLine.Matches[0].Groups[1].Value.Trim()
    # Strip optional build number (+123) for installer display version
    $Version = ($RawVersion -split '\+')[0]
}

$IsccPath = $null
$IsccCmd = Get-Command iscc -ErrorAction SilentlyContinue
if ($IsccCmd) {
    $IsccPath = $IsccCmd.Source
} else {
    $Candidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe")
    )
    $IsccPath = $Candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}

if (-not $IsccPath) {
    throw "Inno Setup compiler (ISCC.exe) not found. Install Inno Setup 6 or add ISCC.exe to PATH."
}

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir | Out-Null
}

Write-Host "Building Windows installer v$Version using: $IsccPath"
& $IsccPath "/DMyAppVersion=$Version" $IssFile

if ($LASTEXITCODE -ne 0) {
    throw "ISCC failed with exit code $LASTEXITCODE"
}

if (Test-Path $OutputExe) {
    $SizeMB = [math]::Round((Get-Item $OutputExe).Length / 1MB, 2)
    Write-Host "Built installer: $OutputExe ($SizeMB MB)"
} else {
    throw "Expected installer output not found: $OutputExe"
}
