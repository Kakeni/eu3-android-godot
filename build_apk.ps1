# Compilacion en un clic del APK ARM64 de Europa Universalis III (Juego Base) en Godot 4.7.2
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Godot = Join-Path $Root ".tools\godot\Godot_v4.7.2-stable_win64_console.exe"
$Proj  = Join-Path $Root "godot"
$BuildDir = Join-Path $Root "build"
$OutApk = Join-Path $BuildDir "eu3_base_arm64.apk"
$Keystore = Join-Path $Root ".tools\debug.keystore"

New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

# 1) Verificar keystore de firma debug
if (-not (Test-Path $Keystore)) {
    Write-Host "Generando debug.keystore..."
    & keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore $Keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
}

# 2) Verificar plantillas Android de Godot 4.7.2
$TplDir = "$env:APPDATA\Godot\export_templates\4.7.2.stable"
if (-not (Test-Path "$TplDir\android_debug.apk")) {
    Write-Host "Descargando plantilla Android de Godot 4.7.2..."
    python (Join-Path $Root "tools\fetch_android_template.py")
}

# 3) Configurar rutas Java/Android SDK en editor_settings de Godot
$AndroidSdk = "$env:LOCALAPPDATA\Android\Sdk"
python (Join-Path $Root "tools\configure_android_export.py")

# 4) Importar recursos y exportar APK ARM64 firmado
Write-Host "Importando recursos en Godot..."
& $Godot --headless --path $Proj --import
Write-Host "Compilando APK ARM64 -> $OutApk ..."
& $Godot --headless --path $Proj --export-debug "Android" $OutApk
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $OutApk)) {
    throw "Falló la exportación del APK (exit=$LASTEXITCODE)."
}

# 5) Verificar firma con apksigner
$ApkSigner = Get-ChildItem "$AndroidSdk\build-tools" -Recurse -Filter "apksigner.bat" | Sort-Object FullName -Descending | Select-Object -First 1
if ($ApkSigner) {
    & $ApkSigner.FullName verify --verbose $OutApk
}
$SizeMB = [math]::Round((Get-Item $OutApk).Length / 1MB, 2)
Write-Host "OK APK generado: $OutApk ($SizeMB MB)"
