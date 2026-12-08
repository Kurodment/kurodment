# Kurodment: shared helpers of the launcher (bin\Kurodment.ps1): hardware, the game's folder, the cache folder,
# the F10 file (read only), and the launch spec: which environment variables and arguments a run gets.
# The launcher's own look comes from Thanos-Larp's launcher (GPL-3.0); the settings, their LARP_* variables and the
# run itself are Kurodment's (see LAUNCHER-MAP.md).

function Read-KurodmentTitleInfo {
    param([string]$GameDir)
    if (-not $GameDir) { return $null }
    $cfg = Join-Path $GameDir 'MicrosoftGame.Config'
    if (-not (Test-Path -LiteralPath $cfg)) {
        # Without the config file the exe's name is the one the old package used.
        $exe = Join-Path $GameDir 'game_scarlett_master.exe'
        if (Test-Path -LiteralPath $exe) { return [pscustomobject]@{ Exe = 'game_scarlett_master.exe'; TitleId = '7952987A' } }
        return $null
    }
    $text = [IO.File]::ReadAllText($cfg)
    $exe = [regex]::Match($text, '<Executable\s+Name="([^"]+)"').Groups[1].Value
    $id  = [regex]::Match($text, '<TitleId>\s*([0-9A-Fa-f]+)\s*</TitleId>').Groups[1].Value
    if (-not $exe) { return $null }
    [pscustomobject]@{ Exe = $exe; TitleId = $(if ($id) { $id.ToUpperInvariant() } else { '7952987A' }) }
}

function Get-KurodmentHardware {
    $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match 'NVIDIA|GeForce|AMD|Radeon|Intel.*Arc' -and $_.Name -notmatch 'Graphics$' })
    if (-not $gpus) { $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue) }
    $gpu = $gpus | Select-Object -First 1
    $gpuName = if ($gpu) { [string]$gpu.Name } else { 'Unknown GPU' }
    $vram = [uint64]0
    Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if ($p -and ($p.PSObject.Properties.Name -contains 'HardwareInformation.qwMemorySize')) {
            $v = $p.'HardwareInformation.qwMemorySize'
            if ($p.DriverDesc -eq $gpuName -and $v -and [uint64]$v -gt $vram) { $vram = [uint64]$v }
        }
    }
    if (-not $vram -and $gpu -and $gpu.AdapterRAM) { $vram = [uint64]$gpu.AdapterRAM }
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $cpuObj = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    [pscustomobject]@{
        Gpu     = $gpuName
        Nvidia  = ($gpuName -match 'NVIDIA|GeForce|RTX|GTX')
        VramGB  = [int][math]::Round($vram / 1GB)
        RamGB   = if ($cs) { [int][math]::Round($cs.TotalPhysicalMemory / 1GB) } else { 16 }
        Threads = [Environment]::ProcessorCount
        Cpu     = if ($cpuObj) { ([string]$cpuObj.Name).Trim() } else { 'Unknown CPU' }
    }
}

function Format-KurodmentBytes {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N0} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

function Get-KurodmentCacheStats {
    param([string]$CacheDir)
    if (-not $CacheDir -or -not (Test-Path -LiteralPath $CacheDir)) { return [pscustomobject]@{ Exists = $false; Bytes = 0; Files = 0; Text = 'no cache folder yet' } }
    $m = Get-ChildItem -LiteralPath $CacheDir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
    $bytes = [double]($m.Sum)
    [pscustomobject]@{ Exists = $true; Bytes = $bytes; Files = [int]$m.Count; Text = "$(Format-KurodmentBytes $bytes), $($m.Count) files" }
}

# The F10 file's [test] value of `key` ("default" or missing: $null). Read only: the file is the player's (saves live beside it).
function Get-KurodmentF10Value {
    param([string]$RootDir, [string]$TitleId, [string]$Key, [string]$Section = 'test')
    if (-not $TitleId) { $TitleId = '7952987A' }
    $file = Join-Path $RootDir "data\$TitleId\settings.ini"
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    $in = $false
    foreach ($line in [IO.File]::ReadAllLines($file)) {
        $t = $line.Trim()
        if ($t -match '^\[(.+)\]$') { $in = ($Matches[1] -eq $Section); continue }
        if ($in -and $t -match '^([A-Za-z0-9_]+)\s*=\s*([^;#]*)') {
            if ($Matches[1] -eq $Key) {
                $v = $Matches[2].Trim()
                if ($v -and $v -ne 'default') { return $v }
                return $null
            }
        }
    }
    return $null
}

# Every launcher setting that becomes an environment variable, in one table (LAUNCHER-MAP.md prints it).
# Kind: Path (always set), Text (set when not empty), Choice (Map: label -> value; $null leaves it unset).
$script:KurodmentMap = @(
    [pscustomobject]@{ Key = 'FrameRate';        Env = 'LARP_FRAME_RATE';          Map = [ordered]@{ '30' = '30'; '40' = '40'; '60' = '60' } }
    [pscustomobject]@{ Key = 'PipelinePreload';  Env = 'LARP_PIPELINE_PRELOAD';    Map = [ordered]@{ 'Drawn (normal)' = 'drawn'; 'All (minutes the first time)' = 'all'; 'Keep (over 10 GB RAM)' = 'keep' } }
    [pscustomobject]@{ Key = 'MfgUnlock';        Env = 'LARP_DLSSG_UNLOCK';        Map = [ordered]@{ 'Off' = $null; 'On' = '1' } }
    [pscustomobject]@{ Key = 'DspPassthrough';   Env = 'LARP_DSP_PASSTHROUGH';     Map = [ordered]@{ 'Off' = $null; 'On' = '1' } }
    [pscustomobject]@{ Key = 'IndirectWait';     Env = 'LARP_INDIRECT_WAIT';       Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'indirect_wait' }
    [pscustomobject]@{ Key = 'SkipEmptyLists';   Env = 'LARP_SKIP_EMPTY_LISTS';    Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'skip_empty_lists' }
    [pscustomobject]@{ Key = 'CompileAsync';     Env = 'LARP_COMPILE_ASYNC';       Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'compile_async' }
    [pscustomobject]@{ Key = 'PipelineWaitMs';   Env = 'LARP_PIPELINE_WAIT_MS';    Map = [ordered]@{ 'F10 / default' = $null; 'Off' = '0'; '4 ms' = '4'; '8 ms' = '8'; '12 ms' = '12'; '16 ms' = '16' }; F10 = 'pipeline_wait_ms' }
    [pscustomobject]@{ Key = 'EvenPacing';       Env = 'LARP_EVEN_PACING';         Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'even_pacing' }
    [pscustomobject]@{ Key = 'SlNeutralCamera';  Env = 'LARP_SL_NEUTRAL_CAMERA';   Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'sl_neutral_camera' }
    [pscustomobject]@{ Key = 'PlacedPadding';    Env = 'LARP_PLACED_PADDING';      Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'placed_padding' }
    [pscustomobject]@{ Key = 'HostFloat';        Env = 'LARP_HOST_FLOAT';          Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'host_float' }
    [pscustomobject]@{ Key = 'ChildGuard';       Env = 'LARP_CHILD_GUARD';         Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' }; F10 = 'child_guard' }
    [pscustomobject]@{ Key = 'TiledShadows';     Env = 'LARP_TILED_SHADOWS';       Map = [ordered]@{ 'F10 / default' = $null; 'Pairs' = 'pairs'; 'Off' = 'off' }; F10 = 'tiled_shadows' }
)

function Get-KurodmentLaunchSpec {
    param([hashtable]$Settings, [string]$RootDir, [string]$BinDir)
    $vars = [ordered]@{}
    $vars['LARP_CACHE_DIR']      = $Settings.CacheDir
    $vars['LARP_DATA_DIR']       = Join-Path $RootDir 'data'
    $vars['LARP_DLSS_PATH']      = Join-Path $BinDir 'dlss'
    $vars['LARP_FSR_PATH']       = Join-Path $BinDir 'fsr'
    $vars['LARP_STREAMLINE_DIR'] = Join-Path $BinDir 'streamline'
    $bindings = Join-Path $RootDir 'bindings.ini'
    if (Test-Path -LiteralPath $bindings) { $vars['LARP_MNK_BINDINGS'] = $bindings }
    foreach ($m in $script:KurodmentMap) {
        $label = [string]$Settings[$m.Key]
        if (-not $m.Map.Contains($label)) { continue }
        $v = $m.Map[$label]
        if ($null -ne $v) { $vars[$m.Env] = $v }
    }
    if ($Settings.OwnedAddons) { $vars['LARP_OWNED'] = $Settings.OwnedAddons }
    if ($Settings.Diag -eq 'On' -and -not $env:KURO_QUICK) {
        $vars['LARP_CPU_SAMPLE'] = '250'; $vars['LARP_CPU_SAMPLE_FROM'] = '120'; $vars['LARP_CPU_SAMPLE_SECONDS'] = '600'
        $vars['LARP_CARD_TIMES'] = '1'; $vars['LARP_HOST_STALL'] = 'report'
    }
    if ($Settings.PerfLog -in 'On', 'Full') { $vars['LARP_LOG_DEBUG'] = '1' }
    if ($Settings.PerfLog -eq 'Full') { $vars['LARP_CARD_TIMES'] = '1' }
    # Extra LARP_* switches: NAME=value,NAME=value. They win over the rows above.
    if ($Settings.ExtraEnv) {
        foreach ($kv in ([string]$Settings.ExtraEnv -split ',')) {
            $p = $kv.Trim() -split '=', 2
            if ($p.Count -eq 2 -and $p[0].Trim() -like 'LARP_*') { $vars[$p[0].Trim()] = $p[1].Trim() }
        }
    }
    [pscustomobject]@{ Env = $vars }
}

# The same, plus what the F10 file's [test] choices say for the two options that are read when the game starts and
# change what is translated: a precompile must use the value the game will use (F10's choice wins over the launcher's).
function Add-KurodmentF10Env {
    param($Spec, [string]$RootDir, [string]$TitleId)
    foreach ($m in $script:KurodmentMap) {
        if (-not $m.F10) { continue }
        $f10 = Get-KurodmentF10Value -RootDir $RootDir -TitleId $TitleId -Key $m.F10
        if (-not $f10) { continue }
        $v = switch ($m.Key) {
            'TiledShadows'   { if ($f10 -eq 'pairs') { 'pairs' } else { 'off' } }
            'PipelineWaitMs' { if ($f10 -eq 'off') { '0' } else { ($f10 -replace '\D', '') } }
            default          { if ($f10 -eq 'on') { '1' } else { '0' } }
        }
        # Same thing as the game gets from F10 at its start; the game's own choice applies anyway.
        $Spec.Env[$m.Env] = $v
    }
    $Spec
}
