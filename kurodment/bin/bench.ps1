# Kurodment bench (short): one run of at most about 4 minutes, no A/B.
#   1. starts the game (Series S) and presses through the menus (bench-input.txt),
#   2. the world counts as entered when the window title shows more than 1000 draws/frame,
#   3. 10 s of warm-up, then 90 s with a fixed camera (nobody touches anything),
#   4. average fps, low 5% fps and the longest gap between presents go to logs\fps-history.csv
#      (date, exe hash, switches that are on, name of the work package),
#   5. then 90 s "moving": the left stick forward (the character runs) and the right stick first turns left for -TurnFirst s (to leave the door), then slowly to the right at a
#      steady rate (-TurnRate), so new area keeps loading; the same four numbers go to a second row (mode moving).
#      The moving part is a scripted pad (bench-input.txt plus lines made here), timed from the game's start:
#      it counts only when the still part ended on time (world entered by 60 s). -NoMoving leaves it out.
#   6. the game is closed.
# Start it only with no game and no precompile running, after builds and tests are done (idle CPU).
param([string]$Pack = 'unnamed', [int]$WorldDraws = 1000, [int]$WarmupSec = 10, [int]$MeasureSec = 90, [int]$GiveUpSec = 200,
      [int]$MoveSec = 90, [double]$TurnRate = 0.25, [double]$TurnFirst = 1.2, [switch]$NoMoving, [switch]$NoShots)
$root = Split-Path $PSScriptRoot -Parent
if (Get-Process Kurodment -ErrorAction SilentlyContinue) { "bench: Kurodment is already running; not starting."; exit 2 }
$env:KURO_QUICK = '1'
$MoveAt = 70 + $MeasureSec + 2   # seconds since the game's start; the still part ends at 70 + $MeasureSec at the earliest
$inputFile = Join-Path $PSScriptRoot 'bench-input.txt'
if (-not $NoMoving) {
    $runInput = Join-Path $root 'logs\bench-input-run.txt'
    New-Item -ItemType Directory -Force (Split-Path $runInput) | Out-Null
    $tr = $TurnRate.ToString([Globalization.CultureInfo]::InvariantCulture)
    (Get-Content $inputFile) + @("# moving part (made by bench.ps1)", "${MoveAt}s stick r -1 0", ("{0}s stick r 0 0" -f ($MoveAt + $TurnFirst).ToString([Globalization.CultureInfo]::InvariantCulture)), ("{0}s stick l 0 1" -f ($MoveAt + $TurnFirst + 0.3).ToString([Globalization.CultureInfo]::InvariantCulture)), ("{0}s stick r $tr 0" -f ($MoveAt + $TurnFirst + 0.6).ToString([Globalization.CultureInfo]::InvariantCulture))) | Set-Content $runInput -Encoding ascii
    $inputFile = $runInput
}
$env:KURO_INPUT_SCRIPT = $inputFile
$exe = Join-Path $PSScriptRoot 'Kurodment.exe'
$hash = (Get-FileHash $exe -Algorithm SHA256).Hash.Substring(0, 12).ToLower()
$log = Join-Path $root 'logs\play.log'
$start = Get-Date
$launcher = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'Kurodment.ps1'), '-Run', '-Console', 'series-s' -PassThru -WindowStyle Minimized
"bench[$Pack]: started $($start.ToString('HH:mm:ss')), exe $hash"
Add-Type -Name KB -Namespace Kuro -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c); [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; } [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$shotDir = Join-Path $root 'logs\bench-shots'; New-Item -ItemType Directory -Force $shotDir | Out-Null
$shots = @{}
function Save-Shot([string]$Name) {
    if ($NoShots) { return }
    try {
        $b = New-Object Drawing.Bitmap $screen.Width, $screen.Height; $g = [Drawing.Graphics]::FromImage($b)
        $g.CopyFromScreen($screen.Left, $screen.Top, 0, 0, $b.Size); $g.Dispose()
        $b.Save((Join-Path $shotDir "$Pack-$Name.png"), [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
    } catch { }
}
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$gameStart = $null; $world = $null; $fullscreen = $false; $tFrom = $null; $tTo = $null; $ended = ''; $mFrom = $null; $mTo = $null; $stillLate = $false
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
        if (-not $tFrom) {
            $tFrom = $from; $tTo = $from.AddSeconds($MeasureSec)
            $mFrom = $gameStart.AddSeconds($MoveAt + 4); $mTo = $mFrom.AddSeconds($MoveSec)   # 4 s for the stick to take hold
            if ($tTo -gt $mFrom) { $stillLate = $true }
        }
        # Screenshots (logs\bench-shots): end of the still part, then eight in the moving part, to see the character run and turn.
        foreach ($sh in @(@('still-end', $tTo.AddSeconds(-3)), @('move-01', $mFrom.AddSeconds(0)), @('move-02', $mFrom.AddSeconds(8)), @('move-03', $mFrom.AddSeconds(16)), @('move-04', $mFrom.AddSeconds(28)), @('move-05', $mFrom.AddSeconds(42)), @('move-06', $mFrom.AddSeconds(58)), @('move-07', $mFrom.AddSeconds(74)), @('move-08', $mTo.AddSeconds(-4)))) {
            if (-not $shots[$sh[0]] -and (Get-Date) -ge $sh[1]) { $shots[$sh[0]] = $true; Save-Shot $sh[0] }
        }
        if ($NoMoving -or $stillLate) { if ((Get-Date) -ge $tTo) { break } }
        elseif ((Get-Date) -ge $mTo) { break }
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
# The log's times are UTC. One window of the log -> one row.
$csv = Join-Path $root 'logs\fps-history.csv'
$head = 'time,minutes,avg,median,low5,min,prep_ms,settings,pack,exe,keys,longest_ms,low1,mode'
if (-not (Test-Path $csv)) { $head | Out-File $csv -Encoding utf8 }
else { $first = Get-Content $csv -TotalCount 1; if ($first -ne $head) { $rest = Get-Content $csv | Select-Object -Skip 1; $head | Out-File $csv -Encoding utf8; $rest | Out-File $csv -Append -Encoding utf8 } }
$lines = foreach ($l in (Get-Content $log)) { $l -replace '\x1b\[[0-9;]*m', '' }
$swLine = ''
foreach ($l in $lines) { if ($l -match 'kurodment test: switches (.+)$') { $swLine = $matches[1]; break } }
$on = if ($swLine) { ($swLine -split ' ' | Where-Object { $_ -match '=on$' -or $_ -match 'MS=[1-9]' } | ForEach-Object { $_ -replace '=on$', '' }) -join '+' } else { 'old-build-defaults' }
function Measure-Window([datetime]$From, [datetime]$To, [string]$Mode) {
    $a = $From.ToUniversalTime(); $b = $To.ToUniversalTime()
    $fps = New-Object System.Collections.Generic.List[double]; $prep = New-Object System.Collections.Generic.List[double]; $longest = 0.0
    foreach ($l in $lines) {
        if ($l -match '^(\d{4}-\d\d-\d\dT[\d:.]+)Z') {
            $t = [datetime]::Parse($matches[1], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal)
            if ($t -lt $a -or $t -gt $b) { continue }
            if ($l -match 'host::meter: ([\d.]+) fps, [\d.]+ ms/frame \(([\d.]+) ms preparing') { $fps.Add([double]$matches[1]); $prep.Add([double]$matches[2]) }
            elseif ($l -match 'times between presents over \d+ frames: .*longest ([\d.]+)[;,]') { $longest = [math]::Max($longest, [double]$matches[1]) }
        }
    }
    if ($fps.Count -eq 0) { "bench[$Pack]: no meter samples in the $Mode window"; return }
    $s = $fps | Sort-Object
    $avg = [math]::Round(($fps | Measure-Object -Average).Average, 1)
    $low5 = $s[[int][math]::Floor($s.Count * 0.05)]; $low1 = $s[[int][math]::Floor($s.Count * 0.01)]
    $med = $s[[int]($s.Count / 2)]
    $pr = [math]::Round(($prep | Measure-Object -Average).Average, 2)
    $secs = [math]::Round(($To - $From).TotalSeconds)
    "$($From.ToString('s')),$([math]::Round($secs/60,1)),$avg,$med,$low5,$($s[0]),$pr,""bench (see pack)"",$Pack,$hash,$on,$longest,$low1,$Mode" | Out-File $csv -Append -Encoding utf8
    "bench[$Pack] $Mode`: avg $avg fps | median $med | low 5% $low5 | low 1% $low1 | min $($s[0]) | longest present gap $longest ms | CPU preparing $pr ms | $($fps.Count) samples"
}
Measure-Window $tFrom $tTo 'still'
if (-not $NoMoving) {
    if ($stillLate) { "bench[$Pack] moving: not measured: the world was entered late, the still part ran past the scripted move (at $MoveAt s)" }
    else { Measure-Window $mFrom $mTo 'moving' }
}
"bench[$Pack]: switches on: $on"
"bench[$Pack]: total $([int]((Get-Date) - $start).TotalSeconds) s; history $csv"
