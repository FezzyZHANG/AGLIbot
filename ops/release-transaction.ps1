# Dot-sourced by deploy.ps1. All paths are scoped to its resolved runtime.
$rollbackWarning = 'Rollback discards database writes made after the checkpoint.'
function Stop-ReleaseWriters {
    $prefix = $rt.TrimEnd('\') + '\'
    # A cmd launcher may exist before its child appears in the PID file.
    $launcherPrefix = "cmd.exe /d /s /c `"set `"AGLI_ROOT=$rt`"&&"
    foreach ($parent in Get-CimInstance Win32_Process -Filter "Name='cmd.exe'") {
        if ($parent.CommandLine -and $parent.CommandLine.StartsWith($launcherPrefix, [StringComparison]::OrdinalIgnoreCase) -and
            $parent.CommandLine -match '(aglibot|stickers-web)\.exe"') {
            $handle = Get-Process -Id $parent.ProcessId -ErrorAction SilentlyContinue
            if ($handle -and $handle.ProcessName -eq 'cmd') {
                Stop-Process -InputObject $handle -Confirm:$false
                if (-not $handle.WaitForExit(30000)) { throw 'release launcher did not stop' }
            }
        }
    }
    $filter = "Name='aglibot.exe' OR Name='stickers-web.exe'"
    foreach ($writer in Get-CimInstance Win32_Process -Filter $filter) {
        if (-not $writer.ExecutablePath) { throw 'writer image unavailable; cannot confirm quiescence' }
        if (-not $writer.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $process = Get-Process -Id $writer.ProcessId -ErrorAction SilentlyContinue
        if ($process -and $process.Path -eq $writer.ExecutablePath) {
            Stop-Process -InputObject $process -Confirm:$false
            if (-not $process.WaitForExit(30000)) { throw 'release writer did not stop' }
        }
    }
    foreach ($record in 'data\logs\current.json','data\logs\stickers-web.json') {
        $file = Join-Path $rt $record
        if (Test-Path -LiteralPath $file) {
            $old = Get-Content -Encoding UTF8 -Raw -LiteralPath $file | ConvertFrom-Json
            $p = Get-CimInstance Win32_Process -Filter "($filter) AND ProcessId=$($old.pid)"
            if ($p) { throw 'recorded writer still running; stop it explicitly' }
        }
    }
    if (Get-CimInstance Win32_Process -Filter $filter | Where-Object {
        -not $_.ExecutablePath -or $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
    }) { throw 'could not confirm writer shutdown' }
}

function Set-ReleasePointer([string]$sourceFile) {
    Write-Durable $pointer ([IO.File]::ReadAllBytes($sourceFile))
}

function Get-LaunchedImage($record) {
    Get-CimInstance Win32_Process -Filter "ParentProcessId=$($record.launcher_pid)" |
        Where-Object { $_.ExecutablePath -eq $record.exe } | Select-Object -First 1
}

function Confirm-LaunchPid($record, $image, $file) {
    if ($record.pid -ne $image.ProcessId) {
        $record.pid = $image.ProcessId
        [IO.File]::WriteAllText($file, ($record | ConvertTo-Json))
    }
}

function Start-BotReady {
    & (Join-Path $PSScriptRoot 'start-bot.ps1') -Runtime $rt
    $botRecord = Join-Path $rt 'data\logs\current.json'
    $bot = Get-Content -Encoding UTF8 -LiteralPath $botRecord -Raw | ConvertFrom-Json
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $image = Get-LaunchedImage $bot
        if ($image.ExecutablePath -eq $bot.exe -and (Test-Path -LiteralPath $bot.out) -and (Select-String -LiteralPath $bot.out -Pattern 'AGLI is up' -SimpleMatch -Quiet)) {
            Confirm-LaunchPid $bot $image $botRecord
            break
        }
        if ($timer.Elapsed.TotalSeconds -ge $ReadyTimeoutSeconds) { throw 'bot readiness timeout' }
        Start-Sleep -Milliseconds 200
    }
}

function Start-PageReady {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $pageArgs = @{ Runtime = $rt }
    $record = Join-Path $rt 'data\logs\stickers-web.json'
    if (Test-Path -LiteralPath $record) { $pageArgs.Port = (Get-Content -Encoding UTF8 -LiteralPath $record -Raw | ConvertFrom-Json).port }
    & (Join-Path $PSScriptRoot 'start-stickers-web.ps1') @pageArgs
    $page = Get-Content -Encoding UTF8 -Raw -LiteralPath $record | ConvertFrom-Json
    $timer.Restart()
    while ($timer.Elapsed.TotalSeconds -lt $ReadyTimeoutSeconds) {
        $image = Get-LaunchedImage $page
        if ($image.ExecutablePath -eq $page.exe -and (Get-NetTCPConnection -State Listen -LocalPort $page.port -OwningProcess $image.ProcessId -ErrorAction SilentlyContinue)) {
            $reply = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$($page.port)/" -TimeoutSec $ReadyTimeoutSeconds
            if ($reply.StatusCode -eq 200) {
                Confirm-LaunchPid $page $image $record
                return
            }
        }
        Start-Sleep -Milliseconds 200
    }
    throw 'sticker page readiness timeout'
}

function Write-Durable([string]$path, [byte[]]$bytes) {
    $temp = "$path.$([Guid]::NewGuid())"
    $stream = [IO.FileStream]::new($temp, 'CreateNew', 'Write', 'None', 4096, 'WriteThrough')
    try { $stream.Write($bytes, 0, $bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    if ([IO.File]::Exists($path)) {
        [IO.File]::Replace($temp, $path, "$temp.previous")
        [IO.File]::Delete("$temp.previous")
    } else { [IO.File]::Move($temp, $path) }
}

function Read-Json($path) { Get-Content -Raw -Encoding UTF8 -LiteralPath $path | ConvertFrom-Json }

function File-Hash($path) {
    $value = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash
    if (-not $value) { throw 'missing SHA-256' }
    $value.ToLowerInvariant()
}

function Assert-Hash($path, $expected) {
    if (-not $expected -or (File-Hash $path) -ne $expected) { throw "SHA-256 mismatch: $path" }
}

function Assert-Images($release) {
    Assert-Hash $release.exe $release.exe_sha256
    if ($release.PSObject.Properties.Name -contains 'stickers_web_exe') {
        Assert-Hash $release.stickers_web_exe $release.stickers_web_sha256
    }
}

function Assert-StartAllowed($rt) {
    $file = Join-Path $rt 'data\deploy-transaction.json'
    if ([IO.File]::Exists($file)) {
        $active = Read-Json $file
        if (-not $active.id -or $active.id -cne $env:AGLI_DEPLOY_TRANSACTION) {
            throw "deployment in progress; use deploy.ps1 -Rollback $($active.checkpoint)"
        }
    }
}

function Set-Phase($phase) {
    $txn.phase = $phase
    $bytes = [Text.Encoding]::UTF8.GetBytes(($txn | ConvertTo-Json))
    $creating = -not [IO.File]::Exists($marker)
    Write-Durable $marker $bytes
    if ($creating) {
        # Prove File.Replace works in the pointer directory before stopping writers, also on manual rollback.
        try { Write-Durable $marker $bytes } catch { [IO.File]::Delete($marker); throw }
    }
}

function Expected-Database($rt) {
    if (Get-ChildItem Env: | Where-Object Name -like 'MONGO_*') { throw 'remove process MONGO_* overrides before deployment' }
    $values = @(foreach ($line in [IO.File]::ReadAllLines((Join-Path $rt '.env'))) {
        if ($line -match '^\s*(?:export\s+)?MONGO_DATABASE\s*=\s*(?:"([^"$]+)"|''([^'']+)''|([^\s#$''"]+))\s*(?:#.*)?$') {
            "$($Matches[1])$($Matches[2])$($Matches[3])"
        } elseif ($line -match '^\s*(?:export\s+)?MONGO_DATABASE\s*=') { throw 'invalid runtime MONGO_DATABASE' }
    })
    if ($values.Count -ne 1 -or -not $values[0]) { throw 'expected one runtime MONGO_DATABASE' }
    $values[0]
}

function Invoke-Maintenance([string]$phase, [string[]]$Arguments, [int[]]$allowed = @(0)) {
    $log = [IO.File]::AppendText((Join-Path $checkpoint 'maintenance.log'))
    try {
        $ErrorActionPreference = 'Continue'
        & $maintenance migrate-bson @Arguments 2>&1 | ForEach-Object { $log.WriteLine($_.ToString()) }
        $code = $LASTEXITCODE
    } finally { $log.Dispose() }
    Write-Host "$phase $code"
    if ($allowed -notcontains $code) { throw "$phase failed ($code)" }
    $code
}

function Confirm-Services {
    $release = Read-Json $pointer
    $bot = Read-Json (Join-Path $rt 'data\logs\current.json')
    $pageRecord = Join-Path $rt 'data\logs\stickers-web.json'
    $page = Read-Json $pageRecord
    # A Windows launcher can replace its initial child after the first HTTP response.
    $child = Get-LaunchedImage $page
    if (-not $child) { throw 'final service verification failed' }
    $pageExe = if ($release.PSObject.Properties.Name -contains 'stickers_web_exe') { $release.stickers_web_exe } else { $release.exe }
    if ($page.pid -ne $child.ProcessId) {
        if ($child.ExecutablePath -ne $pageExe -or
            -not (Get-NetTCPConnection -State Listen -LocalPort $page.port -OwningProcess $child.ProcessId -ErrorAction SilentlyContinue)) {
            throw 'final service verification failed'
        }
        $reply = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$($page.port)/" -TimeoutSec $ReadyTimeoutSeconds
        if ($reply.StatusCode -ne 200) { throw 'final service verification failed' }
        Confirm-LaunchPid $page $child $pageRecord
    }
    $botImage = Get-CimInstance Win32_Process -Filter "ProcessId=$($bot.pid)"
    $pageImage = Get-CimInstance Win32_Process -Filter "ProcessId=$($page.pid)"
    if (-not $botImage -or -not $pageImage -or $bot.pid -eq $page.pid -or
        $botImage.ExecutablePath -ne $release.exe -or $pageImage.ExecutablePath -ne $pageExe -or
        -not (Get-NetTCPConnection -State Listen -LocalPort $page.port -OwningProcess $page.pid -ErrorAction SilentlyContinue)) {
        throw 'final service verification failed'
    }
}

function Restore-Checkpoint([switch]$Manual) {
    $previous = Join-Path $checkpoint 'previous.json'
    if ($txn.had_previous -isnot [bool]) { throw 'missing had_previous in checkpoint' }
    Assert-Hash (Join-Path $checkpoint 'maintenance.exe') $txn.maintenance_sha256
    if ($txn.had_previous) {
        Assert-Hash $previous $txn.previous_sha256
        Assert-Images (Read-Json $previous)
    }
    $complete = [IO.File]::Exists((Join-Path $checkpoint 'complete'))
    if (-not $complete -and $txn.phase -notin 'prepared','backup','restarting-old') { throw 'incomplete checkpoint' }
    if ($complete) { Set-Phase 'restoring' } else { Set-Phase 'restarting-old' }
    Stop-ReleaseWriters
    if ($complete) {
        if ($Manual) { Write-Warning $rollbackWarning }
        $null = Invoke-Maintenance 'restore' @('--restore',(Join-Path $checkpoint 'database'))
    }
    if ($txn.had_previous) {
        if (-not [IO.File]::Exists($pointer) -or (File-Hash $pointer) -ne $txn.previous_sha256) { Set-ReleasePointer $previous }
        Start-PageReady
        Start-BotReady
        Confirm-Services
    } else { [IO.File]::Delete($pointer) }
    [IO.File]::Delete($marker)
}
