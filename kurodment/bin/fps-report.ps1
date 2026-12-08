# Kurodment: summary of logs\play.log after a run (frame rate, CPU preparing time, settings, warnings).
# Also written to logs\fps-history.csv, one line per run, so runs can be compared.
param([string]$Log = (Join-Path (Split-Path $PSScriptRoot -Parent) 'logs\play.log'))
if (-not (Test-Path $Log)) { "no log: $Log"; exit }
$lines = Get-Content $Log | ForEach-Object { $_ -replace '\x1b\[[0-9;]*m', '' }
$m = foreach ($l in $lines) {
    if ($l -match 'host::meter: ([\d.]+) fps, ([\d.]+) ms/frame \(([\d.]+) ms preparing') {
        [pscustomobject]@{ fps = [double]$matches[1]; ms = [double]$matches[2]; prep = [double]$matches[3] }
    }
}
# Samples at 60 fps or more are loading screens and menus, not play.
$play = @($m | Where-Object { $_.fps -lt 59 })
$settings = ($lines | Where-Object { $_ -match '^settings\s+.*options set:' } | Select-Object -First 1) -replace '^settings\s+.*?: \d+ of \d+ options set: ', ''
$extra = ($lines | Where-Object { $_ -match 'extra_env|LARP_COMPILE_ASYNC\) on' } | Select-Object -First 1)
$warn = @($lines | Where-Object { $_ -match ' WARN | ERROR ' })
"=== FPS report: $Log ($((Get-Item $Log).LastWriteTime))"
"settings: $settings"
if ($play.Count -eq 0) { "no play samples (only menus/loading)"; exit }
$s = $play.fps | Sort-Object
$avg = [math]::Round(($s | Measure-Object -Average).Average, 1)
$med = $s[[int]($s.Count / 2)]
$p5 = $s[[int]([math]::Floor($s.Count * 0.05))]
$prep = [math]::Round(($play.prep | Measure-Object -Average).Average, 2)
$minutes = [math]::Round($play.Count * 5 / 60, 1)
"play time ~$minutes min ($($play.Count) samples of 5 s)"
"game fps: avg $avg | median $med | low 5% $p5 | min $($s[0]) | max $($s[-1])"
"CPU preparing: avg $prep ms/frame (high = CPU bound; GPU% is in the F9 panel)"
$skips = @($lines | ForEach-Object { if ($_ -match 'held nothing for the card \(LARP_SKIP_EMPTY_LISTS\): ([\d.]+)') { [double]$matches[1] } })
if ($skips.Count) { "empty lists left out: avg $([math]::Round(($skips | Measure-Object -Average).Average, 1)) a frame" }
"warnings/errors: $($warn.Count)"
$warn | Select-Object -Last 5 | ForEach-Object { '  ' + $_.Substring(0, [math]::Min(180, $_.Length)) }
$csv = Join-Path (Split-Path $Log -Parent) 'fps-history.csv'
if (-not (Test-Path $csv)) { 'time,minutes,avg,median,low5,min,prep_ms,settings' | Out-File $csv -Encoding utf8 }
"$((Get-Item $Log).LastWriteTime.ToString('s')),$minutes,$avg,$med,$p5,$($s[0]),$prep,""$settings""" | Out-File $csv -Append -Encoding utf8
"history: $csv"
