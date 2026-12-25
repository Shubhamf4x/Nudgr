param(
    [ValidateRange(54014, 2100000000)]
    [int]$BuildNumber = 54023,
    [string]$TrialServer = $env:NUDGR_TRIAL_SERVER
)
$ErrorActionPreference = 'Stop'
$key = $env:REVENUECAT_ANDROID_KEY
if ([string]::IsNullOrWhiteSpace($key)) {
    $key = Read-Host 'RevenueCat public Google Play SDK key (goog_...)'
}
if ($key -cnotmatch '^goog_[A-Za-z0-9]{12,}$') {
    throw 'Use the public Google Play SDK key from RevenueCat.'
}
if ([string]::IsNullOrWhiteSpace($TrialServer)) {
    Write-Warning 'No trial server set. The 7-day trial link will be hidden in this build.'
    $TrialServer = ''
} elseif ($TrialServer -cnotmatch '^https://[a-z0-9.-]+/?$') {
    throw 'The trial server must be an https address without a path.'
}
$letter = 'N', 'R', 'T', 'V', 'W' | Where-Object { -not (Test-Path "${_}:\") } | Select-Object -First 1
if (-not $letter) { throw 'No free drive letter for a private build path.' }
$drive = "${letter}:"
subst $drive (Split-Path -Parent $PSScriptRoot)
if ($LASTEXITCODE -ne 0) { throw 'The build drive could not be created.' }
Push-Location -LiteralPath "$drive\"
try {
    foreach ($kind in 'apk', 'appbundle') {
        flutter build $kind --release --build-name=1.7.0 "--build-number=$BuildNumber" --dart-define=NUDGR_PLAY=true "--dart-define=REVENUECAT_ANDROID_KEY=$key" "--dart-define=NUDGR_TRIAL_SERVER=$TrialServer"
        if ($LASTEXITCODE -ne 0) { throw "Play $kind build failed." }
    }
} finally {
    Pop-Location
    subst $drive /D
    Remove-Item -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'build\app\intermediates\flutter') -Recurse -Force -ErrorAction SilentlyContinue
}
