# Kurodment bench (short): one run of at most about 4 minutes, no A/B.
#   1. starts the game (Series S) and presses through the menus (bench-input.txt),
#   2. the world counts as entered when the window title shows more than 1000 draws/frame,
#   3. 10 s of warm-up, then 90 s with a fixed camera (nobody touches anything),
#   4. average fps, low 5% fps and the longest gap between presents go to logs\fps-history.csv
#      (date, exe hash, switches that are on, name of the work package),
#   5. the game is closed.
# Start it only with no game and no precompile running, after builds and tests are done (idle CPU).
param([string]$Pack = 'unnamed', [int]$WorldDraws = 1000, [int]$WarmupSec = 10, [int]$MeasureSec = 90, [int]$GiveUpSec = 200)
$root = Split-Path $PSScriptRoot -Parent
if (Get-Process Kurodment -ErrorAction SilentlyContinue) { "bench: Kurodment is already running; not starting."; exit 2 }
$env:KURO_QUICK = '1'
$env:KURO_INPUT_SCRIPT = Join-Path $PSScriptRoot 'bench-input.txt'
$exe = Join-Path $PSScriptRoot 'Kurodment.exe'
$hash = (Get-FileHash $exe -Algorithm SHA256).Hash.Substring(0, 12).ToLower()
$log = Join-Path $root 'logs\play.log'
$start = Get-Date
$launcher = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'Kurodment.ps1'), '-Run', '-Console', 'series-s' -PassThru -WindowStyle Minimized
"bench[$Pack]: started $($start.ToString('HH:mm:ss')), exe $hash"
Add-Type -Name KB -Namespace Kuro -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c); [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; } [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);'
Add-Type -AssemblyName System.Windows.Forms
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$gameStart = $null; $world = $null; $fullscreen = $false; $tFrom = $null; $tTo = $null; $ended = ''
while ($true) {
    Start-Sleep -Seconds 2
    # The game, not a precompile run first by the launcher: only the game's command line has ' run '.
    $gp = Get-CimInstance Win32_Process -Filter "Name='Kurodment.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match ' run ' } | Select-Object -First 1
    $p = if ($gp) { Get-Process -Id $gp.ProcessId -ErrorAction SilentlyContinue } else { $null }
    if (-not $p -and -not $gameStart -and (Get-Process Kurodment -ErrorAction SilentlyContinue)) { continue }
    if (-not $p) { if ($gameStart) { $ended = 'the game ended early'; break } elseif ($launcher.HasExited) { $ended = 'the launcher ended before the game started'; break } else { continue } }
    if (-not $gameStart) { $gameStart = Get-Date }
    $since = ((Get-Date) - $gameStart).TotalSeconds
    $p.Refresh()
    $h = $p.MainWindowHandle
    if ($h -ne 0 -and -not $fullscreen) {
        $r = New-Object Kuro.KB+RECT; [void][Kuro.KB]::GetWindowRect($h, [ref]$r)
        if (($r.R - $r.L) -ge $screen.Width -and ($r.B - $r.T) -ge $screen.Height) { $fullscreen = $true }
        else {
            [void][Kuro.KB]::ShowWindow($h, 9); [void][Kuro.KB]::SetForegroundWindow($h); Start-Sleep -Milliseconds 400
            [Kuro.KB]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [Kuro.KB]::keybd_event(0x0D, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80
            [Kuro.KB]::keybd_event(0x0D, 0, 2, [UIntPtr]::Zero); [Kuro.KB]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
        }
    }
    if (-not $world -and $p.MainWindowTitle -match '(\d+) draws/frame' -and [int]$matches[1] -gt $WorldDraws) { $world = Get-Date; "bench: in the world at $([int]$since) s ($($matches[1]) draws/frame)" }
    if ($world) {
        # The measure starts 10 s after the world is entered, not before 70 s of the game's run.
        $from = $world.AddSeconds($WarmupSec)
        $floor = $gameStart.AddSeconds(70)
        if ($from -lt $floor) { $from = $floor }
        if (-not $tFrom) { $tFrom = $from; $tTo = $from.AddSeconds($MeasureSec) }
        if ((Get-Date) -ge $tTo) { break }
    }
    if ($since -gt $GiveUpSec -and -not $world) { $ended = 'the world was not entered in time'; break }
}
$stop = Get-Date
Get-Process Kurodment -ErrorAction SilentlyContinue | ForEach-Object { $_.CloseMainWindow() | Out-Null }
Start-Sleep -Seconds 8
Get-Process Kurodment -ErrorAction SilentlyContinue | Stop-Process -Force
if (-not $launcher.HasExited) { [void]$launcher.WaitForExit(30000) }
Start-Sleep -Seconds 2
Remove-Item Env:KURO_INPUT_SCRIPT, Env:KURO_QUICK -ErrorAction SilentlyContinue
if ($ended) { "bench[$Pack]: no result: $ended"; exit 1 }
# The log's times are UTC.
$a = $tFrom.ToUniversalTime(); $b = $tTo.ToUniversalTime()
$fps = New-Object System.Collections.Generic.List[double]; $prep = New-Object System.Collections.Generic.List[double]; $longest = 0.0; $swLine = ''
foreach ($l in (Get-Content $log)) {
    $l = $l -replace '\x1b\[[0-9;]*m', ''
    if ($l -match 'kurodment test: switches (.+)$') { $swLine = $matches[1]; continue }
    if ($l -match '^(\d{4}-\d\d-\d\dT[\d:.]+)Z') {
        $t = [datetime]::Parse($matches[1], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal)
        if ($t -lt $a -or $t -gt $b) { continue }
        if ($l -match 'host::meter: ([\d.]+) fps, [\d.]+ ms/frame \(([\d.]+) ms preparing') { $fps.Add([double]$matches[1]); $prep.Add([double]$matches[2]) }
        elseif ($l -match 'times between presents over \d+ frames: .*longest ([\d.]+)[;,]') { $longest = [math]::Max($longest, [double]$matches[1]) }
    }
}
if ($fps.Count -eq 0) { "bench[$Pack]: no meter samples in the measure window"; exit 1 }
$s = $fps | Sort-Object
$avg = [math]::Round(($fps | Measure-Object -Average).Average, 1)
$low5 = $s[[int][math]::Floor($s.Count * 0.05)]
$med = $s[[int]($s.Count / 2)]
$pr = [math]::Round(($prep | Measure-Object -Average).Average, 2)
$on = if ($swLine) { ($swLine -split ' ' | Where-Object { $_ -match '=on$' -or $_ -match 'MS=[1-9]' } | ForEach-Object { $_ -replace '=on$', '' }) -join '+' } else { 'old-build-defaults' }
$csv = Join-Path $root 'logs\fps-history.csv'
$head = 'time,minutes,avg,median,low5,min,prep_ms,settings,pack,exe,keys,longest_ms'
if (-not (Test-Path $csv)) { $head | Out-File $csv -Encoding utf8 }
else { $first = Get-Content $csv -TotalCount 1; if ($first -notmatch 'pack,exe') { $rest = Get-Content $csv | Select-Object -Skip 1; $head | Out-File $csv -Encoding utf8; $rest | Out-File $csv -Append -Encoding utf8 } }
"$($tFrom.ToString('s')),$([math]::Round($MeasureSec/60,1)),$avg,$med,$low5,$($s[0]),$pr,""bench (see pack)"",$Pack,$hash,$on,$longest" | Out-File $csv -Append -Encoding utf8
"bench[$Pack]: avg $avg fps | median $med | low 5% $low5 | min $($s[0]) | longest present gap $longest ms | CPU preparing $pr ms | $($fps.Count) samples"
"bench[$Pack]: switches on: $on"
"bench[$Pack]: total $([int]((Get-Date) - $start).TotalSeconds) s; history $csv"
