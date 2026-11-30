# Follow the live bot's log, showing what it decides and does, without the reconnect and media noise.
# Usage: ops/watch-bot.ps1 [-Runtime <root>] [-Lines 40] [-All] [-NoFollow]
# Reads <root>\data\logs\current.json to find the current log and switches files when the bot restarts.
# Read-only. The log contains chat snippets, so run it on this machine only.
param(
    [string]$Runtime = 'C:\dev\AGLIbot-runtime\xiaozhuang-20261103',
    [int]$Lines = 40,
    [switch]$All,
    [switch]$NoFollow
)
$ErrorActionPreference = 'Stop'
$record = Join-Path $Runtime 'data\logs\current.json'

# Hidden unless -All: connection retries and high-volume routine lines.
$noise = 'qq connect failed|E2003|E2002|telegram poll failed|reply batch|image described|sticker vector|websocket-server'
# Colour by what the line is about; anything else prints in the default colour.
$styles = @(
    @{ Pattern = ' ERROR ';                         Color = 'Red' },
    @{ Pattern = ' WARN ';                          Color = 'Yellow' },
    @{ Pattern = 'scheduler: decide|going to sleep|waking|chat: floor'; Color = 'Cyan' },
    @{ Pattern = 'bot::jobs|work::|开始做|started task'; Color = 'Green' },
    @{ Pattern = 'owner asked|bot::commands|review|judge'; Color = 'Magenta' },
    @{ Pattern = 'reflect|nightly|digest';           Color = 'DarkCyan' },
    @{ Pattern = 'AGLI is up|release [0-9a-f]{40}'; Color = 'White' }
)

function Show([string]$line) {
    if (-not $All -and $line -match $noise) { return }
    # Turn the UTC timestamp into local time and drop the date: 2026-11-30T04:34:47.353Z -> 12:34:47
    if ($line -match '^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)\.\d+Z\s+(.*)$') {
        $local = ([datetime]::Parse($Matches[1] + 'Z')).ToLocalTime().ToString('HH:mm:ss')
        $line = "$local $($Matches[2] -replace '\s+aglibot::', ' ')"
    }
    $color = ($styles | Where-Object { $line -match $_.Pattern } | Select-Object -First 1).Color
    if ($color) { Write-Host $line -ForegroundColor $color } else { Write-Host $line }
}

function Current-Log {
    if (-not (Test-Path -LiteralPath $record)) { return $null }
    (Get-Content -Encoding UTF8 -Raw -LiteralPath $record | ConvertFrom-Json).out
}

$path = Current-Log
if (-not $path -or -not (Test-Path -LiteralPath $path)) { throw "no bot log recorded in $record" }
Write-Host "== $path" -ForegroundColor DarkGray
# Tail the last $Lines shown lines (after filtering), not raw lines.
$tail = @(Get-Content -Encoding UTF8 -LiteralPath $path | Where-Object { $All -or $_ -notmatch $noise } | Select-Object -Last $Lines)
$tail | ForEach-Object { Show $_ }
if ($NoFollow) { return }

$stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
$stream.Seek(0, 'End') | Out-Null
$reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
try {
    while ($true) {
        $line = $reader.ReadLine()
        if ($null -ne $line) { Show $line; continue }
        Start-Sleep -Milliseconds 500
        $now = Current-Log
        if ($now -and $now -ne $path -and (Test-Path -LiteralPath $now)) {
            $reader.Dispose()
            $path = $now
            Write-Host "== bot restarted, now following $path" -ForegroundColor DarkGray
            $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
            $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
        }
    }
} finally { $reader.Dispose() }
