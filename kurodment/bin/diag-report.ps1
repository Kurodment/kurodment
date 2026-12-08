# Kurodment: after a run with diag = on, gathers where the time went into logs\diag-<time>.md:
# fps summary, the CPU sampler's top functions per thread group (xtask cpu-report), the card's time
# by pass (LARP_CARD_TIMES), slow host calls (LARP_HOST_STALL), and the warnings counted by kind.
$root = Split-Path $PSScriptRoot -Parent
$log = Join-Path $root 'logs\play.log'
if (-not (Test-Path $log)) { "no log"; exit }
$lines = Get-Content $log | ForEach-Object { $_ -replace '\x1b\[[0-9;]*m', '' }
if (-not ($lines | Where-Object { $_ -match 'LARP_CARD_TIMES|LARP_CPU_SAMPLE' } | Select-Object -First 1)) { exit }
$stamp = (Get-Item $log).LastWriteTime.ToString('yyyy-MM-dd_HH-mm')
$out = Join-Path $root "logs\diag-$stamp.md"
$strip = { param($l) $l -replace '^\S+Z\s+\w+\s+\S+:\s*', '' }
$r = New-Object System.Collections.Generic.List[string]
$r.Add("# Diagnostics $stamp"); $r.Add('')
$r.Add('## Frame rate'); $r.Add('```')
& (Join-Path $PSScriptRoot 'fps-report.ps1') -Log $log | ForEach-Object { $r.Add("$_") }
$r.Add('```')

$r.Add('## GPU: card time by pass (last 3 reports)'); $r.Add('```')
$lines | Where-Object { $_ -match "card's time by what ran|submissions stood sent and not begun" } | Select-Object -Last 3 |
    ForEach-Object { $r.Add((& $strip $_)) }
$r.Add('```')

$r.Add('## Slow host calls (LARP_HOST_STALL)'); $r.Add('```')
$lines | Where-Object { $_ -match 'host stall|LARP_HOST_STALL' } | Select-Object -Last 6 | ForEach-Object { $r.Add((& $strip $_)) }
$r.Add('```')

$r.Add('## CPU: top functions per thread group'); $r.Add('```')
$file = ($lines | Where-Object { $_ -match 'LARP_CPU_SAMPLE: written to (.+?\.txt)' } | Select-Object -Last 1) -replace '.*written to\s+', '' -replace '\.txt.*$', '.txt'
$summary = $lines | Where-Object { $_ -match 'LARP_CPU_SAMPLE' -and $_ -notmatch 'written to' } | Select-Object -Last 4
$summary | ForEach-Object { $r.Add((& $strip $_)) }
$xtask = Join-Path $PSScriptRoot 'xtask.exe'
if ($file -and (Test-Path $file) -and (Test-Path $xtask)) {
    Push-Location (Join-Path $root 'src')
    & $xtask cpu-report $file --exe (Join-Path $PSScriptRoot 'Kurodment.exe') --top 15 2>&1 | ForEach-Object { $r.Add("$_") }
    Pop-Location
} else { $r.Add("no sampler file (play past minute 6 so the 3-minute window ends): '$file'") }
$r.Add('```')

$r.Add('## Afterburner (CPU threads, GPU, temperatures)'); $r.Add('```')
& (Join-Path $PSScriptRoot 'ab-report.ps1') | ForEach-Object { $r.Add("$_") }
$r.Add('```')
$r.Add('## Warnings by kind'); $r.Add('```')
$lines | Where-Object { $_ -match ' WARN | ERROR ' } | ForEach-Object { if ($_ -match '(WARN|ERROR)\s+(\S+?):') { "$($matches[1]) $($matches[2])" } } |
    Group-Object | Sort-Object Count -Descending | Select-Object -First 12 | ForEach-Object { $r.Add(('{0,6}  {1}' -f $_.Count, $_.Name)) }
$r.Add('```')
$r | Out-File $out -Encoding utf8
"diagnostics: $out"
