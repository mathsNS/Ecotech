param(
    [Parameter(Mandatory = $true)]
    [string]$ApiBaseUrl,
    [string]$SentryDsn = "",
    [switch]$PularTestes
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($env:JAVA_HOME)) {
    $jbr = "C:\Program Files\Android\Android Studio\jbr"
    if (Test-Path (Join-Path $jbr "bin\java.exe")) {
        $env:JAVA_HOME = $jbr
    }
}

if (-not $ApiBaseUrl.StartsWith("https://")) {
    throw "Build Google Play exige ApiBaseUrl com HTTPS (ex.: https://api.ecotech.com.br)."
}

$mobileRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$keyProps = Join-Path $mobileRoot "android\key.properties"
$hasEnvSigning = -not [string]::IsNullOrWhiteSpace($env:ECOTECH_KEYSTORE_PATH)
if (-not (Test-Path $keyProps) -and -not $hasEnvSigning) {
    throw "Assinatura release nao encontrada. Rode mobile\scripts\gerar-keystore-play.ps1 ou configure ECOTECH_KEYSTORE_*."
}

$googleServices = Join-Path $mobileRoot "android\app\google-services.json"
if (-not (Test-Path $googleServices)) {
    Write-Warning "android/app/google-services.json nao encontrado: o build funciona, mas Push Notifications FCM ficarao inativas ate adicionar o arquivo do Firebase."
}

Push-Location $mobileRoot
try {
    if (-not $PularTestes) {
        Write-Host "1/3 Executando flutter analyze..." -ForegroundColor Green
        & flutter analyze --no-pub
        if ($LASTEXITCODE -ne 0) { throw "flutter analyze encontrou problemas." }

        Write-Host "2/3 Executando flutter test..." -ForegroundColor Green
        & flutter test --no-pub
        if ($LASTEXITCODE -ne 0) { throw "flutter test falhou." }
    }

    Write-Host "3/3 Gerando App Bundle (.aab) assinado e ofuscado para Google Play..." -ForegroundColor Green
    $buildArgs = @(
        "build", "appbundle", "--release",
        "--obfuscate",
        "--split-debug-info=build/app/outputs/symbols",
        "--android-project-arg=requireReleaseSigning=true",
        "--dart-define=ECOTECH_ENV=production",
        "--dart-define=ECOTECH_API_BASE_URL=$ApiBaseUrl"
    )
    if (-not [string]::IsNullOrWhiteSpace($SentryDsn)) {
        $buildArgs += "--dart-define=ECOTECH_SENTRY_DSN=$SentryDsn"
    }

    & flutter @buildArgs
    if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar app-release.aab." }

    Write-Host ""
    Write-Host "App Bundle pronto para upload no Google Play Console:" -ForegroundColor Cyan
    Write-Host " - AAB:     $mobileRoot\build\app\outputs\bundle\release\app-release.aab"
    Write-Host " - Simbolos: $mobileRoot\build\app\outputs\symbols"
}
finally {
    Pop-Location
}
