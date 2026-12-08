# Kurodment traffic sampler: how much the memory path is used while the title runs.
#   -ProcessId <id>   the game's process (the sampler ends when it does); 0 = no process, system-wide, with -Seconds
#   -Seconds <n>      stop after n seconds (0 = until the process ends)
# Once a second it reads: the processor, the card's 3D and copy engines for the game, the card's memory controller,
# the PCIe link in both directions (MB/s), the disk and the game's own file reads. It writes logs\traffic-<time>.csv
# and a summary (average, 95th percentile, maximum) to logs\traffic-last.txt. It reads counters only; it changes nothing.
param([int]$ProcessId = 0, [int]$Seconds = 0)
$root = Split-Path $PSScriptRoot -Parent
$logs = Join-Path $root 'logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$csv = Join-Path $logs "traffic-$stamp.csv"
$last = Join-Path $logs 'traffic-last.txt'

# The card: nvidia-smi's own one-second stream (SM and memory-controller use, PCIe MB/s).
$smi = $null; $smiFile = Join-Path ([IO.Path]::GetTempPath()) "kuro-smi-$stamp.txt"
$smiExe = (Get-Command nvidia-smi -ErrorAction SilentlyContinue).Source
$link = ''
if ($smiExe) {
    $link = (& $smiExe --query-gpu=pcie.link.gen.current,pcie.link.width.current,pcie.link.gen.max --format=csv,noheader 2>$null | Select-Object -First 1)
    $smi = Start-Process -FilePath $smiExe -ArgumentList 'dmon', '-s', 'ut', '-d', '1' -NoNewWindow -PassThru -RedirectStandardOutput $smiFile
}

$gameName = if ($ProcessId -gt 0) { (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue).ProcessName } else { $null }
$rows = New-Object System.Collections.Generic.List[object]
$gen = 0; $width = 0; $tick = 0
$began = Get-Date
"time_s,cpu_pct,gpu3d_pct,gpucopy_pct,gpu_sm_pct,gpu_mem_ctrl_pct,pcie_rx_MBs,pcie_tx_MBs,disk_read_MBs,game_file_read_MBs,game_ram_MB,pcie_gen,pcie_width" | Out-File $csv -Encoding ascii
$paths = @('\Processor(_Total)\% Processor Time', '\PhysicalDisk(_Total)\Disk Read Bytes/sec', '\GPU Engine(*)\Utilization Percentage')
if ($gameName) { $paths += "\Process($gameName*)\IO Read Bytes/sec"; $paths += "\Process($gameName*)\Working Set - Private" }
while ($true) {
    if ($ProcessId -gt 0 -and -not (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)) { break }
    $t = [math]::Round(((Get-Date) - $began).TotalSeconds)
    if ($Seconds -gt 0 -and $t -ge $Seconds) { break }
    $c = Get-Counter -Counter $paths -ErrorAction SilentlyContinue
    if (-not $c) { Start-Sleep -Seconds 1; continue }
    $cpu = 0.0; $disk = 0.0; $g3d = 0.0; $gcopy = 0.0; $fileRead = 0.0; $ram = 0.0
    foreach ($s in $c.CounterSamples) {
        $p = $s.Path
        if ($p -match 'processor\(_total\)') { $cpu = $s.CookedValue }
        elseif ($p -match 'physicaldisk') { $disk = $s.CookedValue }
        elseif ($p -match 'gpu engine') {
            if ($ProcessId -le 0 -or $p -match "pid_${ProcessId}_") {
                if ($p -match 'engtype_3d') { $g3d += $s.CookedValue } elseif ($p -match 'engtype_copy') { $gcopy += $s.CookedValue }
            }
        }
        elseif ($p -match 'io read bytes') { $fileRead += $s.CookedValue }
        elseif ($p -match 'working set - private') { $ram += $s.CookedValue }
    }
    # The latest line nvidia-smi wrote: gpu sm mem enc dec jpg ofa rxpci txpci
    $sm = 0; $mem = 0; $rx = 0; $tx = 0
    if ($smi -and (Test-Path $smiFile)) {
        $line = $null
        try { $fs = [IO.File]::Open($smiFile, 'Open', 'Read', 'ReadWrite'); $sr = New-Object IO.StreamReader($fs); $all = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
              $line = ($all -split "`n" | Where-Object { $_ -match '^\s*\d+\s+\d+' } | Select-Object -Last 1) } catch { }
        if ($line) { $f = ($line.Trim() -split '\s+'); if ($f.Count -ge 9) { $sm = [double]$f[1]; $mem = [double]$f[2]; $rx = [double]$f[7]; $tx = [double]$f[8] } }
    }
    # The link speed under load (an idle card drops to a slow link): asked every 5th sample.
    if ($smiExe -and ($tick % 5 -eq 0)) {
        $q = (& $smiExe --query-gpu=pcie.link.gen.current,pcie.link.width.current --format=csv,noheader,nounits 2>$null | Select-Object -First 1)
        if ($q -match '(\d+)\s*,\s*(\d+)') { $gen = [int]$Matches[1]; $width = [int]$Matches[2] }
    }
    $tick++
    $row = [pscustomobject]@{ gen = $gen; width = $width; t = $t; cpu = $cpu; g3d = $g3d; gcopy = $gcopy; sm = $sm; mem = $mem; rx = $rx; tx = $tx; disk = $disk / 1MB; file = $fileRead / 1MB; ram = $ram / 1MB }
    $rows.Add($row)
    ("{0},{1:N0},{2:N0},{3:N0},{4:N0},{5:N0},{6:N0},{7:N0},{8:N1},{9:N1},{10:N0},{11},{12}" -f $row.t, $row.cpu, $row.g3d, $row.gcopy, $row.sm, $row.mem, $row.rx, $row.tx, $row.disk, $row.file, $row.ram, $row.gen, $row.width) | Out-File $csv -Append -Encoding ascii
}
if ($smi -and -not $smi.HasExited) { Stop-Process -Id $smi.Id -Force -ErrorAction SilentlyContinue }
Remove-Item $smiFile -ErrorAction SilentlyContinue

function Stat($name, $sel, $unit) {
    $v = @($rows | ForEach-Object { [double](& $sel $_) } | Sort-Object)
    if ($v.Count -eq 0) { return "{0,-28} no samples" -f $name }
    $avg = ($v | Measure-Object -Average).Average
    $p95 = $v[[math]::Min($v.Count - 1, [int][math]::Floor($v.Count * 0.95))]
    "{0,-28} avg {1,8:N1}   p95 {2,8:N1}   max {3,8:N1}  {4}" -f $name, $avg, $p95, $v[$v.Count - 1], $unit
}
$out = @()
$out += "Kurodment traffic: $($rows.Count) samples over $([int]((Get-Date) - $began).TotalSeconds) s; PCIe link now (gen, width, max gen): $link"
$out += Stat 'processor, all cores' { $args[0].cpu } '%'
$out += Stat 'card 3D engine (game)' { $args[0].g3d } '%'
$out += Stat 'card copy engines (game)' { $args[0].gcopy } '% summed over engines'
$out += Stat 'card SM' { $args[0].sm } '%'
$out += Stat 'card memory controller' { $args[0].mem } '%'
$gens = @($rows | ForEach-Object { $_.gen } | Where-Object { $_ -gt 0 })
if ($gens.Count -gt 0) {
    $top = [int]($gens | Measure-Object -Maximum).Maximum; $w = ($rows | Where-Object { $_.gen -eq $top } | Select-Object -First 1).width
    $mbs = @{ 1 = 250; 2 = 500; 3 = 985; 4 = 1969; 5 = 3938 }[$top] * $w
    $out += "PCIe link under load: gen $top x$w (about $mbs MB/s each way at most)"
}
$out += Stat 'PCIe to the card (rx)' { $args[0].rx } 'MB/s'
$out += Stat 'PCIe from the card (tx)' { $args[0].tx } 'MB/s'
$out += Stat 'disk reads (all)' { $args[0].disk } 'MB/s'
$out += Stat 'game file reads' { $args[0].file } 'MB/s'
$out += Stat 'game private RAM' { $args[0].ram } 'MB'
$out | Tee-Object -FilePath $last
"traffic: samples in $csv"
