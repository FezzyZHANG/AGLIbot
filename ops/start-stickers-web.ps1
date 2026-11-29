# Start the sticker page from the exe named by <runtime>\data\release.json. See docs/DEPLOY.md.
# -Restart first stops the instance recorded in data\logs\stickers-web.json.
param(
    [Parameter(Mandatory)][string]$Runtime,
    [int]$Port = 8790,
    [switch]$Restart
)
$ErrorActionPreference = 'Stop'
$rt = (Resolve-Path -LiteralPath $Runtime).Path
$current = Join-Path $rt 'data\logs\stickers-web.json'

$running = $null
if (Test-Path -LiteralPath $current) {
    $old = Get-Content -Encoding UTF8 -Raw -LiteralPath $current | ConvertFrom-Json
    $running = Get-CimInstance Win32_Process -Filter "ProcessId=$($old.pid)" | Where-Object {
        # Also recognize the recorded instance from before the executable split.
        $old.exe -and $_.ExecutablePath -eq $old.exe -and (
            $_.Name -eq 'stickers-web.exe' -or
            ($_.Name -eq 'aglibot.exe' -and $_.CommandLine -match '\s+stickers-web(?:\s|$)'))
    }
    if ($running -and -not $Restart) {
        "already running pid=$($old.pid) on http://127.0.0.1:$($old.port)"
        return
    }
}

$releasePath = Join-Path $rt 'data\release.json'
$release = Get-Content -Encoding UTF8 -Raw -LiteralPath $releasePath | ConvertFrom-Json
$pageExe = $release.stickers_web_exe
$pageArgs = ''
$expectedHash = $release.stickers_web_sha256
if (-not ($release.PSObject.Properties.Name -contains 'stickers_web_exe')) {
    $pageExe = $release.exe
    $expectedHash = $release.exe_sha256
    $pageArgs = ' stickers-web'
}
if (-not $pageExe -or -not (Test-Path -LiteralPath $pageExe -PathType Leaf)) { throw 'missing sticker executable' }
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $pageExe).Hash -ne $expectedHash) { throw 'sticker executable hash mismatch' }
$pageName = [IO.Path]::GetFileName($pageExe)
New-Item -ItemType Directory -Force -Path (Join-Path $rt 'data\logs') | Out-Null
if ($running) {
    $process = Get-Process -Id $running.ProcessId -ErrorAction SilentlyContinue
    if ($process -and $process.Path -eq $old.exe) {
        Stop-Process -InputObject $process -Confirm:$false
        if (-not $process.WaitForExit(10000)) { throw "sticker process $($old.pid) did not exit" }
    }
}

$out = Join-Path $rt 'data\logs\stickers-web.out.log'
$err = Join-Path $rt 'data\logs\stickers-web.err.log'
# WMI starts it outside the caller's process tree, so it survives the shell that ran this.
# Hidden: its output goes to the logs, and closing an empty console window would kill the page.
$line = "cmd.exe /d /s /c `"set `"AGLI_ROOT=$rt`"&& `"$pageExe`"$pageArgs --port $Port 1>`"$out`" 2>`"$err`"`""
$hidden = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ ShowWindow = [uint16]0 }
$r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $line; CurrentDirectory = $rt; ProcessStartupInformation = $hidden }
if ($r.ReturnValue -ne 0) { throw "Win32_Process.Create failed: $($r.ReturnValue)" }

$page = $null
for ($i = 0; $i -lt 50 -and -not $page; $i++) {
    Start-Sleep -Milliseconds 200
    $page = Get-CimInstance Win32_Process -Filter "Name='$pageName' AND ParentProcessId=$($r.ProcessId)" |
        Where-Object { $_.ExecutablePath -eq $pageExe }
}
if (-not $page) { throw "sticker page did not start; see $err" }
$record = [ordered]@{ pid = $page.ProcessId; launcher_pid = $r.ProcessId; port = $Port; exe = $pageExe; started = (Get-Date -Format o) }
[IO.File]::WriteAllText($current, ($record | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
"stickers at http://127.0.0.1:$Port pid=$($page.ProcessId)"
