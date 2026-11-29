# Dot-sourced by deploy.ps1. All paths are scoped to its resolved runtime.
function Stop-ReleaseWriters {
    $prefix = $rt.TrimEnd('\') + '\'
    foreach ($record in 'data\logs\current.json','data\logs\stickers-web.json') {
        $file = Join-Path $rt $record
        if (Test-Path -LiteralPath $file) {
            $old = Get-Content -Encoding UTF8 -Raw -LiteralPath $file | ConvertFrom-Json
            $proc = Get-Process -Id $old.pid -ErrorAction SilentlyContinue
            if ($proc -and $proc.Path -eq $old.exe -and -not $proc.Path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'recorded writer outside release root; stop it explicitly'
            }
        }
    }
    $writers = @(Get-CimInstance Win32_Process -Filter "Name='aglibot.exe' OR Name='stickers-web.exe'" | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
    })
    foreach ($writer in $writers) {
        $process = Get-Process -Id $writer.ProcessId -ErrorAction SilentlyContinue
        if ($process -and $process.Path -eq $writer.ExecutablePath) {
            Stop-Process -InputObject $process -Confirm:$false
            if (-not $process.WaitForExit(30000)) { throw 'release writer did not stop' }
            $parent = Get-CimInstance Win32_Process -Filter "Name='cmd.exe' AND ProcessId=$($writer.ParentProcessId)"
            if ($parent -and $parent.CommandLine.Contains("AGLI_ROOT=$rt") -and $parent.CommandLine.Contains(' & pause')) {
                Stop-Process -Id $parent.ProcessId -Confirm:$false -ErrorAction SilentlyContinue
            }
        }
    }
    if (Get-CimInstance Win32_Process -Filter "Name='aglibot.exe' OR Name='stickers-web.exe'" | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
    }) { throw 'release writers still running' }
}

function Set-ReleasePointer([string]$sourceFile) {
    $temp = "$pointer.$([Guid]::NewGuid())"
    [IO.File]::Copy($sourceFile, $temp)
    if (Test-Path -LiteralPath $pointer) {
        [IO.File]::Replace($temp, $pointer, "$temp.previous")
        [IO.File]::Delete("$temp.previous")
    } else { [IO.File]::Move($temp, $pointer) }
}

function Start-ReleaseWriters {
    & (Join-Path $PSScriptRoot 'start-bot.ps1') -Runtime $rt
    $bot = Get-Content -Encoding UTF8 -LiteralPath (Join-Path $rt 'data\logs\current.json') -Raw | ConvertFrom-Json
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $p = Get-Process -Id $bot.pid -ErrorAction SilentlyContinue
        if (-not $p -or $p.Path -ne $bot.exe) { throw 'bot exited before readiness' }
        if ((Test-Path -LiteralPath $bot.out) -and (Select-String -LiteralPath $bot.out -Pattern 'AGLI is up' -SimpleMatch -Quiet)) { break }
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
        $p = Get-Process -Id $page.pid -ErrorAction SilentlyContinue
        if (-not $p -or $p.Path -ne $page.exe) { throw 'sticker page exited before readiness' }
        if (Get-NetTCPConnection -State Listen -LocalPort $page.port -OwningProcess $page.pid -ErrorAction SilentlyContinue) {
            $reply = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$($page.port)/" -TimeoutSec $ReadyTimeoutSeconds
            if ($reply.StatusCode -eq 200) { return }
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
