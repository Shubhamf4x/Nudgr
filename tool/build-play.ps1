param(
    [ValidateRange(54014, 2100000000)]
    [int]$BuildNumber = 54014
)
$ErrorActionPreference = 'Stop'
$key = $env:REVENUECAT_ANDROID_KEY
if ([string]::IsNullOrWhiteSpace($key)) {
    $key = Read-Host 'RevenueCat public Google Play SDK key (goog_...)'
}
if ($key -cnotmatch '^goog_[A-Za-z0-9]{12,}$') {
    throw 'Use the public Google Play SDK key from RevenueCat.'
}
Push-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
try {
    flutter build appbundle --release --build-name=1.7.0 "--build-number=$BuildNumber" --dart-define=NUDGR_PLAY=true "--dart-define=REVENUECAT_ANDROID_KEY=$key"
    if ($LASTEXITCODE -ne 0) { throw 'Play bundle build failed.' }
} finally {
    Pop-Location
}
