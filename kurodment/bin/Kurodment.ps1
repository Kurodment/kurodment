# Kurodment launcher. Its look is Thanos-Larp's launcher (GPL-3.0); the settings, their LARP_* variables and the
# run are Kurodment's (LAUNCHER-MAP.md). Without parameters it opens the window; the other modes are what the window
# starts (and bench.ps1): -Run plays, -Precompile precompiles, both with no window of their own.
param([switch]$SelfTest, [switch]$Run, [switch]$Precompile, [switch]$Report, [switch]$Intro, [string]$Console = '')
$ErrorActionPreference = 'Stop'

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
    HostFloat        = 'F10 / default'
    ChildGuard       = 'F10 / default'
    Diag             = 'Off'
    PerfLog          = 'Off'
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
}
foreach ($m in $script:KurodmentMap) {
    if ($m.F10) { $ComboDefs["Cmb$($m.Key)"] = @{ K = $m.Key; I = @($m.Map.Keys) } }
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
    & $ExePath @a | Out-Host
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
$Hw = Get-KurodmentHardware

[xml]$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Kurodment" Width="1140" Height="760" MinWidth="1020" MinHeight="680"
        WindowStartupLocation="CenterScreen" WindowStyle="None" ResizeMode="CanResizeWithGrip"
        AllowsTransparency="True" Background="Transparent" FontFamily="Segoe UI">
  <Window.Resources>
    <SolidColorBrush x:Key="BgVoid"      Color="#080D15"/>
    <SolidColorBrush x:Key="BgRail"      Color="#0B1320"/>
    <SolidColorBrush x:Key="BgCard"      Color="#101B2B"/>
    <SolidColorBrush x:Key="BgCardAlt"   Color="#142236"/>
    <SolidColorBrush x:Key="LineSoft"    Color="#1E3552"/>
    <SolidColorBrush x:Key="LineCyan"    Color="#00DCFF"/>
    <SolidColorBrush x:Key="CyanGlow"    Color="#1CF2E8"/>
    <SolidColorBrush x:Key="TextBright"  Color="#F2F7FC"/>
    <SolidColorBrush x:Key="TextMuted"   Color="#8BA5C2"/>
    <SolidColorBrush x:Key="OkGreen"     Color="#20E389"/>
    <SolidColorBrush x:Key="WarnAmber"   Color="#FFB020"/>

    <DrawingBrush x:Key="TacticalGridBrush" TileMode="Tile" Viewport="0,0,32,32" ViewportUnits="Absolute">
      <DrawingBrush.Drawing>
        <DrawingGroup>
          <GeometryDrawing Brush="#080D15">
            <GeometryDrawing.Geometry><RectangleGeometry Rect="0,0,32,32"/></GeometryDrawing.Geometry>
          </GeometryDrawing>
          <GeometryDrawing>
            <GeometryDrawing.Pen><Pen Brush="#0E1A2B" Thickness="1"/></GeometryDrawing.Pen>
            <GeometryDrawing.Geometry>
              <GeometryGroup>
                <LineGeometry StartPoint="0,0" EndPoint="32,0"/>
                <LineGeometry StartPoint="0,0" EndPoint="0,32"/>
              </GeometryGroup>
            </GeometryDrawing.Geometry>
          </GeometryDrawing>
        </DrawingGroup>
      </DrawingBrush.Drawing>
    </DrawingBrush>

    <!-- Crisp geometric navigation button -->
    <Style x:Key="NavBtn" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#8BA5C2"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Height" Value="46"/>
      <Setter Property="Margin" Value="0,3,0,3"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Grid>
              <Border x:Name="Bg" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="1">
                <Grid>
                  <Rectangle x:Name="Accent" Width="4" HorizontalAlignment="Left" Fill="Transparent"/>
                  <ContentPresenter VerticalAlignment="Center" Margin="18,0,12,0"/>
                </Grid>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bg" Property="Background" Value="#132238"/>
                <Setter Property="Foreground" Value="#E8F4FF"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bg" Property="Background" Value="#122740"/>
                <Setter TargetName="Bg" Property="BorderBrush" Value="#00DCFF"/>
                <Setter TargetName="Accent" Property="Fill" Value="#00DCFF"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Primary Chamfered Action Button (true transparent chamfered polygon) -->
    <Style x:Key="PrimaryBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#05111B"/>
      <Setter Property="Background" Value="#00DCFF"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="18,10"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid Background="Transparent">
              <Path x:Name="Bd" Fill="{TemplateBinding Background}" Stroke="#88F5FF" StrokeThickness="1" SnapsToDevicePixels="True"/>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Fill" Value="#3AE9FF"/>
                <Setter TargetName="Bd" Property="Stroke" Value="#C8FAFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Fill" Value="#00B5D4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Secondary Tactical Outline Button -->
    <Style x:Key="OutlineBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#E4F2FF"/>
      <Setter Property="Background" Value="#122136"/>
      <Setter Property="BorderBrush" Value="#254A70"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="12,7"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1A3250"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#00DCFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#0E1D30"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Dark Tactical ComboBox -->
    <Style TargetType="ComboBox">
      <Setter Property="Background" Value="#0C1625"/>
      <Setter Property="Foreground" Value="#F2F7FC"/>
      <Setter Property="BorderBrush" Value="#244468"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Padding" Value="8,4"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Name="ToggleButton" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                            BorderThickness="1" Focusable="False" IsChecked="{Binding Path=IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}"
                            ClickMode="Press">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Border" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1">
                      <Grid>
                        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="26"/></Grid.ColumnDefinitions>
                        <Path Grid.Column="1" Data="M 0 0 L 4 5 L 8 0 Z" Fill="#00DCFF" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Grid>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Border" Property="BorderBrush" Value="#00DCFF"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter Name="ContentSite" IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                Margin="10,0,28,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
              <Popup Name="Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Slide">
                <Border Name="DropDownBorder" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="260"
                        Background="#0E1A2C" BorderBrush="#00DCFF" BorderThickness="1">
                  <ScrollViewer Margin="2" SnapsToDevicePixels="True">
                    <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#E6F1FC"/>
      <Setter Property="Background" Value="#0E1A2C"/>
      <Setter Property="Padding" Value="10,6"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Style.Triggers>
        <Trigger Property="IsHighlighted" Value="True">
          <Setter Property="Background" Value="#143757"/>
          <Setter Property="Foreground" Value="#FFFFFF"/>
        </Trigger>
      </Style.Triggers>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#0B1422"/>
      <Setter Property="Foreground" Value="#F2F7FC"/>
      <Setter Property="CaretBrush" Value="#00DCFF"/>
      <Setter Property="BorderBrush" Value="#244468"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontSize" Value="12"/>
    </Style>

    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#D6E6F8"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Margin" Value="0,4"/>
    </Style>

    <!-- Tactical World Trigger Hover ToolTip (standard 0.5s hover delay) -->
    <Style TargetType="ToolTip">
      <Setter Property="Background" Value="#0A1524"/>
      <Setter Property="Foreground" Value="#EAF4FF"/>
      <Setter Property="BorderBrush" Value="#00DCFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="10,7"/>
      <Setter Property="FontFamily" Value="Segoe UI"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="HasDropShadow" Value="True"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToolTip">
            <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" MaxWidth="340" SnapsToDevicePixels="True">
              <Grid>
                <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                <TextBlock Text="{TemplateBinding Content}" Foreground="{TemplateBinding Foreground}" TextWrapping="Wrap" Margin="11,7,10,7"/>
              </Grid>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <!-- Outer frame -->
  <Border Background="{StaticResource TacticalGridBrush}" BorderBrush="#00DCFF" BorderThickness="1.5">
    <Grid>
      <Grid.RowDefinitions><RowDefinition Height="52"/><RowDefinition Height="*"/><RowDefinition Height="34"/></Grid.RowDefinitions>
      <Border x:Name="TitleBar" Grid.Row="0" Background="#0D1626" BorderBrush="#1D3654" BorderThickness="0,0,0,1">
        <Grid Margin="18,0,12,0">
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <Polygon Points="0,8 8,0 16,8 8,16" Fill="#00DCFF" VerticalAlignment="Center" Margin="0,0,10,0"/>
            <TextBlock Text="KURODMENT" FontFamily="Consolas" FontWeight="Bold" FontSize="18" Foreground="#FFFFFF" VerticalAlignment="Center"/>
            <Border Background="#112C44" BorderBrush="#00DCFF" BorderThickness="1" Margin="14,0,0,0" Padding="8,2" VerticalAlignment="Center">
              <TextBlock x:Name="HdrVersion" Text="FPS // OPTIMIZATION // STABILITY" FontFamily="Consolas" FontSize="10.5" Foreground="#00DCFF"/>
            </Border>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <TextBlock x:Name="HdrHwLabel" FontFamily="Consolas" FontSize="11" Foreground="#8BA5C2" VerticalAlignment="Center" Margin="0,0,18,0"/>
            <Button x:Name="BtnMin" Content="&#8212;" Width="32" Height="28" Style="{StaticResource OutlineBtn}" Padding="0" Margin="0,0,6,0"/>
            <Button x:Name="BtnClose" Content="&#10005;" Width="32" Height="28" Style="{StaticResource OutlineBtn}" Padding="0" Foreground="#FF6B7B"/>
          </StackPanel>
        </Grid>
      </Border>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions><ColumnDefinition Width="236"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border Grid.Column="0" Background="{StaticResource BgRail}" BorderBrush="#1B324E" BorderThickness="0,0,1,0" Padding="12,16">
          <DockPanel LastChildFill="True">
            <StackPanel DockPanel.Dock="Top">
              <TextBlock Text="MODULES" FontFamily="Consolas" FontSize="10.5" Foreground="#4E7399" Margin="8,0,0,8"/>
              <RadioButton x:Name="NavCore"  Content="01 // LAUNCH CORE"        Style="{StaticResource NavBtn}" IsChecked="True"/>
              <RadioButton x:Name="NavNv"    Content="02 // NVIDIA &amp; DISPLAY" Style="{StaticResource NavBtn}"/>
              <RadioButton x:Name="NavTest"  Content="03 // KURODMENT TEST"      Style="{StaticResource NavBtn}"/>
              <RadioButton x:Name="NavCache" Content="04 // CACHE"               Style="{StaticResource NavBtn}"/>
              <RadioButton x:Name="NavTools" Content="05 // TOOLS"               Style="{StaticResource NavBtn}"/>
            </StackPanel>
            <Border DockPanel.Dock="Bottom" VerticalAlignment="Bottom" Background="#0D192A" BorderBrush="#1E3654" BorderThickness="1" Padding="12">
              <StackPanel>
                <TextBlock Text="CACHE" FontFamily="Consolas" FontSize="10" Foreground="#6D8FB3"/>
                <TextBlock x:Name="SideCacheStats" FontFamily="Consolas" FontSize="10.5" Foreground="#D4E6FA" TextWrapping="Wrap" Margin="0,2,0,8"/>
                <Separator Background="#1B324E" Margin="0,0,0,8"/>
                <TextBlock Text="ENGINE" FontFamily="Consolas" FontSize="10" Foreground="#6D8FB3"/>
                <TextBlock x:Name="SideEngineStatus" FontFamily="Consolas" FontSize="10.5" Foreground="#20E389" Margin="0,2,0,0"/>
              </StackPanel>
            </Border>
          </DockPanel>
        </Border>
        <Grid Grid.Column="1" Margin="20,16,20,16">
          <ScrollViewer x:Name="PageCore" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock Text="01 // LAUNCH CORE" FontFamily="Consolas" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="0,0,0,12"/>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="PATHS" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
                    <TextBlock Text="Game folder (the one with game_scarlett_master.exe)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/>
                    <Grid Margin="0,0,0,6"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                      <TextBox x:Name="TxtGameDir" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/>
                      <Button x:Name="BtnBrowseGame" Grid.Column="1" Content="BROWSE" Style="{StaticResource OutlineBtn}" Height="30" Margin="8,0,0,0"/></Grid>
                    <TextBlock x:Name="LblTitleDetected" FontFamily="Consolas" FontSize="11" Foreground="#20E389"/>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="RUN" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<UniformGrid Columns="3"><StackPanel Margin="0,0,12,12"><TextBlock Text="Console the game sees" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbConsole"/><TextBlock Text="Series S: lighter, smoother on most PCs." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Intro video" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbIntro"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Frame rate the game aims for" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbFrameRate"/><TextBlock Text="The title is 30; F10 can still cap it." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Precompile before each play" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPrecompile"/><TextBlock Text="Auto: only when something changed." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Precompile scope" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPrecompileScope"/><TextBlock Text="PRECOMPILE PIPELINES button and Auto." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Pipelines made at the start" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPipelinePreload"/><TextBlock Text="Drawn: those drawn in earlier runs." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel></UniformGrid>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="#0D192B" BorderBrush="#00DCFF" BorderThickness="1" Padding="16">
                <StackPanel>
                  <TextBlock Text="LAUNCH SUMMARY" FontFamily="Consolas" FontSize="10.5" Foreground="#00DCFF" Margin="0,0,0,4"/>
                  <TextBlock x:Name="LblLaunchSummary" FontFamily="Consolas" FontSize="12" Foreground="#F0F7FF" TextWrapping="Wrap" Margin="0,0,0,14"/>
                  <TextBlock x:Name="LblFirstStart" FontSize="11.5" Foreground="#FFB020" TextWrapping="Wrap" Margin="0,0,0,12"/>
                  <StackPanel Orientation="Horizontal">
                    <Button x:Name="BtnLaunch" Content="&#9654;  LAUNCH GAME" Style="{StaticResource PrimaryBtn}" Width="220" Height="44" FontSize="14"/>
                    <Button x:Name="BtnPrecompileCore" Content="PRECOMPILE PIPELINES" Style="{StaticResource OutlineBtn}" Height="44" Margin="12,0,0,0"/>
                    <Button x:Name="BtnSaveCore" Content="SAVE CONFIG" Style="{StaticResource OutlineBtn}" Height="44" Margin="12,0,0,0"/>
                    <Button x:Name="BtnOpenLogsCore" Content="OPEN LOGS FOLDER" Style="{StaticResource OutlineBtn}" Height="44" Margin="12,0,0,0"/>
                  </StackPanel>
                </StackPanel>
              </Border>
            </StackPanel>
          </ScrollViewer>
          <ScrollViewer x:Name="PageNv" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock Text="02 // NVIDIA &amp; DISPLAY" FontFamily="Consolas" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="0,0,0,12"/>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="DLSS, FRAME GENERATION, REFLEX" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<TextBlock Text="Upscaler, quality, sharpening, frame generation (2x to 4x), Reflex and the frame cap are set in the game, in the F10 menu (Picture page), and kept in data\...\settings.ini: the same values as before, nothing is overwritten here. DLSS frame generation always goes through NVIDIA Streamline (bin\streamline); the files are found by the launcher." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Text="Multi frame generation on RTX 40" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbMfgUnlock"/><TextBlock Text="On: 3x and up with DLSS on RTX 40 cards (NVIDIA model and Streamline changed in memory only). Not needed on RTX 50." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel></UniformGrid>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="MEMORY AND LICENCES" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<UniformGrid Columns="3"><StackPanel Margin="0,0,12,12"><TextBlock Text="Streamed texture budget (MB)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><TextBox x:Name="TxtStreamBudget" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/><TextBlock Text="default, or a number as 2000 (lower only)." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Card memory budget (MB)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><TextBox x:Name="TxtCardBudget" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/><TextBlock Text="default, or about 2/3 of the VRAM if Committed climbs." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Audio DSP passthrough" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbDsp"/><TextBlock Text="On: audio through the DSP blocks the layer cannot compute passes instead of silence." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel></UniformGrid><StackPanel Margin="0,0,12,12"><TextBlock Text="Add-ons you own (store ids, comma separated)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><TextBox x:Name="TxtOwned" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/><TextBlock Text="Leave out any you do not own." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="NVIDIA DRIVER PROFILE" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<TextBlock Text="Kurodment.exe needs NVIDIA's shader heap setting in its driver profile, once (without it ray tracing can crash the game). Windows asks for administrator rights." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><StackPanel Orientation="Horizontal"><Button x:Name="BtnShaderHeap" Content="SET SHADER HEAP (ADMIN)" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><TextBlock x:Name="LblShaderHeap" FontFamily="Consolas" FontSize="11" Foreground="#8BA5C2" VerticalAlignment="Center" Margin="0,0,0,8"/></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>
          </ScrollViewer>
          <ScrollViewer x:Name="PageTest" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock Text="03 // KURODMENT TEST" FontFamily="Consolas" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="0,0,0,12"/>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="SWITCHES (ALSO IN GAME: F10 > KURODMENT TEST)" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<TextBlock Text="Each row is also a row of the F10 menu, which changes it while the game runs. Here &quot;F10 / default&quot; leaves it to F10 (and to the build's default). A value chosen here is the starting value; a value other than default chosen in F10 wins over it. See TEST-LISTESI.md." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><UniformGrid Columns="2"><StackPanel Margin="0,0,12,12"><TextBlock Text="Skip empty lists  (LARP_SKIP_EMPTY_LISTS)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbSkipEmptyLists"/><TextBlock Text="Live in F10. Lists that hold nothing are not sent to the GPU." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Async pipeline compile  (LARP_COMPILE_ASYNC)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbCompileAsync"/><TextBlock Text="Live in F10. A draw whose pipeline is not made yet is skipped." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Pipeline wait budget  (LARP_PIPELINE_WAIT_MS)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPipelineWaitMs"/><TextBlock Text="Live in F10. Per-frame wait for pipelines in ms; Off = unlimited." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Even frame pacing  (LARP_EVEN_PACING)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbEvenPacing"/><TextBlock Text="Live in F10. Frames begin at least one interval apart." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Frame gen camera  (LARP_SL_NEUTRAL_CAMERA)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbSlNeutralCamera"/><TextBlock Text="Live in F10. DLSS frame generation leaves the camera's motion to the motion vectors (less edge ghosting?)." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Indirect wait  (LARP_INDIRECT_WAIT)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbIndirectWait"/><TextBlock Text="Live in F10. Indirect draws wait for their pipelines: no device-removed." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Placed view padding  (LARP_PLACED_PADDING)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPlacedPadding"/><TextBlock Text="Next start. Keeps memory flat in long sessions." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="NVIDIA float forms  (LARP_HOST_FLOAT)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbHostFloat"/><TextBlock Text="Next start AND a new precompile: the translated shaders change. No measurement upstream; off." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Child entity guard  (LARP_CHILD_GUARD)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbChildGuard"/><TextBlock Text="Next start. On by default; turn off if something misbehaves." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Tiled shadow form  (LARP_TILED_SHADOWS)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbTiledShadows"/><TextBlock Text="Next start. Pairs: no blocks in local-light shadows. Precompile after a change." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel></UniformGrid>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>
          </ScrollViewer>
          <ScrollViewer x:Name="PageCache" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock Text="04 // CACHE" FontFamily="Consolas" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="0,0,0,12"/>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="SHADER AND PIPELINE CACHE" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
                    <TextBlock Text="Cache folder" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/>
                    <Grid Margin="0,0,0,8"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                      <TextBox x:Name="TxtCacheDir" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/>
                      <Button x:Name="BtnBrowseCache" Grid.Column="1" Content="BROWSE" Style="{StaticResource OutlineBtn}" Height="30" Margin="8,0,0,0"/>
                      <Button x:Name="BtnOpenCache" Grid.Column="2" Content="OPEN" Style="{StaticResource OutlineBtn}" Height="30" Margin="8,0,0,0"/></Grid>
                    <TextBlock x:Name="LblCacheStats" FontFamily="Consolas" FontSize="12" Foreground="#F0F7FF" Margin="0,0,0,10"/>
<TextBlock Text="The cache is Kurodment's own: translated shaders, pipelines, the DirectStorage cache. It is never repaired or rewritten by the launcher. When the translation changes (a new build, a changed Tiled shadow form) the next PRECOMPILE PIPELINES makes the new ones; old ones stay until you delete the folder." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><StackPanel Orientation="Horizontal"><Button x:Name="BtnRefreshCache" Content="SCAN" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnPrecompileMgr" Content="PRECOMPILE PIPELINES" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>
          </ScrollViewer>
          <ScrollViewer x:Name="PageTools" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock Text="05 // TOOLS" FontFamily="Consolas" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="0,0,0,12"/>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="AFTER A RUN" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<UniformGrid Columns="3"><StackPanel Margin="0,0,12,12"><TextBlock Text="Write reports after the game" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbReport"/><TextBlock Text="fps-report, ab-report, diag-report (as series-s did)." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Measure the run (diag)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbDiag"/><TextBlock Text="CPU sampler minute 2-12, card time by pass." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel><StackPanel Margin="0,0,12,12"><TextBlock Text="Timing reports in the log" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><ComboBox x:Name="CmbPerfLog"/><TextBlock Text="Off, On, Full (card time by pass too)." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel></UniformGrid><StackPanel Margin="0,0,12,12"><TextBlock Text="Extra switches  NAME=value,NAME=value  (only LARP_*)" FontSize="11.5" Foreground="#9AB4CF" Margin="0,0,0,4"/><TextBox x:Name="TxtExtraEnv" Background="#0B1624" Foreground="#E6F1FF" BorderBrush="#1E3552" Padding="6,4" FontFamily="Consolas"/><TextBlock Text="They win over every row. The four old extra_env values are rows of 03 now." FontSize="10" Foreground="#6D8FB3" TextWrapping="Wrap" Margin="0,3,0,0"/></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="MEASURE AND REPORT" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<TextBlock Text="The bench starts the game by itself and presses through the menus (bin\bench-input.txt) for the given minutes; it takes over the screen. Asked before it starts." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><StackPanel Orientation="Horizontal"><Button x:Name="BtnBench" Content="BENCH (5 MIN)" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnFpsReport" Content="FPS REPORT" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnAbReport" Content="A/B REPORT" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnDiagReport" Content="DIAG REPORT" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="FOLDERS AND LOGS" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<StackPanel Orientation="Horizontal"><Button x:Name="BtnOpenLogs" Content="OPEN LOGS" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnOpenData" Content="OPEN SAVES / DATA" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnOpenRoot" Content="OPEN INSTALL DIR" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /><Button x:Name="BtnZipLogs" Content="ZIP LOGS FOR REPORT" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
              <Border Background="{StaticResource BgCard}" BorderBrush="{StaticResource LineSoft}" BorderThickness="1" Margin="0,0,0,14">
                <Grid>
                  <Rectangle Width="3" Fill="#00DCFF" HorizontalAlignment="Left"/>
                  <StackPanel Margin="16,14">
                    <TextBlock Text="KEROSENE (MOD MENU)" FontFamily="Consolas" FontSize="11.5" FontWeight="Bold" Foreground="#00DCFF" Margin="0,0,0,10"/>
<TextBlock Text="Not installed and not part of Kurodment. If you want it yourself, get Kerosene's larp zip from its own page and read its instructions; nothing here touches it." FontSize="11" Foreground="#8BA5C2" TextWrapping="Wrap" Margin="0,0,0,10"/><StackPanel Orientation="Horizontal"><Button x:Name="BtnKerosene" Content="HOW TO ADD KEROSENE" Style="{StaticResource OutlineBtn}" Height="34" Margin="0,0,12,8" /></StackPanel>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>
          </ScrollViewer>
        </Grid>
      </Grid>
      <Border Grid.Row="2" Background="#0A111C" BorderBrush="#1B324E" BorderThickness="0,1,0,0">
        <DockPanel Margin="14,0">
          <TextBlock x:Name="FooterRight" DockPanel.Dock="Right" FontFamily="Consolas" FontSize="10.5" Foreground="#00DCFF" VerticalAlignment="Center"/>
          <TextBlock x:Name="FooterLeft" FontFamily="Consolas" FontSize="10.5" Foreground="#7EA0C4" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
        </DockPanel>
      </Border>
    </Grid>
  </Border>
</Window>
'@

$Reader = New-Object System.Xml.XmlNodeReader $Xaml
$Win    = [Windows.Markup.XamlReader]::Load($Reader)
if (Test-Path -LiteralPath $IcoPath) {
    try { $Win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($IcoPath)) } catch { }
}
function Find($name) { $Win.FindName($name) }

$Ui = @{}
$names = @('TitleBar','HdrHwLabel','BtnMin','BtnClose','NavCore','NavNv','NavTest','NavCache','NavTools','SideCacheStats','SideEngineStatus',
    'PageCore','PageNv','PageTest','PageCache','PageTools','BtnBrowseGame','LblTitleDetected','LblLaunchSummary','LblFirstStart',
    'BtnLaunch','BtnPrecompileCore','BtnSaveCore','BtnOpenLogsCore','BtnShaderHeap','LblShaderHeap',
    'BtnBrowseCache','BtnOpenCache','LblCacheStats','BtnRefreshCache','BtnPrecompileMgr',
    'BtnBench','BtnFpsReport','BtnAbReport','BtnDiagReport','BtnOpenLogs','BtnOpenData','BtnOpenRoot','BtnZipLogs','BtnKerosene',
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
    $Ui.LblTitleDetected.Foreground = if ($title) { '#20E389' } else { '#FF6B7B' }
    $Ui.LblLaunchSummary.Text = @(
        "Console: $($Settings.Console)   Frame rate: $($Settings.FrameRate)   Intro: $($Settings.Intro)",
        "Precompile before play: $($Settings.Precompile) ($($Settings.PrecompileScope))",
        "Switches: $($sw -join ', ')",
        "Not set here (left to F10 > Kurodment Test): the rows at 'F10 / default'."
    ) -join "`n"
}

function Refresh-AllStatus {
    Pull-UiToSettings
    $stats = Get-KurodmentCacheStats $Settings.CacheDir
    $Ui.LblCacheStats.Text = "Cache: $($stats.Text)"
    $Ui.SideCacheStats.Text = $stats.Text
    $Ui.LblFirstStart.Text = if (-not $stats.Exists -or $stats.Files -lt 100) { "First start: press PRECOMPILE PIPELINES and wait until it ends, then LAUNCH GAME." } else { '' }
    $Ui.SideEngineStatus.Text = if (Test-Path -LiteralPath $ExePath) { 'bin\Kurodment.exe' } else { 'bin\Kurodment.exe MISSING' }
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
    $Ui.FooterRight.Text = 'LAUNCHED // LOG: logs\play.log'
}

function Run-Precompile {
    Save-AllConfig
    if (-not (Test-GameReady)) { return }
    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$Self`"", '-Precompile')
    $Ui.FooterRight.Text = 'PRECOMPILE STARTED (its own window)'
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
$Ui.BtnRefreshCache.Add_Click({ Refresh-AllStatus; $Ui.FooterRight.Text = 'CACHE SCANNED' })
$Ui.BtnOpenLogs.Add_Click({ Open-Folder (Join-Path $RootDir 'logs') })
$Ui.BtnOpenLogsCore.Add_Click({ Open-Folder (Join-Path $RootDir 'logs') })
$Ui.BtnOpenData.Add_Click({ Open-Folder (Join-Path $RootDir 'data') })
$Ui.BtnOpenRoot.Add_Click({ Start-Process explorer.exe "`"$RootDir`"" })

# Actions
$Ui.BtnLaunch.Add_Click({ Start-KurodmentGame })
$Ui.BtnPrecompileCore.Add_Click({ Run-Precompile })
$Ui.BtnPrecompileMgr.Add_Click({ Run-Precompile })
$Ui.BtnSaveCore.Add_Click({ Save-AllConfig; Refresh-AllStatus; $Ui.FooterRight.Text = 'CONFIG SAVED TO Kurodment.ini' })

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
    $ans = Show-Message "The bench starts the game and takes over the screen for 5 minutes (it presses through the menus by itself), then writes the reports.`n`nStart it now?" 'Question' 'YesNo'
    if ($ans -eq 'Yes') { Start-Script 'bench.ps1' -Hold }
})
$Ui.BtnZipLogs.Add_Click({
    try {
        $out = & $ExePath zip-logs 2>&1 | Out-String
        [void](Show-Message ($out.Trim()))
    } catch { [void](Show-Message "Log zip: $($_.Exception.Message)" 'Warning') }
})
$Ui.BtnKerosene.Add_Click({
    [void](Show-Message ("Kerosene (the mod menu) is not part of Kurodment and nothing here installs it.`n`nIf you want it: take Kerosene's larp zip from its own page, read its instructions, and copy what it asks for into bin\ yourself. Its hotkeys may meet Kurodment's (F9 panel, F10 menu); keep a copy of bin\ first."))
})

# Rows that change the summary
foreach ($n in $ComboDefs.Keys) { $Ui[$n].Add_SelectionChanged({ Refresh-LaunchSummary }) }
foreach ($n in 'TxtGameDir', 'TxtCacheDir') { $Ui[$n].Add_LostFocus({ Refresh-AllStatus }) }

function Update-ChamferButton {
    param([System.Windows.Controls.Button]$Btn, [double]$Cut = 11.0)
    $w = $Btn.ActualWidth; $h = $Btn.ActualHeight
    if ($w -le 2 -or $h -le 2) { return }
    $path = $Btn.Template.FindName('Bd', $Btn)
    if (-not $path) { return }
    $c = [Math]::Min($Cut, [Math]::Min($w, $h) * 0.4); $p = 0.5
    $g = New-Object System.Windows.Media.StreamGeometry
    $ctx = $g.Open()
    $ctx.BeginFigure((New-Object System.Windows.Point($c, $p)), $true, $true)
    $ctx.LineTo((New-Object System.Windows.Point(($w - $p), $p)), $true, $false)
    $ctx.LineTo((New-Object System.Windows.Point(($w - $p), ($h - $c))), $true, $false)
    $ctx.LineTo((New-Object System.Windows.Point(($w - $c), ($h - $p))), $true, $false)
    $ctx.LineTo((New-Object System.Windows.Point($p, ($h - $p))), $true, $false)
    $ctx.LineTo((New-Object System.Windows.Point($p, $c)), $true, $false)
    $ctx.Close(); $g.Freeze()
    $path.Data = $g
}
$Ui.BtnLaunch.Add_Loaded({ param($s, $e) Update-ChamferButton $s })
$Ui.BtnLaunch.Add_SizeChanged({ param($s, $e) Update-ChamferButton $s })

Apply-UiFromSettings
Refresh-AllStatus

if ($SelfTest) {
    Write-Output "SELFTEST_OK Title='$($Win.Title)' Game='$($Settings.GameDir)' Summary='$($Ui.LblLaunchSummary.Text -replace '\r?\n', ' | ')' Combos=$($ComboDefs.Count)"
    $Win.Close()
    exit 0
}

[void]$Win.ShowDialog()
