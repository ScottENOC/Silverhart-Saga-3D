param(
    [Parameter(Mandatory = $true)]
    [string]$ArchivePath
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$archive = (Resolve-Path $ArchivePath).Path
$destination = Join-Path $repoRoot "addons\godotjs-ext\bin\windows"
$temp = Join-Path $env:TEMP ("silverhart-godotjs-" + [guid]::NewGuid().ToString("N"))

$required = @(
    "godotjs-ext.windows.editor.x86_64.dll",
    "godotjs-ext.windows.template_debug.x86_64.dll",
    "godotjs-ext.windows.template_release.x86_64.dll"
)

try {
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    Expand-Archive -LiteralPath $archive -DestinationPath $temp -Force
    New-Item -ItemType Directory -Path $destination -Force | Out-Null

    foreach ($name in $required) {
        $source = Get-ChildItem -Path $temp -Filter $name -File -Recurse | Select-Object -First 1
        if ($null -eq $source) {
            throw "The workflow artifact does not contain required GodotJS binary: $name"
        }
        Copy-Item -LiteralPath $source.FullName -Destination (Join-Path $destination $name) -Force
    }

    Write-Host "Installed the pinned GodotJS QuickJS-NG Windows editor/debug/release binaries."
    Write-Host "Next, build the in-game Ara TypeScript bundle:"
    Write-Host "  pnpm --dir tools/ara_native install --no-frozen-lockfile"
    Write-Host "  pnpm --dir tools/ara_native build:godot-runtime"
}
finally {
    if (Test-Path $temp) {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}
