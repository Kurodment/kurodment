# Kurodment: summary of MSI Afterburner's monitoring log (logs\afterburner.hml) for the last game run:
# per value average / 95th percentile / max, only for the rows written while the game ran
# (Framerate above 0), and the CPU threads ranked by load. Appended to logs\ab-history.csv.
param([string]$Hml = (Join-Path (Split-Path $PSScriptRoot -Parent) 'logs\afterburner.hml'), [string]$Since = '')
if (-not (Test-Path $Hml)) { "no Afterburner log: $Hml"; exit }
$names = $null; $rows = New-Object System.Collections.Generic.List[object]
$start = if ($Since) { [datetime]$Since } else { (Get-Item (Join-Path (Split-Path $Hml -Parent) 'play.log') -ErrorAction SilentlyContinue).CreationTime }
foreach ($l in [IO.File]::ReadLines($Hml)) {
    if ($l.StartsWith('02,')) { $names = ($l -split ',') | Select-Object -Skip 2 | ForEach-Object { $_.Trim() }; continue }
    if (-not $l.StartsWith('80,') -or -not $names) { continue }
    $p = $l -split ','
    $t = [datetime]::ParseExact($p[1].Trim(), 'dd-MM-yyyy HH:mm:ss', $null)
    if ($start -and $t -lt $start) { continue }
    $v = @{}; for ($i = 0; $i -lt $names.Count; $i++) { $x = 0.0; if ([double]::TryParse($p[$i + 2].Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$x)) { $v[$names[$i]] = $x } }
    $rows.Add($v)
}
$play = @($rows | Where-Object { $_['Framerate'] -gt 0 })
if ($play.Count -eq 0) { "Afterburner: no rows with a frame rate in this run"; exit }
"=== Afterburner: $($play.Count) samples while the game ran (~$([math]::Round($play.Count * 0.5 / 60, 1)) min at 0.5 s)"
$stat = {
    param($name)
    $s = @($play | ForEach-Object { $_[$name] } | Where-Object { $_ -ne $null } | Sort-Object)
    if ($s.Count -eq 0) { return $null }
    [pscustomobject]@{ value = $name; avg = [math]::Round(($s | Measure-Object -Average).Average, 1); p95 = $s[[int][math]::Floor(($s.Count - 1) * 0.95)]; max = $s[-1]; min = $s[0] }
}
$main = 'Framerate', 'Frametime', 'Framerate 1% Low', 'GPU usage', 'GPU temperature', 'Core clock', 'Memory usage', 'CPU usage', 'CPU temperature', 'RAM usage' |
    ForEach-Object { & $stat $_ } | Where-Object { $_ }
$main | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { $_.TrimEnd() }
$cores = 1..32 | ForEach-Object { & $stat "CPU$_ usage" } | Where-Object { $_ } | Sort-Object avg -Descending
if ($cores) {
    "CPU threads by load (avg %): " + (($cores | ForEach-Object { "$($_.value -replace ' usage','')=$($_.avg)" }) -join '  ')
    $busy = @($cores | Where-Object { $_.avg -ge 85 }).Count
    "threads at 85%+ on average: $busy of $($cores.Count)"
}
$gpu = ($main | Where-Object value -eq 'GPU usage').avg
$cpuMax = ($cores | Select-Object -First 1).avg
$verdict = if ($gpu -ge 95) { 'GPU bound (GPU near 100%)' } elseif ($cpuMax -ge 85) { 'CPU bound (GPU below 95%, busiest CPU thread 85%+)' } else { 'neither saturated: waits/sync (frame cap, pacing, driver)' }
"verdict: $verdict"
$csv = Join-Path (Split-Path $Hml -Parent) 'ab-history.csv'
if (-not (Test-Path $csv)) { 'time,samples,fps_avg,fps_1low,frametime_avg,gpu_avg,cpu_avg,busiest_thread,threads_85,gpu_temp_max,cpu_temp_max,vram_max' | Out-File $csv -Encoding utf8 }
$g = { param($n, $f) ($main | Where-Object value -eq $n).$f }
"$(Get-Date -Format s),$($play.Count),$(& $g 'Framerate' 'avg'),$(& $g 'Framerate 1% Low' 'avg'),$(& $g 'Frametime' 'avg'),$gpu,$(& $g 'CPU usage' 'avg'),$cpuMax,$busy,$(& $g 'GPU temperature' 'max'),$(& $g 'CPU temperature' 'max'),$(& $g 'Memory usage' 'max')" | Out-File $csv -Append -Encoding utf8
