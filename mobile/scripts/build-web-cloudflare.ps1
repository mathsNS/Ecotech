param(
    [Parameter(Mandatory = $true)]
    [string]$ApiBaseUrl,
    [string]$SentryDsn = ""
)

$ErrorActionPreference = "Stop"

if (-not $ApiBaseUrl.StartsWith("https://")) {
    throw "Para publicacao no Cloudflare Pages, ApiBaseUrl deve usar HTTPS (ex.: https://api.ecotech.com.br)."
}

Push-Location (Join-Path $PSScriptRoot "..")
try {
    $argsList = @(
        "build", "web", "--release",
        "--dart-define=ECOTECH_ENV=production",
        "--dart-define=ECOTECH_API_BASE_URL=$ApiBaseUrl"
    )
    if (-not [string]::IsNullOrWhiteSpace($SentryDsn)) {
        $argsList += "--dart-define=ECOTECH_SENTRY_DSN=$SentryDsn"
    }

    Write-Host "Compilando EcoTech Web (Empresas) para Cloudflare Pages..." -ForegroundColor Green
    & flutter @argsList
    if ($LASTEXITCODE -ne 0) {
        throw "Falha no flutter build web."
    }

    Copy-Item "web\_redirects" "build\web\_redirects" -Force
    Write-Host "Build pronto em mobile\build\web (pronto para upload/deploy no Cloudflare Pages)." -ForegroundColor Cyan
}
finally {
    Pop-Location
}
