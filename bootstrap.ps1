<#
    Bootstraps the platform scaffolding for the Liquid Glass player.

    The Dart code, the Android host and the iOS host are complete in this
    repository. The only thing that cannot be shipped as text is the binary
    Gradle wrapper (gradle/wrapper/gradle-wrapper.jar) and the Xcode project
    file, so this script asks `flutter create` to generate those, then drops the
    real native sources on top.

    Usage (Flutter must be on PATH):
        powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1
#>

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $root

try {
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
        throw "flutter was not found on PATH. Install Flutter 3.22+ and reopen the shell."
    }

    if (-not (Test-Path 'gradlew.bat') -and -not (Test-Path 'android\gradlew.bat')) {
        Write-Host "Generating platform scaffolding with flutter create..." -ForegroundColor Cyan

        $backup = Join-Path $env:TEMP 'liquidglass-backup'
        New-Item -ItemType Directory -Force -Path $backup | Out-Null
        Copy-Item 'pubspec.yaml' (Join-Path $backup 'pubspec.yaml') -Force
        Copy-Item 'README.md' (Join-Path $backup 'README.md') -Force
        Copy-Item 'lib\main.dart' (Join-Path $backup 'main.dart') -Force

        flutter create --platforms=android,ios --org com.worldis391 --project-name liquid_glass_player .

        # flutter create may rewrite these; restore the versions that match lib/.
        Copy-Item (Join-Path $backup 'pubspec.yaml') 'pubspec.yaml' -Force
        Copy-Item (Join-Path $backup 'README.md') 'README.md' -Force
        Copy-Item (Join-Path $backup 'main.dart') 'lib\main.dart' -Force

        # The generated counter-app test references a widget that does not exist here.
        if (Test-Path 'test\widget_test.dart') {
            Remove-Item 'test\widget_test.dart' -Force
            if (-not (Get-ChildItem 'test' -ErrorAction SilentlyContinue)) {
                Remove-Item 'test' -Recurse -Force
            }
        }
    }
    else {
        Write-Host "Platform scaffolding already present, skipping flutter create." -ForegroundColor DarkGray
    }

    Write-Host "Installing native sources..." -ForegroundColor Cyan
    $ktTarget = 'android\app\src\main\kotlin\com\worldis391\liquid_glass_player'
    New-Item -ItemType Directory -Force -Path $ktTarget | Out-Null
    Copy-Item 'platform\android\app\src\main\kotlin\com\worldis391\liquid_glass_player\MainActivity.kt' `
        (Join-Path $ktTarget 'MainActivity.kt') -Force
    Copy-Item 'platform\android\app\src\main\AndroidManifest.xml' 'android\app\src\main\AndroidManifest.xml' -Force
    Copy-Item 'platform\ios\Runner\AppDelegate.swift' 'ios\Runner\AppDelegate.swift' -Force
    Copy-Item 'platform\ios\Runner\Info.plist' 'ios\Runner\Info.plist' -Force

    # The generated Android label/window theme are fine; only the package path matters.
    Write-Host "Fetching packages..." -ForegroundColor Cyan
    flutter pub get

    Write-Host ""
    Write-Host "Done. Next steps:" -ForegroundColor Green
    Write-Host "  flutter run                       # on a connected phone"
    Write-Host "  flutter build apk --release       # Android"
    Write-Host "  flutter build ios --release       # macOS + Xcode only"
}
finally {
    Pop-Location
}
