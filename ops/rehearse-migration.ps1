# Run with source writers quiescent and a fresh, private destination outside the runtime.
param(
    [Parameter(Mandatory)][string]$Runtime,
    [Parameter(Mandatory)][string]$SourceDatabase,
    [Parameter(Mandatory)][string]$Destination,
    [Parameter(Mandatory)][string]$Exe
)
$ErrorActionPreference = 'Stop'
if (Get-ChildItem Env: | Where-Object Name -like 'MONGO_*') { throw 'remove process MONGO_* overrides before rehearsal' }
$exePath = (Resolve-Path -LiteralPath $Exe).Path
# Probe the binary before it can see a runtime configuration or inherited Mongo settings.
$empty = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid()))).FullName
try {
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exePath
    $info.Arguments = 'migrate-bson --help'
    $info.WorkingDirectory = $empty
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($key in @($info.EnvironmentVariables.Keys)) {
        if ($key -like 'MONGO_*' -or $key -like 'AGLI_*') { $info.EnvironmentVariables.Remove($key) }
    }
    $info.EnvironmentVariables['AGLI_ROOT'] = $empty
    $probe = [Diagnostics.Process]::Start($info)
    try {
        $errors = $probe.StandardError.ReadToEndAsync()
        $output = $probe.StandardOutput.ReadToEndAsync()
        $probeTimeoutMs = 10000
        $timer = [Diagnostics.Stopwatch]::StartNew()
        if (-not $probe.WaitForExit($probeTimeoutMs)) {
            $probe.Kill()
            $probe.WaitForExit()
            throw 'rehearsal capability probe timed out'
        }
        $remaining = [int][Math]::Max(0, $probeTimeoutMs - $timer.ElapsedMilliseconds)
        if (-not [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($output,$errors),$remaining)) {
            throw 'rehearsal capability probe timed out'
        }
        $help = $output.GetAwaiter().GetResult()
        if ($probe.ExitCode -ne 0 -or -not ($help.Contains('--preflight') -and $help.Contains('--copy-to-empty') -and $help.Contains('rehearse-startup'))) {
            throw 'unsupported rehearsal executable'
        }
    } finally { $probe.Dispose() }
} finally { [IO.Directory]::Delete($empty) }
$rt = (Resolve-Path -LiteralPath $Runtime).Path
$copy = [IO.Path]::GetFullPath($Destination)
if ((Test-Path -LiteralPath $copy) -or $copy.StartsWith($rt.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'destination must be new and outside the source runtime' }
$db = 'rehearsal_' + [Guid]::NewGuid().ToString('N')
if ($db -eq $SourceDatabase) { throw 'copy database collision' }
$prior = @{}
foreach ($key in 'AGLI_ROOT','AGLI_SOURCE','AGLI_LOG_FILE','MONGO_DATABASE','AGLI_EXPECT_DATABASE','RUST_LOG') {
    $prior[$key] = [Environment]::GetEnvironmentVariable($key)
}
function Run-Private([string[]]$Arguments, [int[]]$Allowed = @(0)) {
    $ErrorActionPreference = 'Continue'
    $lines = & $exePath @Arguments 2>$null
    $code = $LASTEXITCODE
    if ($Allowed -notcontains $code) { throw "operation failed ($code)" }
    foreach ($line in $lines) {
        if ($line -match '^(\S+) (\d+) ([0-9a-f]{64})$') {
            Write-Output "$($Matches[1]) $($Matches[2]) $($Matches[3])"
        }
    }
    if ($Arguments[0] -eq 'rehearse-startup' -and -not ($lines -match 'AGLI is up')) { throw 'readiness check failed' }
}
New-Item -ItemType Directory -Path $copy | Out-Null
Push-Location -LiteralPath $copy
try {
    $env:AGLI_ROOT = $rt
    $env:AGLI_EXPECT_DATABASE = $SourceDatabase
    $env:MONGO_DATABASE = $null
    $env:AGLI_LOG_FILE = $null
    $env:RUST_LOG = 'info'
    Run-Private @('migrate-bson','--check-rehearsal-layout')
    $snap = Join-Path $copy 'database'
    Run-Private @('migrate-bson','--backup',$snap)
    foreach ($folder in 'config','mind','work') {
        Copy-Item -Recurse -LiteralPath (Join-Path $rt $folder) -Destination (Join-Path $copy $folder)
    }
    $data = New-Item -ItemType Directory -Path (Join-Path $copy 'data')
    $state = Join-Path $rt 'data\state'
    if (Test-Path -LiteralPath $state) { Copy-Item -Recurse -LiteralPath $state -Destination $data.FullName }
    # Preserve configured provider credentials; persist the clone DB even for later manual checks.
    $envFile = Join-Path $copy '.env'
    $oldEnv = [IO.File]::ReadAllText((Join-Path $rt '.env'))
    $oldEnv = [regex]::Replace($oldEnv, '(?m)^[ \t]*(?:export[ \t]+)?(?:MONGO_DATABASE|TELEGRAM_BOT_TOKEN|ONEBOT_URL|ONEBOT_TOKEN)[ \t]*=.*$', '')
    [IO.File]::WriteAllText($envFile, "MONGO_DATABASE=$db" + [Environment]::NewLine + $oldEnv)
    [IO.File]::WriteAllText((Join-Path $copy 'config\channels.yaml'), "telegram: { poll_timeout_s: 30 }`nqq: { enabled: false, url_env: ONEBOT_URL, token_env: ONEBOT_TOKEN }")
    $env:AGLI_ROOT = $copy
    $env:AGLI_SOURCE = $copy
    $env:AGLI_EXPECT_DATABASE = $db
    $env:MONGO_DATABASE = $db
    Run-Private @('migrate-bson','--copy-to-empty',$snap)
    Run-Private @('migrate-bson','--preflight') @(0,3)
    Run-Private @('migrate-bson','--apply')
    Run-Private @('migrate-bson','--preflight')
    Run-Private @('rehearse-startup')
    Write-Output $db
} catch { throw "rehearsal failed (exit $LASTEXITCODE)" } finally {
    Pop-Location
    foreach ($key in $prior.Keys) { [Environment]::SetEnvironmentVariable($key,$prior[$key]) }
}
