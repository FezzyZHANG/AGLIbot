# Build a commit as a release, record it in <runtime>\data\release.json and restart the bot.
# A verified database checkpoint and the previous pointer travel together. See docs/DEPLOY.md.
param(
    [Parameter(Mandatory)][string]$Runtime,
    [string]$Commit = 'main',
    [string]$Rollback,
    [ValidateRange(1,3600)][int]$ReadyTimeoutSeconds = 90,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'

# Windows PowerShell turns a native command's stderr (cargo progress, git warnings) into errors
# when output is redirected; run them with output as plain text and check the exit code instead.
function Native {
    $ErrorActionPreference = 'Continue'
    & $args[0] $args[1..($args.Count - 1)] 2>&1 | ForEach-Object { "$_" }
}

$rt = (Resolve-Path -LiteralPath $Runtime).Path
$cfg = Get-Content -Encoding UTF8 -Raw -LiteralPath (Join-Path $rt 'runtime.json') | ConvertFrom-Json
$src = $cfg.source

. (Join-Path $PSScriptRoot 'release-transaction.ps1')
$data = Join-Path $rt 'data'
$backupRoot = Join-Path $data 'deploy-backups'
New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
$pointer = Join-Path $data 'release.json'
$lock = [IO.File]::Open((Join-Path $data 'deploy.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
$priorRoot = $env:AGLI_ROOT
try {
    $env:AGLI_ROOT = $rt
    Push-Location $rt
    try {
        if ($Rollback) {
            $checkpoint = (Resolve-Path -LiteralPath $Rollback).Path
            if ([IO.Path]::GetDirectoryName($checkpoint) -ne $backupRoot) { throw 'checkpoint outside this runtime' }
            $maintenance = Join-Path $checkpoint 'maintenance.exe'
            if (-not (Test-Path -LiteralPath (Join-Path $checkpoint 'complete'))) { throw 'incomplete checkpoint' }
            Restore-Checkpoint
            return
        }
        $target = Native git -C $src rev-parse --verify "$Commit^{commit}"
        if ($LASTEXITCODE -ne 0) { throw "unknown commit $Commit" }
        if (Test-Path -LiteralPath $pointer) {
            $cur = Get-Content -Encoding UTF8 -Raw -LiteralPath $pointer | ConvertFrom-Json
            if ($cur.commit -ne $target) {
                Native git -C $src merge-base --is-ancestor $cur.commit $target
                if ($LASTEXITCODE -ne 0 -and -not $Force) {
                    throw "$Commit ($target) does not contain the running release $($cur.commit) ($($cur.origin)); merge it first or pass -Force"
                }
            }
        }

        $wt = Join-Path $env:TEMP ("aglibot-deploy-" + [Guid]::NewGuid())
        Native git -C $src worktree add -q --detach $wt $target
        if ($LASTEXITCODE -ne 0) { throw 'worktree add failed' }
        try {
            $targetDir = Join-Path $src "target\deploy\$target"
            Push-Location $wt
            try {
                $metadata = Native cargo metadata --no-deps --format-version 1
                if ($LASTEXITCODE -ne 0) { throw 'cargo metadata failed' }
                $bins = ($metadata | ConvertFrom-Json).packages.targets | Where-Object { $_.kind -contains 'bin' }
                $split = 'stickers-web' -in $bins.name
                Native cargo build --locked --offline --release --bins --target-dir $targetDir | Select-Object -Last 3
                if ($LASTEXITCODE -ne 0) { throw 'release build failed' }
            } finally { Pop-Location }
            $releaseDir = Join-Path $data "releases\$target"
            New-Item -ItemType Directory -Force -Path $releaseDir | Out-Null
            foreach ($bin in $bins) {
                $built = Join-Path $targetDir "release\$($bin.name).exe"
                $dest = Join-Path $releaseDir "$($bin.name).exe"
                if (Test-Path -LiteralPath $dest) {
                    if ((Get-FileHash $built).Hash -ne (Get-FileHash $dest).Hash) {
                        # Keep the image referenced by any previous pointer available for rollback.
                        $releaseDir = Join-Path $data ("releases\$target-" + [Guid]::NewGuid())
                        New-Item -ItemType Directory -Path $releaseDir | Out-Null
                        break
                    }
                }
            }
            foreach ($bin in $bins) {
                $dest = Join-Path $releaseDir "$($bin.name).exe"
                if (-not (Test-Path -LiteralPath $dest)) { Copy-Item -LiteralPath (Join-Path $targetDir "release\$($bin.name).exe") -Destination $dest }
            }
            $exe = Join-Path $releaseDir 'aglibot.exe'
            $schemaSource = Join-Path $wt 'src\store\migrate.rs'
            $legacy = -not (Test-Path -LiteralPath $schemaSource)
            $hasPreflight = -not $legacy -and (Select-String -LiteralPath $schemaSource -Pattern '"--preflight"' -SimpleMatch -Quiet)
            Native git --no-pager diff --no-index --stat -- (Join-Path $wt 'config') (Join-Path $rt 'config')
        } finally {
            Native git -C $src worktree remove --force $wt | Out-Null
        }

        $maintenance = $exe
        if (-not $hasPreflight) {
            $toolRoot = Split-Path $PSScriptRoot -Parent
            $toolsTarget = Join-Path $toolRoot 'target'
            Native cargo build --locked --offline --manifest-path (Join-Path $toolRoot 'Cargo.toml') --bin aglibot --target-dir $toolsTarget | Select-Object -Last 3
            if ($LASTEXITCODE -ne 0) { throw 'maintenance tool build failed' }
            $maintenance = Join-Path $toolsTarget 'debug\aglibot.exe'
        }
        if ($legacy) { Invoke-Maintenance --legacy-check } else {
            & $maintenance migrate-bson --preflight
            if ($LASTEXITCODE -notin 0,3) { throw 'schema preflight failed' }
        }
        $release = [ordered]@{ commit = $target; exe = $exe; exe_sha256 = (Get-FileHash $exe).Hash.ToLower()
            origin = 'manual'; at = (Get-Date).ToUniversalTime().ToString('o') }
        if ($split) {
            $release.stickers_web_exe = Join-Path $releaseDir 'stickers-web.exe'
            $release.stickers_web_sha256 = (Get-FileHash $release.stickers_web_exe).Hash.ToLower()
        }
        $checkpoint = Join-Path $backupRoot ([Guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $checkpoint | Out-Null
        Copy-Item -LiteralPath $maintenance -Destination (Join-Path $checkpoint 'maintenance.exe')
        if (Test-Path -LiteralPath $pointer) { Copy-Item -LiteralPath $pointer -Destination (Join-Path $checkpoint 'previous.json') }
        $candidate = Join-Path $checkpoint 'candidate.json'
        [IO.File]::WriteAllText($candidate, ($release | ConvertTo-Json))
        "rollback checkpoint: $checkpoint"
        $canRestore = $false
        try {
            Stop-ReleaseWriters
            Invoke-Maintenance --backup (Join-Path $checkpoint 'database')
            [IO.File]::WriteAllText((Join-Path $checkpoint 'complete'), '')
            $canRestore = $true
            if ($legacy) { Invoke-Maintenance --legacy-check } else {
                & $maintenance migrate-bson --preflight
                if ($LASTEXITCODE -eq 3) { Invoke-Maintenance --apply }
                elseif ($LASTEXITCODE -ne 0) { throw 'offline preflight failed' }
                Invoke-Maintenance --preflight
            }
            Set-ReleasePointer $candidate
            Start-ReleaseWriters
        } catch {
            $failure = $_
            if ($canRestore) { Restore-Checkpoint }
            elseif (Test-Path -LiteralPath $pointer) { Stop-ReleaseWriters; Start-ReleaseWriters }
            throw $failure
        }
    } finally { Pop-Location }
} finally {
    $env:AGLI_ROOT = $priorRoot
    $lock.Dispose()
}
exit 0
