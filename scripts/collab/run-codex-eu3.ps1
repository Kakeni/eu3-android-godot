param(
    [string]$Prompt = "",
    [string]$PromptFile = "",
    [string]$OutputFile = "",
    [string]$Model = "gpt-6.3-astra",
    [string]$ReasoningEffort = "high",
    [switch]$Ephemeral,
    [switch]$Json
)

$ErrorActionPreference = "Stop"
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

if ([string]::IsNullOrWhiteSpace($Prompt) -and [string]::IsNullOrWhiteSpace($PromptFile)) {
    Write-Error "Debes especificar -Prompt o -PromptFile."
    exit 1
}

if (-not [string]::IsNullOrWhiteSpace($PromptFile)) {
    $resolvedPromptPath = (Resolve-Path -LiteralPath $PromptFile).Path
    $Prompt = [System.IO.File]::ReadAllText($resolvedPromptPath, [System.Text.Encoding]::UTF8)
}

$Eu3AndroidRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$CodexBin = "C:\Users\lopez\Documents\Codex\2026-12-12\new-chat-6\codex-local\node_modules\.bin\codex.cmd"

if (-not (Test-Path $CodexBin)) {
    Write-Error "No se encontró el binario de Codex en: $CodexBin"
    exit 1
}

$env:CODEX_HOME = Join-Path $env:USERPROFILE ".codex"
Set-Location $Eu3AndroidRoot

$cmdArgs = @(
    "--sandbox", "workspace-write",
    "--ask-for-approval", "on-request",
    "-m", $Model,
    "-c", "model_reasoning_effort=`"$ReasoningEffort`"",
    "exec",
    "-C", $Eu3AndroidRoot,
    "--skip-git-repo-check"
)

if ($Ephemeral) {
    $cmdArgs += "--ephemeral"
}
if ($Json) {
    $cmdArgs += "--json"
}
if ($OutputFile) {
    $cmdArgs += @("-o", $OutputFile)
}

$cmdArgs += "-"
$Prompt | & $CodexBin @cmdArgs
exit $LASTEXITCODE
