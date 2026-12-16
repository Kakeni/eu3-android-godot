param(
    [string]$Godot,
    [string]$AndroidSdk = "$env:LOCALAPPDATA\Android\Sdk"
)
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $project
if (-not $Godot) {
    $Godot = Join-Path $workspace ".tools\godot\Godot_v4.7.2-stable_win64_console.exe"
    if (-not (Test-Path -LiteralPath $Godot)) {
        $Godot = (Get-Command godot_console -ErrorAction Stop).Source
    }
}
$out = Join-Path $workspace "build"
New-Item -ItemType Directory -Path $out -Force | Out-Null
$apk = Join-Path $out "tres_costas_0_1.apk"
& $Godot --headless --path $project --import
if ($LASTEXITCODE) { throw "Falló la importación." }
& $Godot --headless --path $project --script res://tests/campaign_test.gd
if ($LASTEXITCODE) { throw "Fallaron las pruebas." }
& $Godot --headless --path $project --export-debug Android $apk
if ($LASTEXITCODE) { throw "Falló la exportación." }
$signer = Get-ChildItem (Join-Path $AndroidSdk "build-tools") -Recurse -Filter apksigner.bat |
    Sort-Object FullName -Descending | Select-Object -First 1
if (-not $signer) { throw "Falta apksigner en Android SDK Build Tools." }
& $signer.FullName verify --verbose $apk
if ($LASTEXITCODE) { throw "Falló la verificación de firma." }
Get-Item -LiteralPath $apk | Select-Object FullName, Length
