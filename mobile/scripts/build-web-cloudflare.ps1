param(
    [string]$ApiBaseUrl = "https://ecotech-br.pages.dev",
    [string]$SentryDsn = ""
)

$ErrorActionPreference = "Stop"

if (-not $ApiBaseUrl.StartsWith("https://")) {
    throw "Para publicacao no Cloudflare Pages, ApiBaseUrl deve usar HTTPS (ex.: https://ecotech-br.pages.dev)."
}

Push-Location (Join-Path $PSScriptRoot "..")
try {
    $argsList = @(
        "build", "web", "--release",
        "--web-resources-cdn",
        "--base-href=/",
        "--dart-define=ECOTECH_ENV=production",
        "--dart-define=ECOTECH_API_BASE_URL=$ApiBaseUrl"
    )
    if (-not [string]::IsNullOrWhiteSpace($SentryDsn)) {
        $argsList += "--dart-define=ECOTECH_SENTRY_DSN=$SentryDsn"
    }

    Write-Host "Compilando EcoTech PWA para Cloudflare Pages ($ApiBaseUrl)..." -ForegroundColor Green
    & flutter @argsList
    if ($LASTEXITCODE -ne 0) {
        throw "Falha no flutter build web."
    }

    if (Test-Path "web\_redirects") { Copy-Item "web\_redirects" "build\web\_redirects" -Force }
    if (Test-Path "web\_headers") { Copy-Item "web\_headers" "build\web\_headers" -Force }
    if (Test-Path "web\_worker.js") { Copy-Item "web\_worker.js" "build\web\_worker.js" -Force }
    Write-Host "Build pronto em mobile\build\web (pronto para deploy no projeto Cloudflare Pages ecotech-br)." -ForegroundColor Cyan
}
finally {
    Pop-Location
}
