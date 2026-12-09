# Kurodment launcher. Its look is Thanos-Larp's launcher (GPL-3.0); the settings, their LARP_* variables and the
# run are Kurodment's (LAUNCHER-MAP.md). Without parameters it opens the window; the other modes are what the window
# starts (and bench.ps1): -Run plays, -Precompile precompiles, both with no window of their own.
param([switch]$SelfTest, [switch]$Run, [switch]$Precompile, [switch]$Report, [switch]$Intro, [string]$Console = '')
$ErrorActionPreference = 'Stop'
# The launcher has no console window (Kurodment.cmd closes its own): an error goes to a file and, in the window
# mode, to a message box, so it is never silent.
trap {
    try {
        $d = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs'
        New-Item -ItemType Directory -Force $d | Out-Null
        [IO.File]::AppendAllText((Join-Path $d 'launcher-error.txt'), "$(Get-Date -Format s) $($_.Exception.Message)`r`n$($_.ScriptStackTrace)`r`n")
    } catch { }
    if (-not ($Run -or $Precompile -or $SelfTest)) {
        try { Add-Type -AssemblyName PresentationFramework; [void][Windows.MessageBox]::Show("The launcher stopped: $($_.Exception.Message)`n`nDetails: logs\launcher-error.txt", 'Kurodment', 'OK', 'Error') } catch { }
    }
    exit 1
}

$BinDir  = $PSScriptRoot
$RootDir = Split-Path -Parent $BinDir
$ExePath = Join-Path $BinDir 'Kurodment.exe'
$IniPath = Join-Path $RootDir 'Kurodment.ini'
$IcoPath = Join-Path $RootDir 'Kurodment.ico'
$Self    = $PSCommandPath

. (Join-Path $BinDir 'Kurodment Cache.ps1')

# The values of the player's earlier options.ini are the defaults (frame rate 40, passthrough on, the add-ons owned,
# diag on, Series S, intro skipped); the four old extra_env switches are rows of 03 now.
$GameDirTxt = Join-Path $RootDir 'game-dir.txt'
$Defaults = [ordered]@{
    GameDir          = $(if (Test-Path -LiteralPath $GameDirTxt) { ([IO.File]::ReadAllText($GameDirTxt)).Trim([char]0xFEFF, ' ', "`r", "`n") } else { '' })
    CacheDir         = (Join-Path $RootDir 'cache')
    Console          = 'Series S'
    Intro            = 'Skip'
    FrameRate        = '40'
    Precompile       = 'Auto'
    PrecompileScope  = 'Every Game Shader'
    PipelinePreload  = 'Drawn (normal)'
    MfgUnlock        = 'Off'
    StreamBudget     = 'default'
    CardBudget       = 'default'
    DspPassthrough   = 'On'
    OwnedAddons      = '9PN4LLBR8RCH,9PLVSSH8849X'
    IndirectWait     = 'F10 / default'
    SkipEmptyLists   = 'F10 / default'
    CompileAsync     = 'F10 / default'
    PipelineWaitMs   = 'F10 / default'
    EvenPacing       = 'F10 / default'
    SlNeutralCamera  = 'F10 / default'
    PlacedPadding    = 'F10 / default'
    TiledShadows     = 'Pairs'
    PicResolution    = 'Game default'
    PicUpscaler      = 'Game default'
    PicUpscalerMode  = 'Game default'
    PicSharpening    = 'Game default'
    PicFrameGeneration = 'Game default'
    PicFrameGenerator = 'Game default'
    PicReflex        = 'Game default'
    PicExposure      = 'Game default'
    PicTextureDetail = 'Game default'
    HostFloat        = 'F10 / default'
    ChildGuard       = 'F10 / default'
    Diag             = 'Off'
    PerfLog          = 'Off'
    LogDetail        = 'Key lines'
    Traffic          = 'Off'
    Report           = 'On'
    ExtraEnv         = ''
}

function Load-KurodmentSettings {
    $s = [ordered]@{}
    foreach ($k in $Defaults.Keys) { $s[$k] = $Defaults[$k] }
    if (Test-Path -LiteralPath $IniPath) {
        foreach ($line in (Get-Content -LiteralPath $IniPath -ErrorAction SilentlyContinue)) {
            if ($line -match '^([A-Za-z0-9_]+)=(.*)$') {
                $k = $Matches[1]; $v = $Matches[2].Trim()
                if ($s.Contains($k) -and ($v -ne '' -or $k -in 'ExtraEnv', 'OwnedAddons')) { $s[$k] = $v }
            }
        }
    }
    if (-not $s.CacheDir) { $s.CacheDir = Join-Path $RootDir 'cache' }
    return $s
}

function Save-KurodmentSettings {
    param([hashtable]$Settings)
    $lines = foreach ($k in $Settings.Keys) { "$k=$($Settings[$k])" }
    $lines | Set-Content -LiteralPath $IniPath -Encoding UTF8
}

$Settings = Load-KurodmentSettings

# What the combos offer: the setting's key and its items (the first is shown when the file has nothing valid).
$ComboDefs = [ordered]@{
    CmbConsole         = @{ K = 'Console';         I = @('Series S', 'Series X') }
    CmbIntro           = @{ K = 'Intro';           I = @('Skip', 'Play') }
    CmbFrameRate       = @{ K = 'FrameRate';       I = @('30', '40', '60') }
    CmbPrecompile      = @{ K = 'Precompile';      I = @('Auto', 'Off') }
    CmbPrecompileScope = @{ K = 'PrecompileScope'; I = @('Game shader files (as before)', 'Every Game Shader', 'Played Pipelines Only') }
    CmbPipelinePreload = @{ K = 'PipelinePreload'; I = @($script:KurodmentMap | Where-Object Key -eq 'PipelinePreload' | ForEach-Object { $_.Map.Keys }) }
    CmbMfgUnlock       = @{ K = 'MfgUnlock';       I = @('Off', 'On') }
    CmbDsp             = @{ K = 'DspPassthrough';  I = @('On', 'Off') }
    CmbReport          = @{ K = 'Report';          I = @('On', 'Off') }
    CmbDiag            = @{ K = 'Diag';            I = @('On', 'Off') }
    CmbPerfLog         = @{ K = 'PerfLog';         I = @('Off', 'On', 'Full') }
    CmbTraffic         = @{ K = 'Traffic';         I = @('Off', 'On') }
    CmbLogDetail       = @{ K = 'LogDetail';       I = @('Key lines', 'Everything') }
}
foreach ($m in $script:KurodmentMap) {
    if ($m.F10 -or $m.Pic) { $ComboDefs["Cmb$($m.Key)"] = @{ K = $m.Key; I = @($m.Map.Keys) } }
}
$TextDefs = [ordered]@{
    TxtGameDir = 'GameDir'; TxtCacheDir = 'CacheDir'; TxtStreamBudget = 'StreamBudget'; TxtCardBudget = 'CardBudget'
    TxtOwned = 'OwnedAddons'; TxtExtraEnv = 'ExtraEnv'
}

function Test-KurodmentBudget([string]$v) { return ($v -match '^(default|[1-9][0-9]{0,6})$') }

# ---------------------------------------------------------------------------------------------------------------
# Headless modes (no window): what LAUNCH GAME and PRECOMPILE PIPELINES start.
# ---------------------------------------------------------------------------------------------------------------
function Set-KurodmentEnvironment {
    param($Spec)
    Get-ChildItem env: | Where-Object Name -like 'LARP_*' | ForEach-Object { Remove-Item "env:$($_.Name)" }
    foreach ($k in $Spec.Env.Keys) { Set-Item "env:$k" ([string]$Spec.Env[$k]) }
    # bench.ps1's scripted pad input survives the reset above.
    if ($env:KURO_INPUT_SCRIPT) { $env:LARP_INPUT_SCRIPT = $env:KURO_INPUT_SCRIPT }
}

function Get-KurodmentSources {
    param([string]$GameDir)
    @('shaders.rpf', 'game_scarlett_master.exe', 'XboxBvhBuilder.dll', 'amd_fidelityfx_upscaler_xbox.dll') |
        ForEach-Object { Join-Path $GameDir $_ } | Where-Object { Test-Path -LiteralPath $_ }
}

# `Kurodment.exe precompile ...` with the game's own LARP_* values. $IfNeeded: only when something changed.
function Invoke-KurodmentPrecompile {
    param([hashtable]$S, $Title, [switch]$IfNeeded)
    $spec = Get-KurodmentLaunchSpec -Settings $S -RootDir $RootDir -BinDir $BinDir
    $spec = Add-KurodmentF10Env -Spec $spec -RootDir $RootDir -TitleId $Title.TitleId
    $a = @('precompile')
    switch ($S.PrecompileScope) {
        'Every Game Shader'      { $spec.Env['LARP_PIPELINE_BUILD_ALL'] = '1'; $a += $S.GameDir }
        'Played Pipelines Only'  { $a += '--used-only' }
        default                  { $a += @(Get-KurodmentSources $S.GameDir) }
    }
    if ($IfNeeded) { $a += '--if-needed' }
    Set-KurodmentEnvironment $spec
    New-Item -ItemType Directory -Force -Path $S.CacheDir, (Join-Path $RootDir 'data') | Out-Null
    Set-Location $RootDir
    Write-Host "Kurodment precompile ($($S.PrecompileScope)): $($a -join ' ')"
    # The program's own output goes to the window (Out-Host), not into what this function returns: only the exit code does.
    $plog = Join-Path (Join-Path $RootDir 'logs') 'precompile.log'
    New-Item -ItemType Directory -Force -Path (Split-Path $plog) | Out-Null
    [IO.File]::WriteAllText($plog, '')
    & $ExePath @a | ForEach-Object { $line = [string]$_; try { [IO.File]::AppendAllText($plog, $line + "`r`n") } catch { }; $line } | Out-Host
    $code = $LASTEXITCODE
    return [int]$code
}

function Invoke-KurodmentRun {
    param([hashtable]$S)
    $title = Read-KurodmentTitleInfo $S.GameDir
    if (-not $title -or -not (Test-Path -LiteralPath (Join-Path $S.GameDir $title.Exe))) { throw "no game at $($S.GameDir): pick the game folder in the launcher" }
    if ($S.Precompile -eq 'Auto') {
        $code = [int](Invoke-KurodmentPrecompile -S $S -Title $title -IfNeeded | Select-Object -Last 1)
        if ($code -ne 0) { Write-Host "precompile ended with code $code (the game makes what is missing itself)" }
    }
    $spec = Get-KurodmentLaunchSpec -Settings $S -RootDir $RootDir -BinDir $BinDir
    Set-KurodmentEnvironment $spec
    $logs = Join-Path $RootDir 'logs'
    New-Item -ItemType Directory -Force -Path $S.CacheDir, (Join-Path $RootDir 'data'), $logs | Out-Null
    Set-Location $RootDir
    $log = Join-Path $logs 'play.log'
    $argsList = @('run', "`"$(Join-Path $S.GameDir $title.Exe)`"", '--execute')
    $series = if ($Console) { $Console } elseif ($S.Console -eq 'Series S') { 'series-s' } else { '' }
    if ($series -eq 'series-s') { $argsList += @('--console', 'series-s') }
    if ($S.StreamBudget -ne 'default' -and (Test-KurodmentBudget $S.StreamBudget)) { $argsList += @('--stream-budget', $S.StreamBudget) }
    if ($S.CardBudget -ne 'default' -and (Test-KurodmentBudget $S.CardBudget)) { $argsList += @('--card-budget', $S.CardBudget) }
    $argsList += '--'
    if ($S.Intro -ne 'Play' -and -not $Intro) { $argsList += '-skipToIIS' }
    Write-Host "game: $($S.GameDir), console: $(if ($series) { $series } else { 'series-x' }), log: $log"
    $p = Start-Process -FilePath $ExePath -ArgumentList $argsList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    if ($S.Traffic -eq 'On' -and (Test-Path -LiteralPath (Join-Path $BinDir 'traffic.ps1'))) {
        Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $BinDir 'traffic.ps1')`"", '-ProcessId', $p.Id | Out-Null
    }
    $p.WaitForExit()
    if (Test-Path "$log.err") { Get-Content "$log.err" | Add-Content $log; Remove-Item -LiteralPath "$log.err" }
    Write-Host "exit $($p.ExitCode)"
    return $p.ExitCode
}

if ($Precompile) {
    $S = Load-KurodmentSettings
    $title = Read-KurodmentTitleInfo $S.GameDir
    if (-not $title) { Write-Host "Pick the game folder in the launcher first."; Read-Host 'Enter to close'; exit 1 }
    $host.UI.RawUI.WindowTitle = 'Kurodment - precompile'
    $code = [int](Invoke-KurodmentPrecompile -S $S -Title $title | Select-Object -Last 1)
    Write-Host ''
    Read-Host "[Kurodment] precompile ended with code $code. Press Enter to close"
    exit $code
}
if ($Run) {
    $S = Load-KurodmentSettings
    $code = Invoke-KurodmentRun -S $S
    # What series-s.cmd did after a play: the reports (logs\fps-history.csv gets a line).
    if ($Report) {
        $out = Join-Path (Join-Path $RootDir 'logs') ("report-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
        foreach ($r in 'fps-report.ps1', 'ab-report.ps1', 'diag-report.ps1') {
            $f = Join-Path $BinDir $r
            if (Test-Path -LiteralPath $f) { try { & $f *>&1 | Out-File -LiteralPath $out -Append -Encoding UTF8 } catch { "$r failed: $($_.Exception.Message)" | Out-File -LiteralPath $out -Append } }
        }
    }
    exit $code
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
$Hw = Get-KurodmentHardwareCached $RootDir

[xml]$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Kurodment" Width="1040" Height="920" MinWidth="880" MinHeight="600"
        WindowStartupLocation="CenterScreen" Background="#F3F3F3" FontFamily="Segoe UI" FontSize="13"
        UseLayoutRounding="True" SnapsToDevicePixels="True" TextOptions.TextFormattingMode="Ideal">
  <Window.Resources>
    <SolidColorBrush x:Key="Ink" Color="#1F1F1F"/>
    <SolidColorBrush x:Key="Muted" Color="#616161"/>
    <SolidColorBrush x:Key="Faint" Color="#8A8A8A"/>
    <SolidColorBrush x:Key="Line" Color="#E0E0E0"/>
    <SolidColorBrush x:Key="LineStrong" Color="#C8C8C8"/>
    <SolidColorBrush x:Key="Accent" Color="#0F6CBD"/>
    <SolidColorBrush x:Key="AccentHover" Color="#115EA3"/>
    <SolidColorBrush x:Key="AccentDown" Color="#0C3B5E"/>

    <Style x:Key="PageTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="22"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Margin" Value="0,0,0,16"/>
    </Style>
    <Style x:Key="CardTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Margin" Value="0,0,0,12"/>
    </Style>
    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="Foreground" Value="{StaticResource Faint}"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Desc" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="Margin" Value="0,0,0,10"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Value" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Margin" Value="0,0,0,10"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Ok" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#107C10"/>
      <Setter Property="Margin" Value="0,8,0,0"/>
    </Style>
    <Style x:Key="Warn" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#9D5D00"/>
      <Setter Property="Margin" Value="0,0,0,10"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="{StaticResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="6"/>
      <Setter Property="Padding" Value="20,16,20,10"/>
      <Setter Property="Margin" Value="0,0,0,14"/>
    </Style>

    <Style x:Key="Secondary" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Padding" Value="14,0"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="White" BorderBrush="{StaticResource LineStrong}" BorderThickness="1" CornerRadius="4" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#F5F5F5"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Background" Value="#EBEBEB"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="18,0"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{StaticResource Accent}" CornerRadius="4" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="{StaticResource AccentHover}"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Background" Value="{StaticResource AccentDown}"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="NavBtn" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Margin" Value="0,0,0,2"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" Background="Transparent" CornerRadius="4" Padding="12,8">
              <ContentPresenter VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#E8E8E8"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#E0E0E0"/>
                <Setter Property="FontWeight" Value="SemiBold"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Padding" Value="8,5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="Bd" Background="White" BorderBrush="{StaticResource LineStrong}" BorderThickness="1" CornerRadius="4">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{StaticResource Accent}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="LogBox" TargetType="TextBox">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border Background="#FBFBFB" BorderBrush="{StaticResource LineStrong}" BorderThickness="1" CornerRadius="4">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Stretch"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ComboBoxItem">
      <Setter Property="Padding" Value="10,6"/>
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="Transparent" Padding="{TemplateBinding Padding}">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Bd" Property="Background" Value="#F0F0F0"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="Bd" Property="Background" Value="#E6F0FA"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="Tg" Focusable="False" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}" ClickMode="Press">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Bd" Background="White" BorderBrush="{StaticResource LineStrong}" BorderThickness="1" CornerRadius="4">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0" Data="M0,0 L4,4 L8,0" Stroke="#616161" StrokeThickness="1.4"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#F7F7F7"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Margin="10,0,28,0" VerticalAlignment="Center" HorizontalAlignment="Left"
                                Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
              <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" AllowsTransparency="True" Focusable="False" PopupAnimation="None">
                <Border Background="White" BorderBrush="{StaticResource LineStrong}" BorderThickness="1" CornerRadius="4" Margin="0,2,0,0"
                        MinWidth="{TemplateBinding ActualWidth}" MaxHeight="300">
                  <ScrollViewer><StackPanel IsItemsHost="True"/></ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.RowDefinitions>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <!-- Kept for the code that looks them up; the window uses the system title bar -->
    <Border x:Name="TitleBar" Visibility="Collapsed" Height="0" Width="0">
      <StackPanel Orientation="Horizontal">
        <Button x:Name="BtnMin"/>
        <Button x:Name="BtnClose"/>
      </StackPanel>
    </Border>

    <Grid Grid.Row="0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="210"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>

      <Border Grid.Column="0" Background="#FAFAFA" BorderBrush="{StaticResource Line}" BorderThickness="0,0,1,0">
        <DockPanel Margin="14,20,14,16">
          <StackPanel DockPanel.Dock="Bottom">
            <TextBlock Text="Cache" Style="{StaticResource Hint}" Margin="0"/>
            <TextBlock x:Name="SideCacheStats" Margin="0,2,0,8" TextWrapping="Wrap" Style="{StaticResource Value}" />
            <TextBlock Text="Engine" Style="{StaticResource Hint}" Margin="0,4,0,0"/>
            <TextBlock x:Name="SideEngineStatus" Margin="0,2,0,0" Style="{StaticResource Ok}" />
          </StackPanel>
          <StackPanel>
            <TextBlock Text="Kurodment" FontSize="20" FontWeight="SemiBold" Foreground="{StaticResource Ink}" Margin="12,0,0,2"/>
            <StackPanel Margin="12,0,0,18"><TextBlock x:Name="HdrHwLabel" Margin="0,0,18,0" VerticalAlignment="Center" Style="{StaticResource Desc}" /></StackPanel>
            <RadioButton x:Name="NavCore" Content="Launch" Style="{StaticResource NavBtn}" IsChecked="True"/>
            <RadioButton x:Name="NavNv" Content="NVIDIA and display" Style="{StaticResource NavBtn}"/>
            <RadioButton x:Name="NavTest" Content="Switches" Style="{StaticResource NavBtn}"/>
            <RadioButton x:Name="NavCache" Content="Cache" Style="{StaticResource NavBtn}"/>
            <RadioButton x:Name="NavTools" Content="Tools" Style="{StaticResource NavBtn}"/>
          </StackPanel>
        </DockPanel>
      </Border>

      <Grid Grid.Column="1">
        <ScrollViewer VerticalScrollBarVisibility="Auto" x:Name="PageCore"><StackPanel Margin="28,24,28,24"><TextBlock Text="Launch" Style="{StaticResource PageTitle}" /><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Paths" /><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Game folder (the one with game_scarlett_master.exe)" /><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*" /><ColumnDefinition Width="Auto" /></Grid.ColumnDefinitions><TextBox x:Name="TxtGameDir" /><Button x:Name="BtnBrowseGame" Style="{StaticResource Secondary}" Content="Browse..." Grid.Column="1" Margin="8,0,0,0" /></Grid><TextBlock x:Name="LblTitleDetected" Style="{StaticResource Ok}" /></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Run" /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Console the game sees" /><ComboBox x:Name="CmbConsole" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Series S: lighter, smoother on most PCs." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Intro video" /><ComboBox x:Name="CmbIntro" /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Frame rate the game aims for" /><ComboBox x:Name="CmbFrameRate" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="The title is 30; F10 can still cap it." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Precompile before each play" /><ComboBox x:Name="CmbPrecompile" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Auto: only when something changed." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Precompile scope" /><ComboBox x:Name="CmbPrecompileScope" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="PRECOMPILE PIPELINES button and Auto." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Pipelines made at the start" /><ComboBox x:Name="CmbPipelinePreload" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Drawn: those drawn in earlier runs." /></StackPanel></UniformGrid></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Recommended for this PC" /><TextBlock x:Name="LblRecommended" Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" /><WrapPanel><Button x:Name="BtnRecommended" Style="{StaticResource Secondary}" Content="Apply recommended settings" Margin="0,0,8,8" /></WrapPanel></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Summary" /><TextBlock x:Name="LblLaunchSummary" Margin="0,0,0,14" TextWrapping="Wrap" Style="{StaticResource Value}" /><TextBlock x:Name="LblFirstStart" Margin="0,0,0,12" TextWrapping="Wrap" Style="{StaticResource Warn}" /><WrapPanel Margin="0,4,0,0"><Button x:Name="BtnLaunch" Style="{StaticResource Primary}" Content="Launch game" Margin="0,0,8,8" Width="150" Height="38" /><Button x:Name="BtnPrecompileCore" Style="{StaticResource Secondary}" Content="Precompile pipelines" Margin="0,0,8,8" /><Button x:Name="BtnSaveCore" Style="{StaticResource Secondary}" Content="Save settings" Margin="0,0,8,8" /><Button x:Name="BtnOpenLogsCore" Style="{StaticResource Secondary}" Content="Open logs folder" Margin="0,0,8,8" /></WrapPanel></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*" /><ColumnDefinition Width="Auto" /></Grid.ColumnDefinitions><TextBlock Style="{StaticResource CardTitle}" Text="Game log" /><ComboBox x:Name="CmbLogDetail" Grid.Column="1" Width="150" /></Grid><TextBlock x:Name="LblGameStatus" Margin="0,0,0,8" TextWrapping="Wrap" Style="{StaticResource Value}" Text="Press Launch game: the start, the pipelines and the shaders show here." /><TextBox x:Name="TxtGameLog" Style="{StaticResource LogBox}" IsReadOnly="True" Height="260" FontFamily="Consolas" FontSize="11" TextWrapping="NoWrap" AcceptsReturn="True" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" /></StackPanel></Border></StackPanel></ScrollViewer><ScrollViewer VerticalScrollBarVisibility="Auto" x:Name="PageNv" Visibility="Collapsed"><StackPanel Margin="28,24,28,24"><TextBlock Text="NVIDIA and display" Style="{StaticResource PageTitle}" /><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Picture (set at start; Game default leaves it to the game's F10 menu)" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="A choice here is sent to the game as a launcher variable and wins over the same row in F10 and over the saved value in settings.ini (which the launcher never writes). Leave a row at Game default to set it in the game instead." /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Resolution" /><ComboBox x:Name="CmbPicResolution" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="The output size the game renders to (set once, at start). 1080p fits a 1080p screen." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Upscaler" /><ComboBox x:Name="CmbPicUpscaler" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="What upscales the picture. Off is the title's own. Needs a restart of the game." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="DLSS mode" /><ComboBox x:Name="CmbPicUpscalerMode" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="DLAA draws at the full output size and only cleans the edges: sharpest, heaviest. The others draw smaller and upscale." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Sharpening" /><ComboBox x:Name="CmbPicSharpening" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Sharpening of the upscaled picture." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Frame generation" /><ComboBox x:Name="CmbPicFrameGeneration" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Pictures made between the game's frames. Needs DLSS or DLAA. 3x and up: RTX 50 (or the MFG row on RTX 40)." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Frame generator" /><ComboBox x:Name="CmbPicFrameGenerator" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="NVIDIA DLSS frame generation." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="NVIDIA Reflex" /><ComboBox x:Name="CmbPicReflex" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Starts each game tick as late as the card allows. Boost holds the highest clock." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Exposure (EV)" /><ComboBox x:Name="CmbPicExposure" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Brightness offset of the finished picture." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Texture detail" /><ComboBox x:Name="CmbPicTextureDetail" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Coarser streamed textures take about a quarter of the card memory per level." /></StackPanel></UniformGrid></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="DLSS, frame generation and Reflex" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="Upscaler, quality, sharpening, frame generation (2x to 4x), Reflex and the frame cap are set in the game, in the F10 menu (Picture page), and kept in data\...\settings.ini: the same values as before, nothing is overwritten here. DLSS frame generation always goes through NVIDIA Streamline (bin\streamline); the files are found by the launcher." /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Multi frame generation on RTX 40" /><ComboBox x:Name="CmbMfgUnlock" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="On: 3x and up with DLSS on RTX 40 cards (NVIDIA model and Streamline changed in memory only). Not needed on RTX 50." /></StackPanel></UniformGrid></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Memory and licences" /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Streamed texture budget (MB)" /><TextBox x:Name="TxtStreamBudget" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="default, or a number as 2000 (lower only)." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Card memory budget (MB)" /><TextBox x:Name="TxtCardBudget" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="default, or about 2/3 of the VRAM if Committed climbs." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Audio DSP passthrough" /><ComboBox x:Name="CmbDsp" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="On: audio through the DSP blocks the layer cannot compute passes instead of silence." /></StackPanel></UniformGrid><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Add-ons you own (store ids, comma separated)" /><TextBox x:Name="TxtOwned" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Leave out any you do not own." /></StackPanel></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="NVIDIA driver profile" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="Kurodment.exe needs NVIDIA's shader heap setting in its driver profile, once (without it ray tracing can crash the game). Windows asks for administrator rights." /><WrapPanel Margin="0,4,0,0"><Button x:Name="BtnShaderHeap" Style="{StaticResource Secondary}" Content="Set shader heap (admin)" Margin="0,0,8,8" /><TextBlock x:Name="LblShaderHeap" Margin="0,0,0,8" VerticalAlignment="Center" Style="{StaticResource Desc}" /></WrapPanel></StackPanel></Border></StackPanel></ScrollViewer><ScrollViewer VerticalScrollBarVisibility="Auto" x:Name="PageTest" Visibility="Collapsed"><StackPanel Margin="28,24,28,24"><TextBlock Text="Switches" Style="{StaticResource PageTitle}" /><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Switches (also in the game: F10, Kurodment Test page)" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="Each row is also a row of the F10 menu, which changes it while the game runs. Here &quot;F10 / default&quot; leaves it to F10 (and to the build's default). A value chosen here is the starting value; a value other than default chosen in F10 wins over it. See TEST-LISTESI.md." /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Skip empty lists  (LARP_SKIP_EMPTY_LISTS)" /><ComboBox x:Name="CmbSkipEmptyLists" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. Lists that hold nothing are not sent to the GPU." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Async pipeline compile  (LARP_COMPILE_ASYNC)" /><ComboBox x:Name="CmbCompileAsync" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. A draw whose pipeline is not made yet is skipped." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Pipeline wait budget  (LARP_PIPELINE_WAIT_MS)" /><ComboBox x:Name="CmbPipelineWaitMs" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. Per-frame wait for pipelines in ms; Off = unlimited." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Even frame pacing  (LARP_EVEN_PACING)" /><ComboBox x:Name="CmbEvenPacing" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. Frames begin at least one interval apart." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Frame gen camera  (LARP_SL_NEUTRAL_CAMERA)" /><ComboBox x:Name="CmbSlNeutralCamera" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. DLSS frame generation leaves the camera's motion to the motion vectors (less edge ghosting?)." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Indirect wait  (LARP_INDIRECT_WAIT)" /><ComboBox x:Name="CmbIndirectWait" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Live in F10. Indirect draws wait for their pipelines: no device-removed." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Placed view padding  (LARP_PLACED_PADDING)" /><ComboBox x:Name="CmbPlacedPadding" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Next start. Keeps memory flat in long sessions." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="NVIDIA float forms  (LARP_HOST_FLOAT)" /><ComboBox x:Name="CmbHostFloat" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Next start AND a new precompile: the translated shaders change. No measurement upstream; off." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Child entity guard  (LARP_CHILD_GUARD)" /><ComboBox x:Name="CmbChildGuard" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Next start. On by default; turn off if something misbehaves." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Tiled shadow form  (LARP_TILED_SHADOWS)" /><ComboBox x:Name="CmbTiledShadows" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Next start. Pairs: no blocks in local-light shadows. Precompile after a change." /></StackPanel></UniformGrid></StackPanel></Border></StackPanel></ScrollViewer><ScrollViewer VerticalScrollBarVisibility="Auto" x:Name="PageCache" Visibility="Collapsed"><StackPanel Margin="28,24,28,24"><TextBlock Text="Cache" Style="{StaticResource PageTitle}" /><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Shader and pipeline cache" /><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Cache folder" /><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*" /><ColumnDefinition Width="Auto" /><ColumnDefinition Width="Auto" /></Grid.ColumnDefinitions><TextBox x:Name="TxtCacheDir" /><Button x:Name="BtnBrowseCache" Style="{StaticResource Secondary}" Content="Browse..." Grid.Column="1" Margin="8,0,0,0" /><Button x:Name="BtnOpenCache" Style="{StaticResource Secondary}" Content="Open" Grid.Column="2" Margin="8,0,0,0" /></Grid><TextBlock x:Name="LblCacheStats" Margin="0,0,0,10" Style="{StaticResource Value}" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="The cache is Kurodment's own: translated shaders, pipelines, the DirectStorage cache. It is never repaired or rewritten by the launcher. When the translation changes (a new build, a changed Tiled shadow form) the next PRECOMPILE PIPELINES makes the new ones; old ones stay until you delete the folder." /><WrapPanel Margin="0,4,0,0"><Button x:Name="BtnRefreshCache" Style="{StaticResource Secondary}" Content="Scan" Margin="0,0,8,8" /><Button x:Name="BtnPrecompileMgr" Style="{StaticResource Secondary}" Content="Precompile pipelines" Margin="0,0,8,8" /></WrapPanel></StackPanel></Border></StackPanel></ScrollViewer><ScrollViewer VerticalScrollBarVisibility="Auto" x:Name="PageTools" Visibility="Collapsed"><StackPanel Margin="28,24,28,24"><TextBlock Text="Tools" Style="{StaticResource PageTitle}" /><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="After a run" /><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Write reports after the game" /><ComboBox x:Name="CmbReport" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="fps-report, ab-report, diag-report (as series-s did)." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Measure the run (diag)" /><ComboBox x:Name="CmbDiag" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="CPU sampler minute 2-12, card time by pass." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Timing reports in the log" /><ComboBox x:Name="CmbPerfLog" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="Off, On, Full (card time by pass too)." /></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Record memory traffic" /><ComboBox x:Name="CmbTraffic" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="On: while you play, a light sampler writes the card, PCIe, disk and processor use once a second to logs\traffic-*.csv and traffic-last.txt." /></StackPanel></UniformGrid><StackPanel Margin="0,0,12,12"><TextBlock Margin="0,0,0,4" Style="{StaticResource Label}" Text="Extra switches  NAME=value,NAME=value  (only LARP_*)" /><TextBox x:Name="TxtExtraEnv" /><TextBlock Margin="0,3,0,0" TextWrapping="Wrap" Style="{StaticResource Hint}" Text="They win over every row. The four old extra_env values are rows of 03 now." /></StackPanel></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Measure and report" /><TextBlock Margin="0,0,0,10" TextWrapping="Wrap" Style="{StaticResource Desc}" Text="Starts the game by itself, presses through the menus, measures 90 seconds in the world and writes the result to logs\fps-history.csv. It takes over the screen for about 4 minutes. Asked before it starts." /><WrapPanel Margin="0,4,0,0"><Button x:Name="BtnBench" Style="{StaticResource Secondary}" Content="Run bench (about 4 min)" Margin="0,0,8,8" /><Button x:Name="BtnFpsReport" Style="{StaticResource Secondary}" Content="FPS report" Margin="0,0,8,8" /><Button x:Name="BtnAbReport" Style="{StaticResource Secondary}" Content="A/B report" Margin="0,0,8,8" /><Button x:Name="BtnDiagReport" Style="{StaticResource Secondary}" Content="Diagnostics report" Margin="0,0,8,8" /></WrapPanel></StackPanel></Border><Border Style="{StaticResource Card}"><StackPanel><TextBlock Style="{StaticResource CardTitle}" Text="Folders and logs" /><WrapPanel Margin="0,4,0,0"><Button x:Name="BtnOpenLogs" Style="{StaticResource Secondary}" Content="Open logs" Margin="0,0,8,8" /><Button x:Name="BtnOpenData" Style="{StaticResource Secondary}" Content="Open saves and data" Margin="0,0,8,8" /><Button x:Name="BtnOpenRoot" Style="{StaticResource Secondary}" Content="Open install folder" Margin="0,0,8,8" /><Button x:Name="BtnZipLogs" Style="{StaticResource Secondary}" Content="Zip logs for a report" Margin="0,0,8,8" /></WrapPanel></StackPanel></Border></StackPanel></ScrollViewer>
      </Grid>
    </Grid>

    <Border Grid.Row="1" Background="#FAFAFA" BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Padding="16,6">
      <DockPanel>
        <TextBlock x:Name="FooterRight" VerticalAlignment="Center" DockPanel.Dock="Right" Style="{StaticResource Hint}" />
        <TextBlock x:Name="FooterLeft" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Style="{StaticResource Hint}" />
      </DockPanel>
    </Border>
  </Grid>
</Window>

'@

$Reader = New-Object System.Xml.XmlNodeReader $Xaml
$Win    = [Windows.Markup.XamlReader]::Load($Reader)
$wa = [Windows.SystemParameters]::WorkArea
if ($Win.Height -gt $wa.Height - 24) { $Win.Height = [Math]::Max($Win.MinHeight, $wa.Height - 24) }
if ($Win.Width -gt $wa.Width - 24) { $Win.Width = [Math]::Max($Win.MinWidth, $wa.Width - 24) }
if (Test-Path -LiteralPath $IcoPath) {
    try { $Win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($IcoPath)) } catch { }
}
function Find($name) { $Win.FindName($name) }

$Ui = @{}
$names = @('TitleBar','HdrHwLabel','BtnMin','BtnClose','NavCore','NavNv','NavTest','NavCache','NavTools','SideCacheStats','SideEngineStatus',
    'PageCore','PageNv','PageTest','PageCache','PageTools','BtnBrowseGame','LblTitleDetected','LblLaunchSummary','LblFirstStart',
    'BtnLaunch','BtnPrecompileCore','BtnSaveCore','TxtGameLog','LblGameStatus','BtnRecommended','LblRecommended','BtnOpenLogsCore','BtnShaderHeap','LblShaderHeap',
    'BtnBrowseCache','BtnOpenCache','LblCacheStats','BtnRefreshCache','BtnPrecompileMgr',
    'BtnBench','BtnFpsReport','BtnAbReport','BtnDiagReport','BtnOpenLogs','BtnOpenData','BtnOpenRoot','BtnZipLogs',
    'FooterLeft','FooterRight') + @($ComboDefs.Keys) + @($TextDefs.Keys)
foreach ($n in $names) { $Ui[$n] = Find $n; if (-not $Ui[$n]) { throw "launcher window has no control $n" } }

$script:ApplyingUi = $false
function Set-Combo {
    param($Combo, [string[]]$Items, [string]$Value)
    $Combo.Items.Clear()
    foreach ($it in $Items) { [void]$Combo.Items.Add($it) }
    $idx = [Array]::IndexOf($Items, $Value)
    $Combo.SelectedIndex = if ($idx -ge 0) { $idx } else { 0 }
}

function Apply-UiFromSettings {
    $script:ApplyingUi = $true
    try {
        foreach ($n in $ComboDefs.Keys) { Set-Combo $Ui[$n] $ComboDefs[$n].I ([string]$Settings[$ComboDefs[$n].K]) }
        foreach ($n in $TextDefs.Keys) { $Ui[$n].Text = [string]$Settings[$TextDefs[$n]] }
    } finally { $script:ApplyingUi = $false }
}

function Pull-UiToSettings {
    if ($script:ApplyingUi) { return }
    foreach ($n in $ComboDefs.Keys) { if ($Ui[$n].SelectedItem) { $Settings[$ComboDefs[$n].K] = [string]$Ui[$n].SelectedItem } }
    foreach ($n in $TextDefs.Keys) { $Settings[$TextDefs[$n]] = $Ui[$n].Text.Trim() }
    foreach ($k in 'StreamBudget', 'CardBudget') { if (-not (Test-KurodmentBudget $Settings[$k])) { $Settings[$k] = 'default' } }
    if (-not $Settings.CacheDir) { $Settings.CacheDir = Join-Path $RootDir 'cache' }
}

function Save-AllConfig { Pull-UiToSettings; Save-KurodmentSettings $Settings }

function Show-Message([string]$Text, [string]$Icon = 'Information', [string]$Buttons = 'OK') {
    [Windows.MessageBox]::Show($Text, 'Kurodment', $Buttons, $Icon)
}

function Browse-Folder {
    param([string]$Description, [string]$Start)
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = $Description
    if ($Start -and (Test-Path -LiteralPath $Start)) { $d.SelectedPath = $Start }
    if ($d.ShowDialog() -eq 'OK') { return $d.SelectedPath }
    return $null
}

function Open-Folder([string]$Path) {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Start-Process explorer.exe "`"$Path`""
}

function Refresh-LaunchSummary {
    if ($script:ApplyingUi) { return }
    Pull-UiToSettings
    $spec = Get-KurodmentLaunchSpec -Settings $Settings -RootDir $RootDir -BinDir $BinDir
    $own = @('LARP_CACHE_DIR', 'LARP_DATA_DIR', 'LARP_DLSS_PATH', 'LARP_FSR_PATH', 'LARP_STREAMLINE_DIR', 'LARP_MNK_BINDINGS')
    $sw = @($spec.Env.Keys | Where-Object { $_ -notin $own } | ForEach-Object { "$($_ -replace '^LARP_','')=$($spec.Env[$_])" })
    $title = Read-KurodmentTitleInfo $Settings.GameDir
    $Ui.LblTitleDetected.Text = if ($title) { "Detected: $($title.Exe)   (saves: data\$($title.TitleId))" } else { 'No game found in this folder.' }
    $Ui.LblTitleDetected.Foreground = if ($title) { '#107C10' } else { '#C42B1C' }
    $Ui.LblLaunchSummary.Text = @(
        "Console: $($Settings.Console)   Frame rate: $($Settings.FrameRate)   Intro: $($Settings.Intro)",
        "Precompile before play: $($Settings.Precompile) ($($Settings.PrecompileScope))",
        "Switches: $($sw -join ', ')",
        "Not set here (left to F10 > Kurodment Test): the rows at 'F10 / default'."
    ) -join "`n"
}

# The cache scan runs on a thread of its own: the window never waits for 125,000 files. The result is kept for 30 s.
$script:CacheScan = $null; $script:CacheStats = $null; $script:CacheStatsDir = ''; $script:CacheScanAt = [datetime]::MinValue
$CacheTimer = New-Object Windows.Threading.DispatcherTimer
$CacheTimer.Interval = [TimeSpan]::FromMilliseconds(200)

function Show-CacheStats {
    $stats = $script:CacheStats
    if (-not $stats) { $Ui.LblCacheStats.Text = 'Cache: scanning...'; $Ui.SideCacheStats.Text = 'scanning...'; $Ui.LblFirstStart.Text = ''; return }
    $Ui.LblCacheStats.Text = "Cache: $($stats.Text)"
    $Ui.SideCacheStats.Text = $stats.Text
    $Ui.LblFirstStart.Text = if (-not $stats.Exists -or $stats.Files -lt 100) { "First start: press PRECOMPILE PIPELINES and wait until it ends, then LAUNCH GAME." } else { '' }
}

function Request-CacheScan([switch]$Force) {
    if ($script:CacheScan) { return }
    $dir = [string]$Settings.CacheDir
    if ($dir -ne $script:CacheStatsDir) { $Force = $true }
    if (-not $Force -and ((Get-Date) - $script:CacheScanAt).TotalSeconds -lt 30) { return }
    $helpers = Join-Path $BinDir 'Kurodment Cache.ps1'
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($helpers, $dir) . $helpers; Get-KurodmentCacheStats $dir }).AddArgument($helpers).AddArgument($dir)
    $script:CacheScan = @{ Ps = $ps; Handle = $ps.BeginInvoke(); Dir = $dir }
    if ($dir -ne $script:CacheStatsDir) { $script:CacheStats = $null }
    Show-CacheStats
    $CacheTimer.Start()
}

function Complete-CacheScan {
    $s = $script:CacheScan
    if ($s -and $s.Handle.IsCompleted) {
        $CacheTimer.Stop()
        $r = $null
        try { $r = $s.Ps.EndInvoke($s.Handle) | Select-Object -Last 1 } catch { }
        try { $s.Ps.Dispose() } catch { }
        $script:CacheScan = $null
        if ($r) { $script:CacheStats = $r; $script:CacheStatsDir = $s.Dir; $script:CacheScanAt = Get-Date }
        Show-CacheStats
    }
}
$CacheTimer.Add_Tick({ Complete-CacheScan })

function Refresh-AllStatus {
    Pull-UiToSettings
    Show-CacheStats
    Request-CacheScan
    $Ui.SideEngineStatus.Text = if (Test-Path -LiteralPath $ExePath) { 'bin\Kurodment.exe' } else { 'bin\Kurodment.exe is missing' }
    $Ui.HdrHwLabel.Text = "$($Hw.Gpu) $($Hw.VramGB) GB | $($Hw.Threads) threads | $($Hw.RamGB) GB RAM"
    $Ui.FooterLeft.Text = "$($Hw.Cpu)"
    Refresh-LaunchSummary
}

function Test-GameReady {
    $title = Read-KurodmentTitleInfo $Settings.GameDir
    if (-not $title -or -not (Test-Path -LiteralPath (Join-Path $Settings.GameDir $title.Exe))) {
        [void](Show-Message "Pick the game folder (the one with game_scarlett_master.exe)." 'Warning')
        return $false
    }
    if (-not (Test-Path -LiteralPath $ExePath)) { [void](Show-Message "bin\Kurodment.exe not found in $BinDir." 'Error'); return $false }
    return $true
}

# The Game log card: what the layer says while the title starts (precompile output, then play.log), read in slices on a
# timer, never all at once (play.log can be tens of MB). "Key lines" leaves out the lines that repeat every few seconds.
$script:LogState = @{ Start = $null; Pos = @{}; Replaced = 0; Pipes = ''; Ended = $null }
$LogFiles = @((Join-Path (Join-Path $RootDir 'logs') 'precompile.log'), (Join-Path (Join-Path $RootDir 'logs') 'play.log'))
$LogTimer = New-Object Windows.Threading.DispatcherTimer
$LogTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$LogAnsi = [regex]::new([string][char]27 + '\[[0-9;]*m')
$LogNoise = [regex]'shader replaced hash|copyslab|recguard|bufahead|recordside|haptics|adaptive triggers|prompts|mouselook'
$LogKey = [regex]'WARN|ERROR|pipeline|shader|precompile|Kurodment precompile|preload|blobs|cache|dstorage|device|swap chain|settings|gpu|dlss|reflex|meter|streamline|frame interval|world'

function Start-LogWatch {
    $st = $script:LogState
    $st.Start = Get-Date; $st.Pos = @{}; $st.Replaced = 0; $st.Pipes = ''; $st.Ended = $null
    $Ui.TxtGameLog.Clear()
    $Ui.LblGameStatus.Text = 'Starting...'
    $LogTimer.Start()
}

function Poll-GameLog {
    $st = $script:LogState
    if (-not $st.Start) { $LogTimer.Stop(); return }
    $everything = ([string]$Ui.CmbLogDetail.SelectedItem -eq 'Everything')
    $sb = New-Object Text.StringBuilder
    foreach ($f in $LogFiles) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $fi = New-Object IO.FileInfo $f
        if ($fi.LastWriteTime -lt $st.Start.AddSeconds(-3)) { continue }
        $pos = if ($st.Pos.ContainsKey($f)) { [long]$st.Pos[$f] } else { [long]0 }
        if ($fi.Length -lt $pos) { $pos = 0 }
        if ($fi.Length -eq $pos) { continue }
        $text = ''
        try {
            $fs = [IO.File]::Open($f, 'Open', 'Read', 'ReadWrite')
            try {
                $take = [int][math]::Min($fi.Length - $pos, 262144)
                [void]$fs.Seek($pos, 'Begin')
                $buf = New-Object byte[] $take
                $n = $fs.Read($buf, 0, $take)
                $text = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
                $cut = $text.LastIndexOf("`n")
                if ($cut -ge 0) { $text = $text.Substring(0, $cut + 1) }
                $st.Pos[$f] = $pos + [Text.Encoding]::UTF8.GetByteCount($text)
            } finally { $fs.Dispose() }
        } catch { continue }
        foreach ($l in ($text -split "`r?`n")) {
            $l = $l.Trim([char]0xFEFF)
            if (-not $l) { continue }
            $l = $LogAnsi.Replace($l, '')
            if ($l.Contains('shader replaced hash')) { $st.Replaced++ }
            if ($l -match 'pipelines=(\d+)') { $st.Pipes = $Matches[1] }
            if (-not $everything -and ($LogNoise.IsMatch($l) -or -not $LogKey.IsMatch($l))) { continue }
            [void]$sb.AppendLine($l.Substring(0, [math]::Min($l.Length, 300)))
        }
    }
    if ($sb.Length -gt 0) {
        $Ui.TxtGameLog.AppendText($sb.ToString())
        if ($Ui.TxtGameLog.LineCount -gt 3000) {
            $i = $Ui.TxtGameLog.GetCharacterIndexFromLineIndex(1000)
            $Ui.TxtGameLog.Text = $Ui.TxtGameLog.Text.Substring($i)
        }
        $Ui.TxtGameLog.ScrollToEnd()
    }
    # Status line: the window's own title (frame rate and draws per frame) once the title has a window.
    $procs = @(Get-Process -Name 'Kurodment' -ErrorAction SilentlyContinue)
    $title = ($procs | Where-Object { $_.MainWindowTitle } | Select-Object -First 1).MainWindowTitle
    $bits = @()
    if ($procs.Count -eq 0) {
        if (-not $st.Ended) { $st.Ended = Get-Date }
        # A gap of a second or two between the precompile and the game is normal; 15 s without a process is the end.
        if (((Get-Date) - $st.Ended).TotalSeconds -gt 15 -and ((Get-Date) - $st.Start).TotalSeconds -gt 25) {
            $Ui.LblGameStatus.Text = if ($st.Pos.Count -gt 0) { 'Closed. The full log is logs\play.log.' } else { 'The game did not start (see logs\play.log).' }
            $LogTimer.Stop()
            return
        }
    } else { $st.Ended = $null }
    $state = if ($title -match 'draws/frame') { 'In the world' } elseif ($title) { 'Window open, loading' } elseif ($procs.Count -gt 0) { 'Loading (no window yet)' } else { 'Starting...' }
    $bits += $state
    if ($st.Pipes) { $bits += "pipelines kept from earlier runs: $($st.Pipes)" }
    if ($st.Replaced -gt 0) { $bits += "shader replacements applied: $($st.Replaced)" }
    if ($title) { $bits += $title }
    $Ui.LblGameStatus.Text = $bits -join '  |  '
}
$LogTimer.Add_Tick({ try { Poll-GameLog } catch { } })

function Start-KurodmentGame {
    Save-AllConfig
    if (-not (Test-GameReady)) { return }
    $running = @(Get-Process -Name 'Kurodment' -ErrorAction SilentlyContinue)
    if ($running) {
        if ((Show-Message 'Kurodment.exe is already running. End it and start again?' 'Question' 'YesNo') -ne 'Yes') { return }
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        $running | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
    }
    $runArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$Self`"", '-Run')
    if ($Settings.Report -eq 'On') { $runArgs += '-Report' }
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $runArgs
    Start-LogWatch
    $Ui.FooterRight.Text = 'Launched. Log below and in logs\play.log'
}

function Run-Precompile {
    Save-AllConfig
    if (-not (Test-GameReady)) { return }
    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$Self`"", '-Precompile')
    $Ui.FooterRight.Text = 'Precompile started in its own window'
}

function Start-Script([string]$Name, [string[]]$Extra = @(), [switch]$Hold) {
    $f = Join-Path $BinDir $Name
    if (-not (Test-Path -LiteralPath $f)) { [void](Show-Message "bin\$Name not found." 'Warning'); return }
    $pre = if ($Hold) { @('-NoExit') } else { @() }
    Start-Process powershell.exe -ArgumentList (@('-NoProfile') + $pre + @('-ExecutionPolicy', 'Bypass', '-File', "`"$f`"") + $Extra)
}

# Navigation
function Show-Page($active) {
    foreach ($p in @($Ui.PageCore, $Ui.PageNv, $Ui.PageTest, $Ui.PageCache, $Ui.PageTools)) {
        $p.Visibility = if ($p -eq $active) { 'Visible' } else { 'Collapsed' }
    }
    Refresh-LaunchSummary
}
$Ui.NavCore.Add_Checked({ Show-Page $Ui.PageCore })
$Ui.NavNv.Add_Checked({ Show-Page $Ui.PageNv })
$Ui.NavTest.Add_Checked({ Show-Page $Ui.PageTest })
$Ui.NavCache.Add_Checked({ Show-Page $Ui.PageCache; Refresh-AllStatus })
$Ui.NavTools.Add_Checked({ Show-Page $Ui.PageTools })

# Window chrome
$Ui.TitleBar.Add_MouseLeftButtonDown({ try { $Win.DragMove() } catch { } })
$Ui.BtnMin.Add_Click({ $Win.WindowState = 'Minimized' })
$Ui.BtnClose.Add_Click({ Save-AllConfig; $Win.Close() })

# Folders
$Ui.BtnBrowseGame.Add_Click({
    $p = Browse-Folder 'Select the game folder (with game_scarlett_master.exe)' $Ui.TxtGameDir.Text
    if ($p) { $Ui.TxtGameDir.Text = $p; Save-AllConfig; Refresh-AllStatus }
})
$Ui.BtnBrowseCache.Add_Click({
    $p = Browse-Folder 'Select the cache folder' $Ui.TxtCacheDir.Text
    if ($p) { $Ui.TxtCacheDir.Text = $p; Save-AllConfig; Refresh-AllStatus }
})
$Ui.BtnOpenCache.Add_Click({ Open-Folder $Ui.TxtCacheDir.Text })
$Ui.BtnRefreshCache.Add_Click({ Pull-UiToSettings; Request-CacheScan -Force; $Ui.FooterRight.Text = 'Scanning the cache...' })
$Ui.BtnOpenLogs.Add_Click({ Open-Folder (Join-Path $RootDir 'logs') })
$Ui.BtnOpenLogsCore.Add_Click({ Open-Folder (Join-Path $RootDir 'logs') })
$Ui.BtnOpenData.Add_Click({ Open-Folder (Join-Path $RootDir 'data') })
$Ui.BtnOpenRoot.Add_Click({ Start-Process explorer.exe "`"$RootDir`"" })

# Actions
$Ui.BtnLaunch.Add_Click({ Start-KurodmentGame })
$Ui.BtnPrecompileCore.Add_Click({ Run-Precompile })
$Ui.BtnPrecompileMgr.Add_Click({ Run-Precompile })
# Recommended settings for this PC: shown first, applied only on a Yes.
$Recommended = Get-KurodmentRecommended $Hw $Settings
$Ui.LblRecommended.Text = "For $($Hw.Cpu), $($Hw.Gpu) ($($Hw.VramGB) GB), $($Hw.RamGB) GB RAM:`n" + (($Recommended.Why | ForEach-Object { '- ' + $_ }) -join "`n")
$Ui.BtnRecommended.Add_Click({
    Pull-UiToSettings
    $r = Get-KurodmentRecommended $Hw $Settings
    $text = if ($r.Changes.Count -gt 0) { "These settings change:`n`n" + ($r.Changes -join "`n") + "`n`nApply them? (Your game folder, cache folder, add-ons and extra switches stay as they are.)" } else { 'Your settings already match the recommendation.' }
    if ($r.Changes.Count -eq 0) { [void](Show-Message $text); return }
    if ((Show-Message $text 'Question' 'YesNo') -ne 'Yes') { return }
    foreach ($k in $r.Settings.Keys) { $Settings[$k] = $r.Settings[$k] }
    Apply-UiFromSettings; Save-AllConfig; Refresh-AllStatus
    $Ui.FooterRight.Text = 'Recommended settings applied and saved'
})
$Ui.BtnSaveCore.Add_Click({ Save-AllConfig; Refresh-AllStatus; $Ui.FooterRight.Text = 'Settings saved to Kurodment.ini' })

$Ui.BtnShaderHeap.Add_Click({
    if (-not (Test-Path -LiteralPath $ExePath)) { [void](Show-Message 'bin\Kurodment.exe not found.' 'Error'); return }
    try {
        $p = Start-Process -FilePath $ExePath -ArgumentList 'nvprofile' -Verb RunAs -Wait -PassThru
        $Ui.LblShaderHeap.Text = switch ($p.ExitCode) { 0 { 'set' } 1 { 'failed' } 2 { 'needs administrator rights' } 3 { 'nothing to do on this card' } default { "exit $($p.ExitCode)" } }
    } catch { $Ui.LblShaderHeap.Text = 'cancelled' }
})

$Ui.BtnFpsReport.Add_Click({ Start-Script 'fps-report.ps1' -Hold })
$Ui.BtnAbReport.Add_Click({ Start-Script 'ab-report.ps1' -Hold })
$Ui.BtnDiagReport.Add_Click({ Start-Script 'diag-report.ps1' -Hold })
$Ui.BtnBench.Add_Click({
    Save-AllConfig
    if (-not (Test-GameReady)) { return }
    $ans = Show-Message "The bench starts the game and takes over the screen for about 4 minutes (it presses through the menus by itself), then writes the result to logs\fps-history.csv.`n`nStart it now?" 'Question' 'YesNo'
    if ($ans -eq 'Yes') { Start-Script 'bench.ps1' -Hold }
})
$Ui.BtnZipLogs.Add_Click({
    try {
        $out = & $ExePath zip-logs 2>&1 | Out-String
        [void](Show-Message ($out.Trim()))
    } catch { [void](Show-Message "Log zip: $($_.Exception.Message)" 'Warning') }
})

# Rows that change the summary
foreach ($n in $ComboDefs.Keys) { $Ui[$n].Add_SelectionChanged({ Refresh-LaunchSummary }) }
foreach ($n in 'TxtGameDir', 'TxtCacheDir') { $Ui[$n].Add_LostFocus({ Refresh-AllStatus }) }

# The window uses the system title bar: save the settings whenever it closes.
$Win.Add_Closing({ try { Save-AllConfig } catch { } })

Apply-UiFromSettings
Refresh-AllStatus

if ($SelfTest) {
    # The two timer-driven parts, driven by hand: the cache scan (on its own thread) and one slice of the log.
    $t0 = Get-Date
    while ($script:CacheScan -and -not $script:CacheScan.Handle.IsCompleted -and ((Get-Date) - $t0).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 50 }
    $scanMs = [int]((Get-Date) - $t0).TotalMilliseconds
    Complete-CacheScan
    Write-Output "SELFTEST_CACHE '$($Ui.LblCacheStats.Text)' after $scanMs ms"
    $script:LogState.Start = (Get-Date).AddDays(-30)
    Poll-GameLog
    Write-Output "SELFTEST_LOG lines=$($Ui.TxtGameLog.LineCount) status='$($Ui.LblGameStatus.Text)'"
    $Ui.TxtGameLog.Text.Split("`n") | Select-Object -First 4 | ForEach-Object { Write-Output ("  | " + $_.Substring(0, [math]::Min($_.Length, 150))) }
    Write-Output "SELFTEST_OK Title='$($Win.Title)' Game='$($Settings.GameDir)' Summary='$($Ui.LblLaunchSummary.Text -replace '\r?\n', ' | ')' Combos=$($ComboDefs.Count)"
    $Win.Close()
    exit 0
}

[void]$Win.ShowDialog()
