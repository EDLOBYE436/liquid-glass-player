<#
    Builds a release APK for the Liquid Glass player.

    Usage:
        powershell -ExecutionPolicy Bypass -File .\build_apk.ps1
        powershell -ExecutionPolicy Bypass -File .\build_apk.ps1 -Split
        powershell -ExecutionPolicy Bypass -File .\build_apk.ps1 -AndroidSdk C:\Android\sdk -JavaHome C:\Java\jdk-21

    -Split produces per-ABI APKs (smaller downloads for arm64 phones).
#>
param(
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [switch]$Split
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $root

try {
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
        throw 'flutter is not on PATH. Install Flutter 3.22+ and reopen the shell.'
    }
    if (-not (Test-Path 'android\gradlew.bat')) {
        throw 'android/ is missing. Run .\bootstrap.ps1 once before building.'
    }

    if ($AndroidSdk) {
        $env:ANDROID_HOME = $AndroidSdk
        $env:ANDROID_SDK_ROOT = $AndroidSdk
    }
    if ($JavaHome) {
        $env:JAVA_HOME = $JavaHome
        $env:Path = (Join-Path $JavaHome 'bin') + ';' + $env:Path
    }

    Write-Host 'Resolving packages...' -ForegroundColor Cyan
    flutter pub get

    $args = @('build', 'apk', '--release')
    if ($Split) { $args += '--split-per-abi' }

    Write-Host 'Building release APK (first run downloads Gradle + AGP)...' -ForegroundColor Cyan
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "flutter build failed with exit code $LASTEXITCODE" }

    $out = Join-Path $root 'build\app\outputs\flutter-apk'
    Write-Host ''
    Write-Host 'APK(s):' -ForegroundColor Green
    Get-ChildItem $out -Filter '*.apk' |
        Sort-Object Length -Descending |
        ForEach-Object {
            Write-Host ('  {0}  {1:N1} MB' -f $_.FullName, ($_.Length / 1MB))
        }
    Write-Host ''
    Write-Host 'Install on a connected phone:  flutter install'
}
finally {
    Pop-Location
}
