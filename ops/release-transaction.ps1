# Dot-sourced by deploy.ps1. All paths are scoped to its resolved runtime.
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
    $temp = "$pointer.$([Guid]::NewGuid())"
    [IO.File]::Copy($sourceFile, $temp)
    if (Test-Path -LiteralPath $pointer) {
        [IO.File]::Replace($temp, $pointer, "$temp.previous")
        [IO.File]::Delete("$temp.previous")
    } else { [IO.File]::Move($temp, $pointer) }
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

function Start-ReleaseWriters {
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
    $pageArgs = @{ Runtime = $rt }
    $record = Join-Path $rt 'data\logs\stickers-web.json'
    if (Test-Path -LiteralPath $record) { $pageArgs.Port = (Get-Content -Encoding UTF8 $record -Raw | ConvertFrom-Json).port }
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

function Invoke-Maintenance {
    & $maintenance migrate-bson @args
    if ($LASTEXITCODE -ne 0) { throw "database operation failed ($LASTEXITCODE)" }
}

function Restore-Checkpoint {
    $previous = Join-Path $checkpoint 'previous.json'
    Stop-ReleaseWriters
    Invoke-Maintenance --restore (Join-Path $checkpoint 'database')
    if (Test-Path -LiteralPath $previous) {
        if (-not (Test-Path -LiteralPath $pointer) -or (Get-FileHash $pointer).Hash -ne (Get-FileHash $previous).Hash) {
            Set-ReleasePointer $previous
        }
        Start-ReleaseWriters
    } else {
        [IO.File]::Delete($pointer)
    }
}
