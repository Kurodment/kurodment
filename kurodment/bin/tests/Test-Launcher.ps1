# Headless launcher checks: every row of the table yields the right LARP_* variable (or none) for each of its
# choices, rows are well formed, and the generated rows carry their help fields. Exit code 0 = all passed.
# Run: powershell -NoProfile -ExecutionPolicy Bypass -File "tests\Test-Launcher.ps1"
param()
$ErrorActionPreference = 'Stop'
$BinDir  = Split-Path -Parent $PSScriptRoot
$RootDir = Split-Path -Parent $BinDir
. (Join-Path $BinDir 'Kurodment Cache.ps1')
$fail = 0; $pass = 0
function Check([bool]$Ok, [string]$What) { if ($Ok) { $script:pass++ } else { $script:fail++; Write-Output "FAIL: $What" } }

$keys = @($script:KurodmentMap | ForEach-Object Key); $envs = @($script:KurodmentMap | ForEach-Object Env)
Check (($keys | Select-Object -Unique).Count -eq $keys.Count) 'row keys are unique'
Check (($envs | Select-Object -Unique).Count -eq $envs.Count) 'row variables are unique'

foreach ($m in $script:KurodmentMap) {
    Check ($m.Env -like 'LARP_*') "$($m.Key): variable starts with LARP_"
    Check ($m.Map.Count -ge 2) "$($m.Key): at least two choices"
    if ($m.Gen) {
        foreach ($f in 'Title', 'Help', 'Default', 'Off', 'When', 'F10') { Check (-not [string]::IsNullOrWhiteSpace([string]$m.$f)) "$($m.Key): generated row has $f" }
        Check ($null -eq @($m.Map.Values)[0]) "$($m.Key): the first choice leaves the variable unset (F10 / default)"
    }
    foreach ($label in $m.Map.Keys) {
        $settings = @{ CacheDir = Join-Path $RootDir 'cache'; ExtraEnv = ''; Diag = 'Off'; PerfLog = 'Off'; OwnedAddons = '' }
        $settings[$m.Key] = $label
        $spec = Get-KurodmentLaunchSpec -Settings $settings -RootDir $RootDir -BinDir $BinDir
        $want = $m.Map[$label]
        if ($null -eq $want) { Check (-not $spec.Env.Contains($m.Env)) "$($m.Key) '$label': variable left unset" }
        else { Check ($spec.Env[$m.Env] -eq $want) "$($m.Key) '$label': $($m.Env)=$want (got '$($spec.Env[$m.Env])')" }
    }
}
# The extra-switch box wins over a row.
$settings = @{ CacheDir = 'x'; ExtraEnv = 'LARP_WC_KEEP=0,NOT_LARP=1'; Diag = 'Off'; PerfLog = 'Off'; OwnedAddons = ''; WcKeep = 'On' }
$spec = Get-KurodmentLaunchSpec -Settings $settings -RootDir $RootDir -BinDir $BinDir
Check ($spec.Env['LARP_WC_KEEP'] -eq '0') 'extra switches win over the row'
Check (-not $spec.Env.Contains('NOT_LARP')) 'extra switches accept only LARP_*'

# The recommendation: every row it sets is a choice the row really offers; generated rows go to the published default.
foreach ($hw in @([pscustomobject]@{ Gpu = 'NVIDIA GeForce RTX 5060 Ti'; Nvidia = $true; VramGB = 16; RamGB = 32; Threads = 12; Cpu = 'x' },
                  [pscustomobject]@{ Gpu = 'NVIDIA GeForce RTX 4060'; Nvidia = $true; VramGB = 8; RamGB = 16; Threads = 8; Cpu = 'y' })) {
    $rec = Get-KurodmentRecommended -Hw $hw -Current $null
    foreach ($k in $rec.Settings.Keys) {
        $row = $script:KurodmentMap | Where-Object Key -eq $k
        if ($row) { Check ($row.Map.Contains([string]$rec.Settings[$k])) "recommended '$($rec.Settings[$k])' is a choice of $k ($($hw.Gpu))" }
    }
    foreach ($m in ($script:KurodmentMap | Where-Object Gen)) {
        # The one deliberate exception: on NVIDIA the recommendation turns the tiled shadow form to Pairs.
        $want = if ($m.Key -eq 'TiledShadows' -and $hw.Nvidia) { 'Pairs' } else { 'F10 / default' }
        Check ($rec.Settings[$m.Key] -eq $want) "recommendation sets $($m.Key) to '$want'"
    }
}

Write-Output "launcher checks: $pass passed, $fail failed, $($script:KurodmentMap.Count) rows"
if ($fail) { exit 1 } else { exit 0 }