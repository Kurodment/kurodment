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

# What the launcher recommends for this PC (the button on the Launch page). Rules come from what was measured on the
# Ryzen 5 7500F / RTX 5060 Ti 16 GB / 32 GB build (the title is CPU-bound there: the CPU prepares a frame in about
# 5-6 ms and the card runs at about 90 %) and from the published defaults of the forks this build carries.
function Get-KurodmentRecommended {
    param($Hw, [hashtable]$Current)
    $rec = [ordered]@{}
    $why = New-Object System.Collections.Generic.List[string]
    # Series S: the lighter console profile; Series X is heavier for every frame (at 4K about 14 fps on an RTX 5060 Ti).
    $rec.Console = 'Series S'
    $why.Add('Console Series S: lighter per frame. Series X at 4K ran about 14 fps on an RTX 5060 Ti (the card is the limit there).')
    # 40 fps cap: best steady result on a 12-thread processor; weaker processors get 30 (the title's own rate).
    $rec.FrameRate = if ($Hw.Threads -ge 12) { '40' } else { '30' }
    $why.Add("Frame rate $($rec.FrameRate): the title runs at 30, so 40 is the most a $($Hw.Threads)-thread processor keeps steady." + $(if ($Hw.Threads -lt 12) { ' (under 12 threads: 30)' } else { '' }))
    $rec.Intro = 'Skip'
    $rec.Precompile = 'Auto'
    $rec.PrecompileScope = 'Every Game Shader'
    $rec.PipelinePreload = 'Drawn (normal)'
    $rec.DspPassthrough = 'On'
    $why.Add('Precompile Auto / Every Game Shader, pipelines Drawn: the first start builds the cache, later starts do not stutter.')
    $rec.MfgUnlock = if ($Hw.Gpu -match 'RTX 40[0-9][0-9]') { 'On' } else { 'Off' }
    if ($Hw.Gpu -match 'RTX 40[0-9][0-9]') { $why.Add('Multi frame generation unlock On: an RTX 40 card needs it for 3x and up.') }
    $rec.TiledShadows = if ($Hw.Nvidia) { 'Pairs' } else { 'F10 / default' }
    if ($Hw.Nvidia) { $why.Add('Tiled shadow form Pairs: no blocks in local-light shadows on NVIDIA (precompile after a change).') }
    $rec.StreamBudget = 'default'
    $rec.CardBudget = if ($Hw.VramGB -ge 12 -or $Hw.VramGB -le 0) { 'default' } else { [string][int]($Hw.VramGB * 1024 * 2 / 3) }
    if ($Hw.VramGB -gt 0 -and $Hw.VramGB -lt 12) { $why.Add("Card memory budget $($rec.CardBudget) MB: about 2/3 of $($Hw.VramGB) GB, so the card does not run out of room.") }
    # The switch rows go back to the published defaults of the forks (F10 keeps the emergency switches).
    foreach ($m in $script:KurodmentMap) { if ($m.F10 -and $m.Key -ne 'TiledShadows') { $rec[$m.Key] = 'F10 / default' } }
    foreach ($m in $script:KurodmentMap) { if ($m.Pic) { $rec[$m.Key] = 'Game default' } }
    $rec.Diag = 'Off'; $rec.PerfLog = 'Off'; $rec.Report = 'On'
    $why.Add('Switch rows at "F10 / default" (the forks'' published values), diagnostics off.')
    $why.Add('In the game (F10 > Picture): output 1080p with DLSS Quality; 4K and Series X are card-bound.')
    $changes = New-Object System.Collections.Generic.List[string]
    foreach ($k in $rec.Keys) {
        if ($Current -and $Current.Contains($k) -and [string]$Current[$k] -ne [string]$rec[$k]) { $changes.Add("$k : $($Current[$k])  ->  $($rec[$k])") }
    }
    [pscustomobject]@{ Settings = $rec; Why = $why; Changes = $changes }
}

# The hardware does not change between starts: kept in logs\hardware.json for a week (same processor and thread count);
# delete the file to look again. The query itself takes more than a second.
function Get-KurodmentHardwareCached {
    param([string]$RootDir)
    $file = Join-Path (Join-Path $RootDir 'logs') 'hardware.json'
    $key = "$env:PROCESSOR_IDENTIFIER|$([Environment]::ProcessorCount)"
    try {
        if (Test-Path -LiteralPath $file) {
            $j = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json
            if ($j.Key -eq $key -and ((Get-Date) - [datetime]$j.At).TotalDays -lt 7 -and $j.Hw) { return $j.Hw }
        }
    } catch { }
    $hw = Get-KurodmentHardware
    try {
        New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
        [pscustomobject]@{ Key = $key; At = (Get-Date).ToString('o'); Hw = $hw } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    } catch { }
    return $hw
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
    # DirectoryInfo.EnumerateFiles hands over each file's size with the directory listing: 125,000 files in about 0.3 s
    # (Get-ChildItem -Recurse took 2.4 s).
    $bytes = [double]0; $count = 0
    try {
        $di = New-Object IO.DirectoryInfo $CacheDir
        foreach ($f in $di.EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) { $bytes += $f.Length; $count++ }
    } catch { }
    [pscustomobject]@{ Exists = $true; Bytes = $bytes; Files = $count; Text = "$(Format-KurodmentBytes $bytes), $count files" }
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
    [pscustomobject]@{ Key = 'PicResolution'; Env = 'LARP_RESOLUTION'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; '3840x2160' = '3840x2160'; '2560x1440' = '2560x1440'; '1920x1080' = '1920x1080'; '1664x936' = '1664x936'; '1280x720' = '1280x720' } }
    [pscustomobject]@{ Key = 'PicUpscaler'; Env = 'LARP_UPSCALER'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'Off' = '0'; 'DLSS' = '1' } }
    [pscustomobject]@{ Key = 'PicUpscalerMode'; Env = 'LARP_UPSCALER_SCALE'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'DLAA (native, no upscaling)' = '1'; 'Ultra Quality' = '0.77'; 'Quality' = '0.667'; 'Balanced' = '0.58'; 'Performance' = '0.5'; 'Ultra Performance' = '0.333' } }
    [pscustomobject]@{ Key = 'PicSharpening'; Env = 'LARP_SHARPENING'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'Off' = 'off'; '0.2' = '0.2'; '0.4' = '0.4'; '0.6' = '0.6'; '0.8' = '0.8'; '1.0' = '1' } }
    [pscustomobject]@{ Key = 'PicFrameGeneration'; Env = 'LARP_FRAME_GENERATION'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'Off' = 'off'; '2x' = '2x'; '3x' = '3x'; '4x' = '4x'; '5x' = '5x'; '6x' = '6x' } }
    [pscustomobject]@{ Key = 'PicFrameGenerator'; Env = 'LARP_FRAME_GENERATOR'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'DLSS (Streamline)' = 'dlss' } }
    [pscustomobject]@{ Key = 'PicReflex'; Env = 'LARP_REFLEX'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'Off' = 'off'; 'On' = 'on'; 'Boost' = 'boost' } }
    [pscustomobject]@{ Key = 'PicExposure'; Env = 'LARP_EXPOSURE'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; '-1.0' = '-1.0'; '-0.5' = '-0.5'; '0.0' = '0.0'; '+0.5' = '0.5'; '+1.0' = '1.0' } }
    [pscustomobject]@{ Key = 'PicTextureDetail'; Env = 'LARP_TEXTURE_DETAIL'; Pic = $true; Map = [ordered]@{ 'Game default' = $null; 'Full' = '0'; '1 level down' = '1'; '2 levels down' = '2' } }
)

# Rows made from this table alone (Gen = $true): the launcher builds their controls, the settings default and the
# search from these fields, so a new row is one entry here. Title/Help/Default/Off/When are shown under the row.
$script:KurodmentExtra = @(
    [pscustomobject]@{ Gen = $true; Key = 'NvUserZero'; Env = 'LARP_NV_USER_ZERO'; F10 = 'nv_user_zero'
        Title = 'NVIDIA stale-constant guard'
        Help = 'Stops objects turning black, grey or flickering on NVIDIA cards: the driver handed some pixel programs the values of an older draw.'
        Default = 'On (NVIDIA cards only)'; Off = 'choose Off, or LARP_NV_USER_ZERO=0'; When = 'Next start and a new precompile (the translated shaders change).'
        Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' } }
    [pscustomobject]@{ Gen = $true; Key = 'WcKeep'; Env = 'LARP_WC_KEEP'; F10 = 'wc_keep'
        Title = 'Keep freed write-combined pages'
        Help = 'The title''s write-combined heap keeps the pages of a freed allocation (up to 64 MB) instead of committing them again.'
        Default = 'On'; Off = 'choose Off, or LARP_WC_KEEP=0'; When = 'Next start.'
        Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' } }
    [pscustomobject]@{ Gen = $true; Key = 'MemorySaver'; Env = 'LARP_MEMORY_SAVER'; F10 = 'memory_saver'
        Title = 'Memory saver'
        Help = 'Idle copies held in the PC''s memory are let go after 5 seconds instead of 10.'
        Default = 'On'; Off = 'choose Off, or LARP_MEMORY_SAVER=0'; When = 'Next start.'
        Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' } }
    [pscustomobject]@{ Gen = $true; Key = 'ResidencyPriority'; Env = 'LARP_RESIDENCY_PRIORITY'; F10 = 'residency_priority'
        Title = 'Video memory priorities'
        Help = 'Render targets and depth buffers stay resident ahead of streamed textures and staging memory when the card runs short.'
        Default = 'On'; Off = 'choose Off, or LARP_RESIDENCY_PRIORITY=0'; When = 'Next start.'
        Map = [ordered]@{ 'F10 / default' = $null; 'On' = '1'; 'Off' = '0' } }
)
$script:KurodmentMap = @($script:KurodmentMap) + @($script:KurodmentExtra)
# The rows that were once drawn by hand in the window: their text now lives here (Title, Help, When come from the old
# panels); with Gen they are built like the rows above. Default / Off say where to look and how to switch off.
$script:KurodmentRowInfo = @{
    IndirectWait = @{ Title = 'Indirect wait'; Help = 'Indirect draws wait for their pipelines: no device-removed.'; When = 'Live in F10.' }
    SkipEmptyLists = @{ Title = 'Skip empty lists'; Help = 'Lists that hold nothing are not sent to the GPU.'; When = 'Live in F10.' }
    CompileAsync = @{ Title = 'Async pipeline compile'; Help = 'A draw whose pipeline is not made yet is skipped.'; When = 'Live in F10.' }
    PipelineWaitMs = @{ Title = 'Pipeline wait budget'; Help = 'Per-frame wait for pipelines in ms; Off = unlimited.'; When = 'Live in F10.' }
    EvenPacing = @{ Title = 'Even frame pacing'; Help = 'Frames begin at least one interval apart.'; When = 'Live in F10.' }
    SlNeutralCamera = @{ Title = 'Frame gen camera'; Help = 'DLSS frame generation leaves the camera''s motion to the motion vectors (less edge ghosting?).'; When = 'Live in F10.' }
    PlacedPadding = @{ Title = 'Placed view padding'; Help = 'Keeps memory flat in long sessions.'; When = 'Next start.' }
    HostFloat = @{ Title = 'NVIDIA float forms'; Help = 'No measurement upstream; off.'; When = 'Next start AND a new precompile: the translated shaders change.' }
    ChildGuard = @{ Title = 'Child entity guard'; Help = 'On by default; turn off if something misbehaves.'; When = 'Next start.' }
    TiledShadows = @{ Title = 'Tiled shadow form'; Help = 'Pairs: no blocks in local-light shadows. Precompile after a change.'; When = 'Next start.' }
}
foreach ($m in $script:KurodmentMap) {
    if ($script:KurodmentRowInfo.ContainsKey($m.Key)) {
        $i = $script:KurodmentRowInfo[$m.Key]
        Add-Member -InputObject $m -NotePropertyName Gen -NotePropertyValue $true -Force
        Add-Member -InputObject $m -NotePropertyName Title -NotePropertyValue $i.Title -Force
        Add-Member -InputObject $m -NotePropertyName Help -NotePropertyValue $i.Help -Force
        Add-Member -InputObject $m -NotePropertyName When -NotePropertyValue $i.When -Force
        Add-Member -InputObject $m -NotePropertyName Default -NotePropertyValue 'the build''s default: see the row in F10 > Kurodment Test' -Force
        Add-Member -InputObject $m -NotePropertyName Off -NotePropertyValue 'choose Off (or set the variable to 0)' -Force
    }
}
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
