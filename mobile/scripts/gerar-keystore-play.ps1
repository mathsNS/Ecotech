param(
    [string]$Alias = "ecotech-upload",
    [string]$KeystorePath = "$PSScriptRoot\..\android\ecotech-upload.jks"
)

$ErrorActionPreference = "Stop"

$resolvedKeystore = [System.IO.Path]::GetFullPath($KeystorePath)
if (Test-Path $resolvedKeystore) {
    throw "Keystore ja existe em $resolvedKeystore. Nao sobrescreva uma chave de upload ja publicada na Play Store!"
}

$keytool = Get-Command keytool -ErrorAction SilentlyContinue
if (-not $keytool) {
    throw "keytool nao encontrado no PATH. Instale o JDK 17+ ou abra o terminal com JAVA_HOME configurado."
}

$storePass = Read-Host -Prompt "Digite uma senha forte para a Keystore (min. 12 caracteres)" -AsSecureString
$storePassPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($storePass)
)
if ($storePassPlain.Length -lt 8) {
    throw "Use uma senha com pelo menos 8 caracteres."
}

Write-Host "Gerando chave de upload RSA 2048-bit (validade 27 anos)..." -ForegroundColor Green
& keytool -genkey -v `
    -keystore $resolvedKeystore `
    -keyalg RSA -keysize 2048 -validity 10000 `
    -alias $Alias `
    -storepass $storePassPlain `
    -keypass $storePassPlain `
    -dname "CN=EcoTech, OU=Mobile, O=EcoTech, L=Juazeiro do Norte, ST=CE, C=BR"

if ($LASTEXITCODE -ne 0) {
    throw "Falha ao gerar keystore com keytool."
}

$propsPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\android\key.properties"))
$escapedPath = $resolvedKeystore -replace "\\", "/"
@"
storePassword=$storePassPlain
keyPassword=$storePassPlain
keyAlias=$Alias
storeFile=$escapedPath
"@ | Set-Content -Path $propsPath -Encoding UTF8

Write-Host ""
Write-Host "Keystore criada com sucesso!" -ForegroundColor Cyan
Write-Host " - Keystore: $resolvedKeystore"
Write-Host " - Properties: $propsPath (gitignored)"
Write-Host "IMPORTANTE: Faca backup seguro fora do Git da keystore e da senha." -ForegroundColor Yellow
