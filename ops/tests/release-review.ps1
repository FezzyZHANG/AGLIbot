# Windows PowerShell 5.1. Synthetic build, maintenance and process fixtures; no DB or WMI writes.
param([string]$Case, [string]$Suite, [string]$Version, [string]$Root)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
function Put($path, $value) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllText($path, $value)
}
function ReadJson($file) { [IO.File]::ReadAllText($file) | ConvertFrom-Json }
if (-not $Case) {
    $Suite = [IO.Directory]::CreateDirectory((Join-Path $repo ("target\rr-" + [guid]::NewGuid().ToString("N").Substring(0,8)))).FullName
    $source = @'
using System;
using System.IO;
class Fixture {
 static int Main(string[] args) {
    string root = Environment.GetEnvironmentVariable("AGLI_ROOT");
    string mode = args[1];
    File.AppendAllText(Environment.GetEnvironmentVariable("PROBE_TRACE"), mode+" "+Environment.GetEnvironmentVariable("AGLI_EXPECT_DATABASE")+" "+root+Environment.NewLine);
    if(mode=="--help") {
        if(Environment.GetEnvironmentVariable("PROBE_CASE")=="wrong-exe") return 1;
        if(Environment.GetEnvironmentVariable("PROBE_CASE")=="slow-help") {
            File.WriteAllText(Environment.GetEnvironmentVariable("PROBE_TRACE")+".pid",System.Diagnostics.Process.GetCurrentProcess().Id.ToString());
            System.Threading.Thread.Sleep(14000);
        }
        Console.WriteLine("--preflight --copy-to-empty rehearse-startup"); return 0;
    }
    if(mode=="--check-rehearsal-layout") return 1;
    string c=Environment.GetEnvironmentVariable("PROBE_CASE");
    if(mode=="--preflight" && c=="double-failure") return 3;
    if(mode=="--apply" && c=="double-failure") return 8;
    if(mode=="--restore" && c=="double-failure") return 9;
    if(mode=="--preflight" && c=="stderr") {Console.Error.WriteLine("fixture-private-error"); return 7;}
    return 0;
 }
}
'@
    Add-Type -TypeDefinition $source -OutputAssembly (Join-Path $Suite 'fixture.exe') -OutputType ConsoleApplication
    $scripts = 'deploy.ps1','release-transaction.ps1','start-bot.ps1','start-stickers-web.ps1','rehearse-migration.ps1'
    foreach ($v in 'before','reviewed','after') {
        $dir = Join-Path $Suite "$v\ops"
        [void][IO.Directory]::CreateDirectory($dir)
        foreach ($name in $scripts) {
            $dst = Join-Path $dir $name
            if ($v -ne 'after') {
                $baseline = if ($v -eq 'before') {'26acd5a'} else {'9edac8d'}
                $lines = & git -C $repo show "$($baseline):ops/$name"
                if ($LASTEXITCODE) { throw 'missing baseline' }
                Put $dst ($lines -join [Environment]::NewLine)
            } else { [IO.File]::Copy((Join-Path $repo "ops\$name"), $dst) }
        }
    }
    $cases = 'marker','start-bot','start-page','page-fails','final-fails','final-port','final-image','final-replaced','interrupted-backup','old-hash','previous-lost','ambient','pin','bare-native','custom-layout','other-bot','stderr','brackets','double-failure','wrong-exe','success'
    $lastRound = 'receipt-write','exit-during-http','replace-denied','rehearsal-env','slow-help','checkout-tool'
    $failures = @()
    foreach ($scenario in ($cases + $lastRound)) {
        $passed = $true
        $prior = if ($scenario -in $lastRound) {'reviewed'} else {'before'}
        foreach ($v in $prior,'after') {
            $folder = if ($scenario -eq 'brackets') { "root [$v]" } else { "root $v" }
            $rt = Join-Path $Suite "$scenario\$folder"
            $out = Join-Path $Suite "$scenario-$v.log"
            # Each version gets a separate process so native stderr and caller env are observable.
            $err = Join-Path $Suite "$scenario-$v.err"
            $argList = @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"' + $PSCommandPath + '"'),'-Case',$scenario,'-Suite',('"' + $Suite + '"'),'-Version',$v,'-Root',('"' + $rt + '"'))
            $p = Start-Process powershell.exe -ArgumentList $argList -PassThru -Wait -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err
            if ($p.ExitCode) { $failures += "$scenario $v"; $passed = $false; continue }
            if ($scenario -eq 'stderr') {
                $console = [IO.File]::ReadAllText($out) + [IO.File]::ReadAllText($err)
                if ($console.Contains('fixture-private-error') -ne ($v -eq 'before')) { throw "stderr exposure mismatch: $v" }
            }
        }
        if ($passed) { "PASS $scenario ($prior / working tree)" }
    }
    if ($failures) { throw "probe failures: $failures; see $Suite" }
    return
}

$ops = Join-Path $Suite "$Version\ops"
# Per-case copies allow substituting launcher receipts while the deployment script stays intact.
$local = Join-Path $Root 'ops'
[void][IO.Directory]::CreateDirectory($local)
foreach ($f in [IO.Directory]::GetFiles($ops)) { [IO.File]::Copy($f,(Join-Path $local ([IO.Path]::GetFileName($f)))) }
$data = Join-Path $Root 'data'
$env:TEMP = [IO.Directory]::CreateDirectory((Join-Path $Root 'temp')).FullName
$env:PROBE_TRACE = Join-Path $Root 'trace'
$env:PROBE_CASE = $Case
foreach ($key in @(Get-ChildItem Env: | Where-Object Name -like 'MONGO_*')) { [Environment]::SetEnvironmentVariable($key.Name,$null) }
$env:AGLI_DEPLOY_TRANSACTION = $null
$env:AGLI_EXPECT_DATABASE = $null
$env:AGLI_ROOT = $null
$exe = Join-Path $Suite 'fixture.exe'
$src = Join-Path $Root 'source'
Put (Join-Path $Root 'runtime.json') (@{source=$src}|ConvertTo-Json)
Put (Join-Path $Root '.env') 'MONGO_DATABASE=fixture'
Put (Join-Path $Root 'config\runtime.yaml') 'data_dir: alternate'
Put $env:PROBE_TRACE ''
if ($Case -eq 'rehearsal-env') { $env:MONGO_URL = 'fixture-invalid-url' }
$old = Join-Path $Root 'old\aglibot.exe'
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($old))
[IO.File]::Copy($exe,$old)
$hash = (Get-FileHash -LiteralPath $old).Hash
$oldHash = if ($Case -eq 'old-hash') { '' } else { $hash }
$pointerPath = Join-Path $data 'release.json'
Put $pointerPath (@{commit='old';exe=$old;exe_sha256=$oldHash}|ConvertTo-Json)
$markerPath = Join-Path $data 'deploy-transaction.json'
if ($Case -in 'marker','start-bot','start-page') {
    Put $markerPath (@{id='interrupted';checkpoint='fixture-checkpoint'}|ConvertTo-Json)
}
if ($Case -eq 'ambient') { $env:MONGO_FIXTURE = 'unexpected' }

# Exercise an actual failed File.Replace by denying delete sharing for the first marker replacement.
if ($Case -eq 'replace-denied') {
    $helper = Join-Path $local 'release-transaction.ps1'
    $replace = '[IO.File]::Replace($temp, $path, "$temp.previous")'
    $body = [IO.File]::ReadAllText($helper)
    if (-not $body.Contains($replace)) { throw 'missing replacement call' }
    $injected = @'
if ($path -eq $markerPath -and -not $env:PROBE_DENIED) {
    $env:PROBE_DENIED = '1'
    $handle = [IO.File]::Open($path,'Open','Read','ReadWrite')
    try { REPLACE_CALL } finally { $handle.Dispose() }
} else { REPLACE_CALL }
'@
    Put $helper ($body.Replace($replace,$injected.Replace('REPLACE_CALL',$replace)))
}
function Final-Probe {
    [IO.File]::Exists($markerPath) -and (ReadJson $markerPath).phase -in 'launching','bot-ready' -and
        [IO.File]::ReadAllText($env:PROBE_TRACE).Contains('bot target')
}
function git {
    $argv = @($args | ForEach-Object { $_ })
    $global:LASTEXITCODE = 0
    if ($argv -contains 'rev-parse') { 'target' }
    if ($argv -contains 'add') {
        $tree = $argv[-2]
        $protocol = if ($Case -eq 'bare-native') { 'old' } else { '"--preflight"' }
        Put (Join-Path $tree 'src\store\migrate.rs') $protocol
    }
}
function cargo {
    $argv = @($args | ForEach-Object { $_ })
    $global:LASTEXITCODE = 0
    if ($argv -contains 'metadata') {
        '{"packages":[{"targets":[{"name":"aglibot","kind":["bin"]},{"name":"stickers-web","kind":["bin"]}]}]}'
    } else {
        $targetDir = $argv[[Array]::IndexOf($argv,'--target-dir') + 1]
        foreach ($bin in 'release\aglibot.exe','release\stickers-web.exe','debug\aglibot.exe') {
            $dest = Join-Path $targetDir $bin
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy($exe,$dest,$true)
            if ($Case -eq 'checkout-tool' -and $argv -contains '--manifest-path') {
                $f = [IO.File]::OpenWrite($dest)
                try { $f.Position=$f.Length; $f.WriteByte(0) } finally { $f.Dispose() }
            }
        }
    }
}
function Get-CimInstance {
    param($ClassName,$Filter)
    if ($Case -eq 'replace-denied' -and $Filter -eq "Name='cmd.exe'") {
        [IO.File]::AppendAllText($env:PROBE_TRACE,"stop writers" + [Environment]::NewLine)
    }
    if ($Case -eq 'exit-during-http' -and $env:PROBE_BOT_EXITED -and $Filter -eq 'ProcessId=31') { return }
    if ($Filter -eq "Name='aglibot.exe'" -and $Case -eq 'other-bot') {
        return [pscustomobject]@{ExecutablePath=(Join-Path $Suite 'unrelated\aglibot.exe');CommandLine='bot'}
    }
    if ($Filter -match '^(ParentProcessId|ProcessId)=(\d+)$') {
        $n = [int]$Matches[2]
        if ($n -notin 31,32,41,42,52) { return }
        if ($Case -eq 'final-fails' -and $Filter -eq 'ProcessId=32') { return }
        $release = ReadJson $pointerPath
        $page = $n -in 32,42,52
        if ($Case -in 'final-replaced','exit-during-http' -and (Final-Probe)) {
            if ($n -eq 32) { return }
            if ($n -in 42,52) { return [pscustomobject]@{ExecutablePath=$release.stickers_web_exe;ProcessId=52} }
        }
        if ($Case -eq 'final-image' -and $Filter -eq 'ProcessId=31') { return [pscustomobject]@{ExecutablePath='wrong.exe';ProcessId=31} }
        $path = if ($page -and $release.stickers_web_exe) { $release.stickers_web_exe } else { $release.exe }
        return [pscustomobject]@{ExecutablePath=$path;ProcessId=$(if ($page){32}else{31})}
    }
}
function Invoke-CimMethod { throw 'fixture launcher reached' }
function New-CimInstance { @{} }
function Get-NetTCPConnection {
    if ($Case -eq 'final-port' -and (Final-Probe)) { return }
    $true
}
function Invoke-WebRequest {
    if ($Case -in 'final-replaced','exit-during-http' -and (Final-Probe)) {
        if ($Case -eq 'exit-during-http') { $env:PROBE_BOT_EXITED = '1' }
        [IO.File]::AppendAllText($env:PROBE_TRACE,"replacement HTTP" + [Environment]::NewLine)
    }
    @{StatusCode=200}
}

if ($Case -notin 'start-bot','start-page','other-bot') {
    $stub = @'
param([string]$Runtime,[int]$Port)
$release = ReadJson (Join-Path $Runtime 'data\release.json')
$page = $PSCommandPath.EndsWith('start-stickers-web.ps1')
$role = if ($page) {'page'} else {'bot'}
[IO.File]::AppendAllText($env:PROBE_TRACE,"$role $($release.commit)" + [Environment]::NewLine)
if ($page -and $release.commit -eq 'target' -and $env:PROBE_CASE -eq 'page-fails') { throw 'fixture page failure' }
$log = Join-Path $Runtime 'ready.log'
Put $log 'AGLI is up'
$path = if ($page -and $release.stickers_web_exe) {$release.stickers_web_exe} else {$release.exe}
$rec = @{pid=$(if($page){32}else{31}); launcher_pid=$(if($page){42}else{41});exe=$path;out=$log;port=8888}
$name = if ($page) {'stickers-web.json'} else {'current.json'}
$file = Join-Path $Runtime "data\logs\$name"
if ($page -and $release.commit -eq 'target' -and $env:PROBE_CASE -eq 'receipt-write') {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    $handle = [IO.File]::Open($file,'OpenOrCreate','Write','None')
    try { Put $file ($rec | ConvertTo-Json) } finally { $handle.Dispose() }
} else { Put $file ($rec | ConvertTo-Json) }
'@
    foreach ($f in 'start-bot.ps1','start-stickers-web.ps1') { Put (Join-Path $local $f) $stub }
}
$errorText = ''
try {
    if ($Case -in 'custom-layout','wrong-exe','rehearsal-env','slow-help') {
        & (Join-Path $local 'rehearse-migration.ps1') -Runtime $Root -Destination "$Root-copy" -SourceDatabase fixture -Exe $exe
    } elseif ($Case -in 'start-bot','start-page','other-bot') {
        $entry = if ($Case -eq 'start-page') {'start-stickers-web.ps1'} else {'start-bot.ps1'}
        & (Join-Path $local $entry) -Runtime $Root
    } else {
        & (Join-Path $local 'deploy.ps1') -Runtime $Root -Commit target
        if ($Case -eq 'interrupted-backup') {
            $cp = [IO.Directory]::GetDirectories((Join-Path $data 'deploy-backups'))[0]
            [IO.File]::Copy((Join-Path $cp 'previous.json'),$pointerPath,$true)
            [IO.File]::Delete((Join-Path $cp 'complete'))
            if ($Version -eq 'after') {
                $meta = ReadJson (Join-Path $cp 'checkpoint.json')
                if (-not $meta.had_previous -or -not $meta.previous_sha256 -or -not $meta.candidate_sha256) { throw 'missing material evidence' }
                $meta.phase = 'backup'
                Put $markerPath ($meta|ConvertTo-Json)
            }
            & (Join-Path $local 'deploy.ps1') -Runtime $Root -Rollback $cp
        }
        if ($Case -eq 'previous-lost') {
            $cp = [IO.Directory]::GetDirectories((Join-Path $data 'deploy-backups'))[0]
            [IO.File]::Delete((Join-Path $cp 'previous.json'))
            & (Join-Path $local 'deploy.ps1') -Runtime $Root -Rollback $cp
        }
    }
} catch { $errorText = $_.Exception.Message }
$trace = [IO.File]::ReadAllText($env:PROBE_TRACE)
$fixed = $Version -eq 'after'
$ok = switch ($Case) {
    'marker' { if ($fixed) {$errorText -like '*unfinished deployment*' -and -not $trace} else {$trace -match 'bot target'} }
    {$_ -in 'start-bot','start-page'} { if($fixed){$errorText -like '*-Rollback*'}else{$errorText -eq 'fixture launcher reached'} }
    'other-bot' { if($fixed){$errorText -eq 'fixture launcher reached'}else{$errorText -like '*already running*'} }
    'page-fails' { $errorText -like '*page failure*' -and ($trace.Contains('bot target') -ne $fixed) -and ($trace.Contains('bot old') -ne $fixed) }
    'receipt-write' {
        if ($fixed) { $errorText -like '*-Rollback*discards database writes*' -and (ReadJson $markerPath).phase -eq 'launching' -and
            (ReadJson $pointerPath).commit -eq 'target' -and -not $trace.Contains('--restore') -and -not $trace.Contains('bot old') }
        else { $trace.Contains('--restore') -and (ReadJson $pointerPath).commit -eq 'old' -and $trace.Contains('bot old') }
    }
    'exit-during-http' { $trace.Contains('replacement HTTP') -and $(if ($fixed) { $errorText -like '*-Rollback*discards database writes*' -and [IO.File]::Exists($markerPath) -and -not $trace.Contains('--restore') } else { -not $errorText }) }
    'replace-denied' { $env:PROBE_DENIED -and $errorText -and ($trace.Contains('stop writers') -ne $fixed) -and (ReadJson $pointerPath).commit -eq 'old' }
    'rehearsal-env' { if ($fixed) { $errorText -like '*MONGO_*' -and -not $trace -and -not [IO.Directory]::Exists("$Root-copy") } else { [IO.Directory]::Exists("$Root-copy") -and $trace.Contains('--check-rehearsal-layout') } }
    'slow-help' {
        $probePid = [int][IO.File]::ReadAllText("$env:PROBE_TRACE.pid")
        -not (Get-Process -Id $probePid -ErrorAction SilentlyContinue) -and $(if ($fixed) { $errorText -like '*timed out*' -and -not [IO.Directory]::Exists("$Root-copy") } else { $trace.Contains('--check-rehearsal-layout') })
    }
    'checkout-tool' {
        $cp = [IO.Directory]::GetDirectories((Join-Path $data 'deploy-backups'))[0]
        $tool = (Get-FileHash -LiteralPath (Join-Path $cp 'maintenance.exe')).Hash
        $targetHash = (Get-FileHash -LiteralPath (ReadJson $pointerPath).exe).Hash
        -not $errorText -and (($targetHash -ne $tool) -eq $fixed)
    }
    'interrupted-backup' { if ($fixed) {-not $errorText -and -not [IO.File]::Exists($markerPath) -and $trace.Contains('bot old') -and -not $trace.Contains('--restore')} else {$errorText -like '*incomplete checkpoint*'} }
    {$_ -in 'final-fails','final-port','final-image'} { if($fixed){$errorText -like '*-Rollback*' -and [IO.File]::Exists($markerPath) -and -not $trace.Contains('--restore')}else{-not $errorText} }
    'final-replaced' { -not $errorText -and ($trace.Contains('replacement HTTP') -eq $fixed) -and (((ReadJson (Join-Path $data 'logs\stickers-web.json')).pid -eq 52) -eq $fixed) }
    'old-hash' { if($fixed){$errorText -like '*SHA-256 mismatch*' -and -not $trace}else{$trace.Contains('bot target')} }
    'previous-lost' { [IO.File]::Exists($pointerPath) -eq $fixed -and ([bool]$errorText -eq $fixed) }
    'ambient' { if($fixed){$errorText -like '*MONGO_*' -and -not $trace}else{$trace.Contains('--apply') -or $trace.Contains('bot target')} }
    'pin' { (-not $errorText) -and ($trace.Contains('--preflight fixture ') -eq $fixed) }
    'bare-native' { if($fixed){$errorText -like '*native target lacks*' -and -not $trace}else{$trace.Contains('bot target')} }
    'custom-layout' { if($fixed){$trace.Contains('--check-rehearsal-layout') -and -not $trace.Contains('--backup')}else{$trace.Contains('--backup')} }
    'wrong-exe' { if($fixed){$errorText -like '*unsupported rehearsal*' -and -not $trace.Contains($Root)}else{$trace.Contains("--backup fixture $Root")} }
    'stderr' {
        if($fixed){
            $cp = [IO.Directory]::GetDirectories((Join-Path $data 'deploy-backups'))[0]
            $errorText -like '*preflight failed (7)*' -and [IO.File]::ReadAllText((Join-Path $cp 'maintenance.log')).Contains('fixture-private-error')
        }else{[bool]$errorText}
    }
    'brackets' { if($fixed){-not $errorText -and $trace.Contains('bot target')}else{[bool]$errorText -or -not $trace.Contains('bot target')} }
    'double-failure' { if($fixed){$errorText -like '*apply failed (8)*restore failed (9)*' -and [IO.File]::Exists($markerPath)}else{$errorText -like '*(9)*' -and $errorText -notlike '*(8)*'} }
    'success' { -not $errorText -and -not [IO.File]::Exists($markerPath) -and (($trace.IndexOf('page target') -lt $trace.IndexOf('bot target')) -eq $fixed) }
}
if (-not $ok) { throw "unexpected $Version $Case outcome [$errorText] trace [$trace]" }
