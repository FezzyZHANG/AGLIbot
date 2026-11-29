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
$marker = Join-Path $data 'deploy-transaction.json'
$priorRoot = $env:AGLI_ROOT
$priorExpected = $env:AGLI_EXPECT_DATABASE
$priorTransaction = $env:AGLI_DEPLOY_TRANSACTION
try {
    $env:AGLI_EXPECT_DATABASE = Expected-Database $rt
    $env:AGLI_ROOT = $rt
    Push-Location -LiteralPath $rt
    try {
        $active = if ([IO.File]::Exists($marker)) { Read-Json $marker }
        if ([IO.File]::Exists($marker) -and (-not $Rollback -or -not $active.id)) {
            throw "unfinished deployment; use -Rollback $($active.checkpoint)"
        }
        if ($Rollback) {
            $checkpoint = (Resolve-Path -LiteralPath $Rollback).Path
            if ([IO.Path]::GetDirectoryName($checkpoint) -ne $backupRoot) { throw 'checkpoint outside this runtime' }
            $maintenance = Join-Path $checkpoint 'maintenance.exe'
            $txn = Read-Json (Join-Path $checkpoint 'checkpoint.json')
            if (-not $txn.id -or $txn.checkpoint -ne $checkpoint -or
                ($active -and ($active.id -ne $txn.id -or $active.checkpoint -ne $checkpoint))) { throw 'checkpoint transaction mismatch' }
            $txn.phase = if ($active) { $active.phase } else { 'manual-rollback' }
            $env:AGLI_DEPLOY_TRANSACTION = $txn.id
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
            $schemaSource = Join-Path $wt 'src\store\migrate.rs'
            $legacy = -not (Test-Path -LiteralPath $schemaSource)
            $hasPreflight = -not $legacy -and (Select-String -LiteralPath $schemaSource -Pattern '"--preflight"' -SimpleMatch -Quiet)
            if (-not $legacy -and -not $hasPreflight) { throw 'native target lacks --preflight' }
            $targetDir = Join-Path $src "target\deploy\$target"
            Push-Location -LiteralPath $wt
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
                    if ((File-Hash $built) -ne (File-Hash $dest)) {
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
            Native git --no-pager diff --no-index --stat -- (Join-Path $wt 'config') (Join-Path $rt 'config')
        } finally {
            Native git -C $src worktree remove --force $wt | Out-Null
        }

        $maintenance = $exe
        if (-not $hasPreflight) {
            $toolRoot = [IO.Path]::GetDirectoryName($PSScriptRoot)
            $toolsTarget = Join-Path $toolRoot 'target'
            Native cargo build --locked --offline --manifest-path (Join-Path $toolRoot 'Cargo.toml') --bin aglibot --target-dir $toolsTarget | Select-Object -Last 3
            if ($LASTEXITCODE -ne 0) { throw 'maintenance tool build failed' }
            $maintenance = Join-Path $toolsTarget 'debug\aglibot.exe'
        }
        $release = [ordered]@{ commit = $target; exe = $exe; exe_sha256 = (File-Hash $exe)
            origin = 'manual'; at = (Get-Date).ToUniversalTime().ToString('o') }
        if ($split) {
            $release.stickers_web_exe = Join-Path $releaseDir 'stickers-web.exe'
            $release.stickers_web_sha256 = (File-Hash $release.stickers_web_exe)
        }
        $checkpoint = Join-Path $backupRoot ([Guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $checkpoint | Out-Null
        Copy-Item -LiteralPath $maintenance -Destination (Join-Path $checkpoint 'maintenance.exe')
        $toolHash = File-Hash $maintenance
        $maintenance = Join-Path $checkpoint 'maintenance.exe'
        Assert-Hash $maintenance $toolHash
        $previous = Join-Path $checkpoint 'previous.json'
        $hadPrevious = [IO.File]::Exists($pointer)
        $previousHash = $null
        if ($hadPrevious) {
            Assert-Images (Read-Json $pointer)
            Write-Durable $previous ([IO.File]::ReadAllBytes($pointer))
            $previousHash = File-Hash $previous
        }
        $candidate = Join-Path $checkpoint 'candidate.json'
        Write-Durable $candidate ([Text.Encoding]::UTF8.GetBytes(($release | ConvertTo-Json)))
        $txn = [ordered]@{
            id = [IO.Path]::GetFileName($checkpoint); checkpoint = $checkpoint; phase = 'prepared'
            had_previous = $hadPrevious; previous_sha256 = $previousHash; candidate_sha256 = File-Hash $candidate
            maintenance_sha256 = $toolHash
        }
        Write-Durable (Join-Path $checkpoint 'checkpoint.json') ([Text.Encoding]::UTF8.GetBytes(($txn | ConvertTo-Json)))
        "rollback checkpoint: $checkpoint"
        if ($legacy) { $null = Invoke-Maintenance 'preflight' @('--legacy-check') }
        else { $null = Invoke-Maintenance 'preflight' @('--preflight') @(0,3) }
        $env:AGLI_DEPLOY_TRANSACTION = $txn.id
        Set-Phase 'prepared'
        try {
            Stop-ReleaseWriters
            Set-Phase 'backup'
            $null = Invoke-Maintenance 'backup' @('--backup',(Join-Path $checkpoint 'database'))
            Write-Durable (Join-Path $checkpoint 'complete') ([byte[]]@())
            Set-Phase 'migrating'
            if ($legacy) { $null = Invoke-Maintenance 'offline-preflight' @('--legacy-check') }
            else {
                if ((Invoke-Maintenance 'offline-preflight' @('--preflight') @(0,3)) -eq 3) {
                    $null = Invoke-Maintenance 'apply' @('--apply')
                }
                $null = Invoke-Maintenance 'verify' @('--preflight')
            }
            Set-Phase 'switching'
            Assert-Hash $candidate $txn.candidate_sha256
            Set-ReleasePointer $candidate
            Set-Phase 'starting-page'
            Start-PageReady
            Set-Phase 'starting-bot'
            Start-BotReady
            Assert-Hash $pointer $txn.candidate_sha256
            Confirm-Services
            [IO.File]::Delete($marker)
        } catch {
            $failure = $_
            if ($txn.phase -eq 'bot-ready') { throw "$failure; inspect services or use -Rollback $checkpoint" }
            try { Restore-Checkpoint } catch { throw "deployment failed: $failure | recovery failed: $_; use -Rollback $checkpoint" }
            throw $failure
        }
    } finally { Pop-Location }
} finally {
    $env:AGLI_ROOT = $priorRoot
    $env:AGLI_EXPECT_DATABASE = $priorExpected
    $env:AGLI_DEPLOY_TRANSACTION = $priorTransaction
    $lock.Dispose()
}
exit 0
