#Requires -Version 5.1
<#
  CPVR Dev Console - Native WPF GUI for building, switching branches/mods, snapshotting,
  deploying, launching VR, and one-click reverting Cyberpunk 2077 VR mod builds (v0.3.1.5+ Rust layout).
#>

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName Microsoft.VisualBasic

# Tiny .NET helper for windowless, deadlock-free, live-streaming stdout+stderr process execution
Add-Type -TypeDefinition @"
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Diagnostics;

public static class CpvrProcessRunner {
    public static int Run(string fileName, string arguments, string workingDir, ConcurrentQueue<string> log, IDictionary state) {
        var psi = new ProcessStartInfo {
            FileName = fileName,
            Arguments = arguments,
            WorkingDirectory = string.IsNullOrEmpty(workingDir) ? Environment.CurrentDirectory : workingDir,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        using (var p = new Process { StartInfo = psi }) {
            p.OutputDataReceived += (s, e) => { if (e.Data != null) log.Enqueue(e.Data); };
            p.ErrorDataReceived  += (s, e) => { if (e.Data != null) log.Enqueue(e.Data); };
            p.Start();
            if (state != null) state["ActivePid"] = p.Id;
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            p.WaitForExit();
            return p.ExitCode;
        }
    }
}
"@

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$SettingsPath = Join-Path $ScriptDir 'cpvr_dev_settings.json'

# Auto-detect whether PlayStation VR2 App is installed on this PC
$DefaultPsvr2 = Test-Path -LiteralPath 'C:\Program Files (x86)\Steam\steamapps\common\PlayStation VR2 App\PlayStationVR2App\PlayStationVR2App.exe'

# Default configuration
$Config = [ordered]@{
    GameRoot      = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077'
    RepoRoot      = 'C:\Dev\cyberpunk-vr-port'
    BackupRoot    = 'C:\CP2077_VR_Backups'
    BuildDir      = 'build\patchday\sdk25-build'
    KeepSettings  = $true
    LaunchPsvr2   = $DefaultPsvr2
    LaunchSteamVr = $true
    BuildModeIdx  = 0
}

if (Test-Path -LiteralPath $SettingsPath) {
    try {
        $loaded = Get-Content -LiteralPath $SettingsPath -Raw | ConvertFrom-Json
        foreach ($k in @($Config.Keys)) {
            if ($null -ne $loaded.PSObject.Properties[$k]) { $Config[$k] = $loaded.$k }
        }
    } catch { }
}

function Save-Config {
    $Config | ConvertTo-Json | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
}

function Get-SafeBranchName([string]$Branch) {
    if ([string]::IsNullOrWhiteSpace($Branch)) { return 'detached' }
    return ($Branch.Trim() -replace '[^a-zA-Z0-9._-]', '__')
}

# --- XAML Dark Cyberpunk UI (100% pure ASCII + XML entities for PS 5.1 encoding safety) ---
[xml]$Xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="CPVR Dev Console - Cyberpunk 2077 VR Mod"
        Height="800" Width="980" MinHeight="660" MinWidth="840"
        WindowStartupLocation="CenterScreen"
        Background="#0F1117" Foreground="#E6EDF3" FontFamily="Segoe UI">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Background" Value="#21262D"/>
            <Setter Property="Foreground" Value="#E6EDF3"/>
            <Setter Property="BorderBrush" Value="#30363D"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,7"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.72"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.40"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="TextBox">
            <Setter Property="Background" Value="#161B22"/>
            <Setter Property="Foreground" Value="#E6EDF3"/>
            <Setter Property="BorderBrush" Value="#30363D"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="CaretBrush" Value="#FCEE0A"/>
        </Style>

        <Style TargetType="ComboBox">
            <Setter Property="Background" Value="#161B22"/>
            <Setter Property="Foreground" Value="#111111"/>
            <Setter Property="BorderBrush" Value="#30363D"/>
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="FontSize" Value="12.5"/>
        </Style>
    </Window.Resources>

    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- Header & Status Pills -->
        <Border Grid.Row="0" Background="#161B22" BorderBrush="#30363D" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,0,0,12">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                    <TextBlock Text="CYBERPUNK 2077 VR - DEV CONSOLE" FontSize="17" FontWeight="Bold" Foreground="#FCEE0A"/>
                    <TextBlock x:Name="TxtGitInfo" Text="Git: checking..." FontSize="12" Foreground="#8B949E" Margin="0,3,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Border x:Name="BadgeInstall" Background="#21262D" CornerRadius="12" Padding="10,4" Margin="0,0,8,0">
                        <TextBlock x:Name="TxtInstallState" Text="CHECKING..." FontSize="12" FontWeight="Bold" Foreground="#E6EDF3"/>
                    </Border>
                    <Border x:Name="BadgeGame" Background="#21262D" CornerRadius="12" Padding="10,4" Margin="0,0,8,0">
                        <TextBlock x:Name="TxtGameState" Text="GAME: ?" FontSize="12" FontWeight="Bold" Foreground="#E6EDF3"/>
                    </Border>
                    <Button x:Name="BtnRefresh" Content="&#x21BB; Refresh" Padding="10,4" FontSize="12"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Paths Panel -->
        <Border Grid.Row="1" Background="#161B22" BorderBrush="#30363D" BorderThickness="1" CornerRadius="8" Padding="12" Margin="0,0,0,12">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="95"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <TextBlock Grid.Row="0" Grid.Column="0" Text="Game Root:" VerticalAlignment="Center" Foreground="#8B949E"/>
                <TextBox   Grid.Row="0" Grid.Column="1" x:Name="TxtGameRoot" Margin="0,0,8,6"/>
                <Button    Grid.Row="0" Grid.Column="2" x:Name="BtnBrowseGame" Content="..." Width="36" Margin="0,0,0,6"/>

                <TextBlock Grid.Row="1" Grid.Column="0" Text="Repo Root:" VerticalAlignment="Center" Foreground="#8B949E"/>
                <TextBox   Grid.Row="1" Grid.Column="1" x:Name="TxtRepoRoot" Margin="0,0,8,6"/>
                <Button    Grid.Row="1" Grid.Column="2" x:Name="BtnBrowseRepo" Content="..." Width="36" Margin="0,0,0,6"/>

                <TextBlock Grid.Row="2" Grid.Column="0" Text="Backup Root:" VerticalAlignment="Center" Foreground="#8B949E"/>
                <TextBox   Grid.Row="2" Grid.Column="1" x:Name="TxtBackupRoot" Margin="0,0,8,0"/>
                <Button    Grid.Row="2" Grid.Column="2" x:Name="BtnBrowseBackup" Content="..." Width="36"/>
            </Grid>
        </Border>

        <!-- Action Cards -->
        <Grid Grid.Row="2" Margin="0,0,0,12">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <!-- Left Card: Active Mod / Branch & Build -->
            <Border Grid.Column="0" Background="#161B22" BorderBrush="#30363D" BorderThickness="1" CornerRadius="8" Padding="12">
                <StackPanel>
                    <TextBlock Text="ACTIVE MOD / BRANCH &amp; BUILD" FontSize="11.5" FontWeight="Bold" Foreground="#00F0FF" Margin="0,0,0,8"/>
                    <Grid Margin="0,0,0,4">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <ComboBox Grid.Column="0" x:Name="CmbBranch" Margin="0,0,6,0"/>
                        <Button   Grid.Column="1" x:Name="BtnSwitchBranch" Content="Switch" Padding="10,5" FontSize="12" Margin="0,0,6,0"/>
                        <Button   Grid.Column="2" x:Name="BtnNewBranch" Content="+ New" Padding="10,5" FontSize="12"/>
                    </Grid>
                    <TextBlock x:Name="TxtBranchCache" Text="Cached build: checking..." FontSize="11.5" Foreground="#8B949E" Margin="2,0,0,10"/>

                    <ComboBox x:Name="CmbBuildMode" Margin="0,0,0,10">
                        <ComboBoxItem Content="Fast Build (cargo xtask build --fast)"/>
                        <ComboBoxItem Content="Fast Plugin-Only (--fast --plugin-only)"/>
                        <ComboBoxItem Content="Full Release (cargo xtask build --config Release)"/>
                    </ComboBox>
                    <UniformGrid Columns="2" Margin="0,0,0,8">
                        <Button x:Name="BtnBuild" Content="Build" Margin="0,0,4,0" Background="#1F6FEB" BorderBrush="#388BFD"/>
                        <Button x:Name="BtnBuildDeploy" Content="Build + Deploy" Margin="4,0,0,0" Background="#238636" BorderBrush="#2EA043"/>
                    </UniformGrid>
                    <UniformGrid Columns="3">
                        <Button x:Name="BtnFetch" Content="Fetch All" Margin="0,0,3,0"/>
                        <Button x:Name="BtnPull" Content="Pull Branch" Margin="3,0,3,0"/>
                        <Button x:Name="BtnTests" Content="Rust Unit Tests" Margin="3,0,0,0"/>
                    </UniformGrid>
                </StackPanel>
            </Border>

            <!-- Right Card: Snapshot / Deploy / Launch / Revert -->
            <Border Grid.Column="2" Background="#161B22" BorderBrush="#30363D" BorderThickness="1" CornerRadius="8" Padding="12">
                <StackPanel>
                    <TextBlock Text="SAFETY &amp; DEPLOYMENT" FontSize="11.5" FontWeight="Bold" Foreground="#FCEE0A" Margin="0,0,0,8"/>
                    <UniformGrid Columns="2" Margin="0,0,0,8">
                        <Button x:Name="BtnSnapshot" Content="Snapshot Known-Good" Margin="0,0,4,0"/>
                        <Button x:Name="BtnDeploy" Content="Deploy Active Branch" Margin="4,0,0,0" Background="#1F6FEB" BorderBrush="#388BFD"/>
                    </UniformGrid>
                    <Button x:Name="BtnLaunchTest" Content="Launch VR Test"
                            Background="#6E40C9" BorderBrush="#8957E5" Foreground="#FFFFFF"
                            FontWeight="Bold" Padding="12,8" Margin="0,0,0,6"/>
                    <StackPanel Orientation="Horizontal" Margin="2,0,0,8">
                        <CheckBox x:Name="ChkLaunchPsvr2" Content="Start PSVR2 App" Foreground="#8B949E" FontSize="11.5" Margin="0,0,14,0"/>
                        <CheckBox x:Name="ChkLaunchSteamVr" Content="Start SteamVR" Foreground="#8B949E" FontSize="11.5"/>
                    </StackPanel>
                    <Button x:Name="BtnRevert" Content="&#x21A9; ONE-CLICK REVERT TO KNOWN-GOOD"
                            Background="#B62324" BorderBrush="#F85149" Foreground="#FFFFFF"
                            FontWeight="Bold" Padding="12,8" Margin="0,0,0,8"/>
                    <CheckBox x:Name="ChkKeepSettings" Content="Per-branch Test Settings Profile (isolated from Known-Good)"
                              Foreground="#C9D1D9" FontSize="12"/>
                </StackPanel>
            </Border>
        </Grid>

        <!-- Live Console Output -->
        <Border Grid.Row="3" Background="#0A0D12" BorderBrush="#30363D" BorderThickness="1" CornerRadius="8" Padding="8">
            <Grid>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                </Grid.RowDefinitions>
                <DockPanel Grid.Row="0" Margin="2,0,2,6">
                    <TextBlock Text="OUTPUT LOG" FontSize="11" FontWeight="Bold" Foreground="#8B949E" VerticalAlignment="Center"/>
                    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                        <Button x:Name="BtnCancel" Content="Cancel" Padding="8,3" FontSize="11.5" Background="#6E2B2B" BorderBrush="#F85149" IsEnabled="False" Margin="0,0,6,0"/>
                        <Button x:Name="BtnClearLog" Content="Clear" Padding="8,3" FontSize="11.5"/>
                    </StackPanel>
                </DockPanel>
                <TextBox Grid.Row="1" x:Name="TxtLog" IsReadOnly="True" AcceptsReturn="True"
                         VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
                         Background="#0A0D12" Foreground="#C9D1D9" BorderThickness="0"
                         FontFamily="Consolas" FontSize="12" TextWrapping="NoWrap"/>
            </Grid>
        </Border>

        <!-- Footer Quick Links -->
        <DockPanel Grid.Row="4" Margin="0,10,0,0">
            <TextBlock x:Name="TxtFooter" Text="Ready." Foreground="#8B949E" VerticalAlignment="Center" FontSize="12"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="BtnOpenLog"     Content="Open Game Log"    Padding="10,4" FontSize="12" Margin="0,0,6,0"/>
                <Button x:Name="BtnOpenGame"    Content="Open Game Folder" Padding="10,4" FontSize="12" Margin="0,0,6,0"/>
                <Button x:Name="BtnOpenBackups" Content="Open Backups"     Padding="10,4" FontSize="12"/>
            </StackPanel>
        </DockPanel>
    </Grid>
</Window>
"@

$Reader = New-Object System.Xml.XmlNodeReader $Xaml
$Window = [Windows.Markup.XamlReader]::Load($Reader)

# Wire controls
$Controls = @{}
foreach ($name in @(
    'TxtGitInfo','BadgeInstall','TxtInstallState','BadgeGame','TxtGameState','BtnRefresh',
    'TxtGameRoot','BtnBrowseGame','TxtRepoRoot','BtnBrowseRepo','TxtBackupRoot','BtnBrowseBackup',
    'CmbBranch','BtnSwitchBranch','BtnNewBranch','TxtBranchCache',
    'CmbBuildMode','BtnBuild','BtnBuildDeploy','BtnFetch','BtnPull','BtnTests',
    'BtnSnapshot','BtnDeploy','BtnLaunchTest','ChkLaunchPsvr2','ChkLaunchSteamVr','BtnRevert','ChkKeepSettings',
    'BtnCancel','BtnClearLog','TxtLog','TxtFooter','BtnOpenLog','BtnOpenGame','BtnOpenBackups'
)) {
    $Controls[$name] = $Window.FindName($name)
}

# Populate saved settings
$Controls['TxtGameRoot'].Text            = $Config['GameRoot']
$Controls['TxtRepoRoot'].Text            = $Config['RepoRoot']
$Controls['TxtBackupRoot'].Text          = $Config['BackupRoot']
$Controls['ChkKeepSettings'].IsChecked   = [bool]$Config['KeepSettings']
$Controls['ChkLaunchPsvr2'].IsChecked    = [bool]$Config['LaunchPsvr2']
$Controls['ChkLaunchSteamVr'].IsChecked  = [bool]$Config['LaunchSteamVr']
$Controls['CmbBuildMode'].SelectedIndex  = [int]$Config['BuildModeIdx']

# Shared async state
$LogQueue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
$State = [hashtable]::Synchronized(@{
    Busy       = $false
    ActivePid  = $null
    PowerShell = $null
    Async      = $null
    TaskName   = ''
})

function Append-Log([string]$Line) {
    $Controls['TxtLog'].AppendText("$Line`r`n")
    $Controls['TxtLog'].ScrollToEnd()
}

function Sync-ConfigFromUI {
    $Config['GameRoot']      = $Controls['TxtGameRoot'].Text.Trim()
    $Config['RepoRoot']      = $Controls['TxtRepoRoot'].Text.Trim()
    $Config['BackupRoot']    = $Controls['TxtBackupRoot'].Text.Trim()
    $Config['KeepSettings']  = [bool]$Controls['ChkKeepSettings'].IsChecked
    $Config['LaunchPsvr2']   = [bool]$Controls['ChkLaunchPsvr2'].IsChecked
    $Config['LaunchSteamVr'] = [bool]$Controls['ChkLaunchSteamVr'].IsChecked
    $Config['BuildModeIdx']  = [int]$Controls['CmbBuildMode'].SelectedIndex
    Save-Config
}

function Get-FileSha([string]$Path) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Update-BranchCacheHint {
    $backupRoot = $Controls['TxtBackupRoot'].Text.Trim()
    $repoRoot   = $Controls['TxtRepoRoot'].Text.Trim()
    $selBranch  = [string]$Controls['CmbBranch'].SelectedItem
    if ([string]::IsNullOrWhiteSpace($selBranch)) {
        $Controls['TxtBranchCache'].Text = 'Cached build: none selected'
        return
    }
    $safe = Get-SafeBranchName $selBranch
    $metaPath = Join-Path $backupRoot "builds\$safe\build.json"
    if (Test-Path -LiteralPath $metaPath -PathType Leaf) {
        try {
            $bm = Get-Content -LiteralPath $metaPath -Raw | ConvertFrom-Json
            $branchHead = (& git -C $repoRoot rev-parse --short $selBranch 2>$null)
            $fresh = if ($branchHead -and $bm.Commit -eq $branchHead) { 'up to date' } else { "built @ $($bm.Commit), branch @ $branchHead" }
            $Controls['TxtBranchCache'].Text = "Cached build: $($bm.Profile) ($fresh)"
        } catch {
            $Controls['TxtBranchCache'].Text = 'Cached build: unreadable metadata'
        }
    } else {
        $Controls['TxtBranchCache'].Text = 'Cached build: none yet (run Build or Build + Deploy)'
    }
}

function Refresh-Branches([string]$CurrentBranch) {
    $repoRoot = $Controls['TxtRepoRoot'].Text.Trim()
    $prevSel = [string]$Controls['CmbBranch'].SelectedItem
    $Controls['CmbBranch'].Items.Clear()
    if (!(Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
        $Controls['TxtBranchCache'].Text = 'Cached build: repo not found'
        return
    }
    try {
        $branches = @(& git -C $repoRoot for-each-ref --format="%(refname:short)" refs/heads/ 2>$null | Where-Object { $_ -and $_.Trim() -ne '' })
        foreach ($b in $branches) { [void]$Controls['CmbBranch'].Items.Add($b.Trim()) }
        if ($CurrentBranch -and $Controls['CmbBranch'].Items.Contains($CurrentBranch)) {
            $Controls['CmbBranch'].SelectedItem = $CurrentBranch
        } elseif ($prevSel -and $Controls['CmbBranch'].Items.Contains($prevSel)) {
            $Controls['CmbBranch'].SelectedItem = $prevSel
        } elseif ($Controls['CmbBranch'].Items.Count -gt 0) {
            $Controls['CmbBranch'].SelectedIndex = 0
        }
    } catch { }
    Update-BranchCacheHint
}

function Update-Status {
    $gameRoot   = $Controls['TxtGameRoot'].Text.Trim()
    $repoRoot   = $Controls['TxtRepoRoot'].Text.Trim()
    $backupRoot = $Controls['TxtBackupRoot'].Text.Trim()

    # 1. Game running check
    $running = $null -ne (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue)
    $bc = [Windows.Media.BrushConverter]::new()
    if ($running) {
        $Controls['TxtGameState'].Text = 'GAME: RUNNING'
        $Controls['BadgeGame'].Background = $bc.ConvertFrom('#7D1A1A')
    } else {
        $Controls['TxtGameState'].Text = 'GAME: STOPPED'
        $Controls['BadgeGame'].Background = $bc.ConvertFrom('#1B4332')
    }

    # 2. Install state check (with deployed branch/commit identity)
    $liveDll      = Join-Path $gameRoot 'cyberpunkvrport\cyberpunkvrport.dll'
    $goldMeta     = Join-Path $backupRoot 'known-good\snapshot.json'
    $deployedMeta = Join-Path $backupRoot 'deployed.json'
    if (!(Test-Path -LiteralPath $goldMeta)) {
        $Controls['TxtInstallState'].Text = 'NO SNAPSHOT YET'
        $Controls['BadgeInstall'].Background = $bc.ConvertFrom('#6E4B1F')
    } else {
        try {
            $meta = Get-Content -LiteralPath $goldMeta -Raw | ConvertFrom-Json
            $liveSha = Get-FileSha $liveDll
            if ($liveSha -and $liveSha -eq $meta.PluginSha) {
                $Controls['TxtInstallState'].Text = 'KNOWN-GOOD'
                $Controls['BadgeInstall'].Background = $bc.ConvertFrom('#1B4332')
            } else {
                $label = 'TEST BUILD'
                if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) {
                    try {
                        $dm = Get-Content -LiteralPath $deployedMeta -Raw | ConvertFrom-Json
                        if ($dm.PluginSha -eq $liveSha -and $dm.Branch) {
                            $shortBr = if ($dm.Branch.Length -gt 24) { $dm.Branch.Substring(0, 21) + '...' } else { $dm.Branch }
                            $label = "TEST: $shortBr @ $($dm.Commit)"
                        }
                    } catch { }
                }
                $Controls['TxtInstallState'].Text = $label
                $Controls['BadgeInstall'].Background = $bc.ConvertFrom('#1F4E79')
            }
        } catch {
            $Controls['TxtInstallState'].Text = 'SNAPSHOT ERROR'
            $Controls['BadgeInstall'].Background = $bc.ConvertFrom('#7D1A1A')
        }
    }

    # 3. Git info & branch dropdown
    $curBranch = $null
    if (Test-Path -LiteralPath (Join-Path $repoRoot '.git')) {
        try {
            $curBranch = (& git -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
            $commit    = (& git -C $repoRoot rev-parse --short HEAD 2>$null)
            $dirtyCnt  = @(& git -C $repoRoot status --porcelain 2>$null | Where-Object { $_ -ne '' }).Count
            $dirtyTag  = if ($dirtyCnt -gt 0) { "  [$dirtyCnt uncommitted]" } else { '' }
            $Controls['TxtGitInfo'].Text = "Git: $curBranch @ $commit$dirtyTag  |  Repo: $repoRoot"
        } catch {
            $Controls['TxtGitInfo'].Text = "Git: unable to read repo"
        }
    } else {
        $Controls['TxtGitInfo'].Text = "Git: repo not found at $repoRoot"
    }
    Refresh-Branches $curBranch

    # Enable/disable buttons
    $busy = $State.Busy
    foreach ($b in @('BtnSwitchBranch','BtnNewBranch','BtnBuild','BtnBuildDeploy','BtnFetch','BtnPull','BtnTests','BtnSnapshot','BtnDeploy','BtnLaunchTest','BtnRevert')) {
        $Controls[$b].IsEnabled = !$busy
    }
    if ($running -and !$busy) {
        foreach ($b in @('BtnSnapshot','BtnDeploy','BtnLaunchTest','BtnRevert','BtnBuildDeploy')) {
            $Controls[$b].IsEnabled = $false
        }
    }
    $Controls['BtnCancel'].IsEnabled = $busy
}

function Start-BgTask([string]$Name, [scriptblock]$Work, [hashtable]$ExtraArgs = $null) {
    if ($State.Busy) { return }
    try {
        Sync-ConfigFromUI
        $cfgCopy = @{}
        foreach ($k in $Config.Keys) { $cfgCopy[$k] = $Config[$k] }
        if ($ExtraArgs) {
            foreach ($k in $ExtraArgs.Keys) { $cfgCopy[$k] = $ExtraArgs[$k] }
        }

        $State.Busy = $true
        $State.TaskName = $Name
        $State.ActivePid = $null
        $Controls['TxtFooter'].Text = "Running: $Name ..."
        Append-Log "==================== $Name ($(Get-Date -Format 'HH:mm:ss')) ===================="
        Update-Status

        $ps = [PowerShell]::Create()
        $null = $ps.AddScript($Work.ToString()).AddArgument($cfgCopy).AddArgument($LogQueue).AddArgument($State)
        $State.PowerShell = $ps
        $State.Async = $ps.BeginInvoke()
    } catch {
        $State.Busy = $false
        Append-Log "[ERROR] Failed to start ${Name}: $($_.Exception.Message)"
        $Controls['TxtFooter'].Text = "$Name failed to start."
        Update-Status
    }
}

# UI Timer to drain logs, detect background task completion, and watch game state
$Script:TickCount = 0
$Script:LastGameRunning = $null
$Timer = New-Object System.Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(100)
$Timer.Add_Tick({
    $line = $null
    $batch = New-Object System.Text.StringBuilder
    $count = 0
    while ($count -lt 80 -and $LogQueue.TryDequeue([ref]$line)) {
        [void]$batch.AppendLine($line)
        $count++
    }
    if ($batch.Length -gt 0) {
        $Controls['TxtLog'].AppendText($batch.ToString())
        $Controls['TxtLog'].ScrollToEnd()
    }

    $Script:TickCount++
    if (!$State.Busy -and ($Script:TickCount % 20 -eq 0)) {
        $nowRunning = $null -ne (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue)
        if ($nowRunning -ne $Script:LastGameRunning) {
            $Script:LastGameRunning = $nowRunning
            Update-Status
        }
    }

    if ($State.Busy -and $State.Async -and $State.Async.IsCompleted) {
        try {
            $State.PowerShell.EndInvoke($State.Async) | Out-Null
            if ($State.PowerShell.Streams.Error.Count -gt 0) {
                foreach ($err in $State.PowerShell.Streams.Error) {
                    Append-Log "[ERROR] $err"
                }
                $Controls['TxtFooter'].Text = "$($State.TaskName) finished with errors."
            } else {
                $Controls['TxtFooter'].Text = "$($State.TaskName) completed."
            }
        } catch {
            Append-Log "[ERROR] $($_.Exception.Message)"
            $Controls['TxtFooter'].Text = "$($State.TaskName) failed."
        } finally {
            $State.PowerShell.Dispose()
            $State.PowerShell = $null
            $State.Async = $null
            $State.ActivePid = $null
            $State.Busy = $false
            Update-Status
        }
    }
})
$Timer.Start()

# --- Shared Background Work Blocks ---
$DoBuild = {
    param($cfg, $q, $st)
    $repoRoot   = $cfg['RepoRoot']
    $backupRoot = $cfg['BackupRoot']
    $buildDir   = $cfg['BuildDir']
    $rustDir    = Join-Path $repoRoot 'rust'

    $branch = (& git -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
    $commit = (& git -C $repoRoot rev-parse --short HEAD 2>$null)
    $safeBr = if ([string]::IsNullOrWhiteSpace($branch)) { 'detached' } else { ($branch.Trim() -replace '[^a-zA-Z0-9._-]', '__') }

    $profileLabel = switch ([int]$cfg['BuildModeIdx']) {
        0 { 'fast' }
        1 { 'fast-plugin-only' }
        default { 'release' }
    }
    $buildArgs = switch ([int]$cfg['BuildModeIdx']) {
        0 { 'xtask build --fast' }
        1 { 'xtask build --fast --plugin-only' }
        default { 'xtask build --config Release' }
    }
    $q.Enqueue("[build] branch=$branch @ $commit | cargo $buildArgs")
    $code = [CpvrProcessRunner]::Run('cargo', $buildArgs, $rustDir, $q, $st)
    if ($code -ne 0) { throw "Build failed with exit code $code" }

    # Cache built binaries per branch so switching back to this mod allows instant re-deploy
    $releaseOut = Join-Path $repoRoot "$buildDir\bin\red4ext\plugins\cyberpunkvrport\Release"
    $cacheDir   = Join-Path $backupRoot "builds\$safeBr"
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
    foreach ($f in @('cyberpunkvrport.dll', 'XINPUT9_1_0.dll', 'nvngx.dll_dlssnr.dll')) {
        $src = Join-Path $releaseOut $f
        if (Test-Path -LiteralPath $src -PathType Leaf) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $cacheDir $f) -Force
        }
    }
    $dllSha = (Get-FileHash -LiteralPath (Join-Path $cacheDir 'cyberpunkvrport.dll') -Algorithm SHA256).Hash.ToLower()
    @{
        Branch    = $branch
        Commit    = $commit
        Profile   = $profileLabel
        PluginSha = $dllSha
        BuiltAt   = (Get-Date).ToString('o')
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $cacheDir 'build.json') -Encoding UTF8
    $q.Enqueue("[OK] Build succeeded & cached for '$branch' @ $commit (SHA: $($dllSha.Substring(0,12)))")
}

$DoDeploy = {
    param($cfg, $q, $st)
    $gameRoot     = $cfg['GameRoot']
    $repoRoot     = $cfg['RepoRoot']
    $backupRoot   = $cfg['BackupRoot']
    $buildDir     = $cfg['BuildDir']
    $isolate      = [bool]$cfg['KeepSettings']
    $goldenDir    = Join-Path $backupRoot 'known-good'
    $deployedMeta = Join-Path $backupRoot 'deployed.json'
    $gameUserJson = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'

    if (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Close Cyberpunk2077.exe first!' }
    $goldMetaPath = Join-Path $goldenDir 'snapshot.json'
    if (!(Test-Path -LiteralPath $goldMetaPath)) {
        throw 'No known-good snapshot found! Click "Snapshot Known-Good" first.'
    }

    $branch = (& git -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
    $commit = (& git -C $repoRoot rev-parse --short HEAD 2>$null)
    $safeBr = if ([string]::IsNullOrWhiteSpace($branch)) { 'detached' } else { ($branch.Trim() -replace '[^a-zA-Z0-9._-]', '__') }

    # Prefer this branch's cached build so we never accidentally deploy another branch's stale build\ DLL
    $cacheDir  = Join-Path $backupRoot "builds\$safeBr"
    $cacheMeta = Join-Path $cacheDir 'build.json'
    $sourceDir = $null
    $deployCommit = $commit
    if (Test-Path -LiteralPath $cacheMeta -PathType Leaf) {
        $bm = Get-Content -LiteralPath $cacheMeta -Raw | ConvertFrom-Json
        $sourceDir = $cacheDir
        $deployCommit = $bm.Commit
        if ($bm.Commit -ne $commit) {
            $q.Enqueue("[!] Note: cached build for '$branch' is @ $($bm.Commit), repo HEAD is @ $commit (run Build + Deploy for latest code).")
        } else {
            $q.Enqueue("[i] Using cached build for '$branch' @ $commit ($($bm.Profile)).")
        }
    } else {
        # Fallback to build\ only if no cached builds exist yet at all (first-time user upgrading from v1)
        $anyCache = Test-Path -LiteralPath (Join-Path $backupRoot 'builds')
        $fallback = Join-Path $repoRoot "$buildDir\bin\red4ext\plugins\cyberpunkvrport\Release"
        if (!$anyCache -and (Test-Path -LiteralPath (Join-Path $fallback 'cyberpunkvrport.dll') -PathType Leaf)) {
            $sourceDir = $fallback
            $q.Enqueue("[i] Using initial build output from $fallback.")
        } else {
            throw "No cached build found for branch '$branch'. Click 'Build + Deploy' to compile this mod first."
        }
    }

    # If switching directly from another deployed test branch, save the outgoing branch's settings first
    $prevBranch = $null
    if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) {
        try {
            $prev = Get-Content -LiteralPath $deployedMeta -Raw | ConvertFrom-Json
            $prevBranch = $prev.Branch
        } catch { }
    }
    if ($isolate -and $prevBranch -and $prevBranch -ne $branch) {
        $prevSafe   = ($prevBranch.Trim() -replace '[^a-zA-Z0-9._-]', '__')
        $prevProf   = Join-Path $backupRoot "test-settings\branches\$prevSafe"
        $prevCfgDir = Join-Path $prevProf 'config'
        New-Item -ItemType Directory -Path $prevCfgDir -Force | Out-Null
        $cfgSrcDir  = Join-Path $gameRoot 'cyberpunkvrport\config'
        if (Test-Path -LiteralPath $cfgSrcDir) {
            Get-ChildItem -LiteralPath $cfgSrcDir -File | Where-Object { $_.Name -notlike 'UserSettings*.json' -and $_.Name -ne 'archive.yaml' } | ForEach-Object {
                Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $prevCfgDir $_.Name) -Force
            }
        }
        if (Test-Path -LiteralPath $gameUserJson -PathType Leaf) {
            Copy-Item -LiteralPath $gameUserJson -Destination (Join-Path $prevProf 'UserSettings.json') -Force
        }
        $q.Enqueue("[i] Saved outgoing branch '$prevBranch' settings before switching.")
    }

    # Copy binaries with SHA256 verification
    $pairs = @(
        @{ Src = Join-Path $sourceDir 'cyberpunkvrport.dll';  Dst = Join-Path $gameRoot 'cyberpunkvrport\cyberpunkvrport.dll' },
        @{ Src = Join-Path $sourceDir 'XINPUT9_1_0.dll';      Dst = Join-Path $gameRoot 'bin\x64\XINPUT9_1_0.dll' },
        @{ Src = Join-Path $sourceDir 'nvngx.dll_dlssnr.dll'; Dst = Join-Path $gameRoot 'cyberpunkvrport\nvngx.dll_dlssnr.dll' }
    )
    $deployedSha = ''
    foreach ($p in $pairs) {
        if (Test-Path -LiteralPath $p.Src -PathType Leaf) {
            Copy-Item -LiteralPath $p.Src -Destination $p.Dst -Force
            $s1 = (Get-FileHash -LiteralPath $p.Src -Algorithm SHA256).Hash
            $s2 = (Get-FileHash -LiteralPath $p.Dst -Algorithm SHA256).Hash
            if ($s1 -ne $s2) { throw "SHA256 mismatch on $($p.Dst)" }
            if ($p.Src.EndsWith('cyberpunkvrport.dll')) { $deployedSha = $s2.ToLower() }
            $q.Enqueue("[+] Deployed $(Split-Path -Leaf $p.Dst) (SHA: $($s2.Substring(0,12).ToLower()))")
        }
    }

    # Record exactly which mod/branch is now live in the game folder
    @{
        Branch     = $branch
        Commit     = $deployCommit
        PluginSha  = $deployedSha
        DeployedAt = (Get-Date).ToString('o')
    } | ConvertTo-Json | Set-Content -LiteralPath $deployedMeta -Encoding UTF8

    # Per-branch Test Settings Profile (isolated from Known-Good and from other branches)
    if ($isolate) {
        $cfgSrcDir  = Join-Path $gameRoot 'cyberpunkvrport\config'
        $brProfDir  = Join-Path $backupRoot "test-settings\branches\$safeBr"
        $brCfgDir   = Join-Path $brProfDir 'config'
        $brJson     = Join-Path $brProfDir 'UserSettings.json'
        if (!(Test-Path -LiteralPath $brProfDir)) {
            # Seed new branch profile from Known-Good golden settings
            New-Item -ItemType Directory -Path $brCfgDir -Force | Out-Null
            $goldCfgDir = Join-Path $goldenDir 'cyberpunkvrport\config'
            if (Test-Path -LiteralPath $goldCfgDir) {
                Get-ChildItem -LiteralPath $goldCfgDir -File | Where-Object { $_.Name -notlike 'UserSettings*.json' -and $_.Name -ne 'archive.yaml' } | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $brCfgDir $_.Name) -Force
                }
            }
            $goldJson = Join-Path $goldenDir 'game-settings\UserSettings.json'
            if (Test-Path -LiteralPath $goldJson -PathType Leaf) {
                Copy-Item -LiteralPath $goldJson -Destination $brJson -Force
            }
            $q.Enqueue("[i] Seeded isolated settings profile for '$branch' from Known-Good.")
        }
        if ($prevBranch -ne $branch) {
            if (Test-Path -LiteralPath $brCfgDir) {
                Get-ChildItem -LiteralPath $brCfgDir -File | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $cfgSrcDir $_.Name) -Force
                }
            }
            if (Test-Path -LiteralPath $brJson -PathType Leaf) {
                Copy-Item -LiteralPath $brJson -Destination $gameUserJson -Force
            }
            $q.Enqueue("[i] Loaded isolated settings profile for '$branch'.")
        } else {
            $q.Enqueue("[i] Re-deployed '$branch' -- kept active settings in place.")
        }
    }
    $q.Enqueue("[OK] Deployed '$branch' @ $deployCommit.")
}

# --- Button Handlers ---
function Pick-Folder([System.Windows.Controls.TextBox]$Box) {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.SelectedPath = $Box.Text
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $Box.Text = $dlg.SelectedPath
        Sync-ConfigFromUI
        Update-Status
    }
}

$Controls['BtnBrowseGame'].Add_Click({ Pick-Folder $Controls['TxtGameRoot'] })
$Controls['BtnBrowseRepo'].Add_Click({ Pick-Folder $Controls['TxtRepoRoot'] })
$Controls['BtnBrowseBackup'].Add_Click({ Pick-Folder $Controls['TxtBackupRoot'] })
$Controls['BtnRefresh'].Add_Click({ Sync-ConfigFromUI; Update-Status })
$Controls['BtnClearLog'].Add_Click({ $Controls['TxtLog'].Clear() })
$Controls['CmbBranch'].Add_SelectionChanged({ Update-BranchCacheHint })

$Controls['BtnCancel'].Add_Click({
    if ($State.ActivePid) {
        try {
            & taskkill /PID $State.ActivePid /T /F 2>$null | Out-Null
            Append-Log "[!] Cancelled process tree (PID $($State.ActivePid))."
        } catch { }
    }
})

$Controls['BtnSwitchBranch'].Add_Click({
    $target = [string]$Controls['CmbBranch'].SelectedItem
    if ([string]::IsNullOrWhiteSpace($target)) { return }
    $repoRoot = $Controls['TxtRepoRoot'].Text.Trim()
    $cur = (& git -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
    if ($cur -eq $target) {
        Append-Log "[i] Already on branch '$target'."
        return
    }
    $dirty = @(& git -C $repoRoot status --porcelain 2>$null | Where-Object { $_ -ne '' })
    $autoStash = $false
    if ($dirty.Count -gt 0) {
        $ans = [System.Windows.MessageBox]::Show(
            "You have $($dirty.Count) uncommitted change(s) on '$cur'.`r`n`r`nClick YES to auto-stash them before switching to '$target', or NO to cancel.",
            'Uncommitted Changes',
            [System.Windows.MessageBoxButton]::YesNo,
            [System.Windows.MessageBoxImage]::Warning
        )
        if ($ans -ne [System.Windows.MessageBoxResult]::Yes) {
            Append-Log "[!] Branch switch cancelled (uncommitted changes on '$cur')."
            return
        }
        $autoStash = $true
    }
    Start-BgTask "Switch Branch -> $target" {
        param($cfg, $q, $st)
        $repo = $cfg['RepoRoot']
        $tgt  = $cfg['TargetBranch']
        if ($cfg['AutoStash']) {
            $cur = (& git -C $repo rev-parse --abbrev-ref HEAD 2>$null)
            $msg = "CPVR-auto: $cur $(Get-Date -Format 'yyyyMMdd-HHmmss')"
            $q.Enqueue("[git] Stashing uncommitted changes ($msg)...")
            $sc = [CpvrProcessRunner]::Run('git', "stash push -u -m `"$msg`"", $repo, $q, $st)
            if ($sc -ne 0) { throw "git stash failed ($sc)" }
        }
        $q.Enqueue("[git] Checking out '$tgt'...")
        $cc = [CpvrProcessRunner]::Run('git', "checkout `"$tgt`"", $repo, $q, $st)
        if ($cc -ne 0) { throw "git checkout failed ($cc)" }
        $q.Enqueue("[OK] Switched to branch '$tgt'.")
    } @{ TargetBranch = $target; AutoStash = $autoStash }
})

$Controls['BtnNewBranch'].Add_Click({
    $repoRoot = $Controls['TxtRepoRoot'].Text.Trim()
    $dirty = @(& git -C $repoRoot status --porcelain 2>$null | Where-Object { $_ -ne '' })
    if ($dirty.Count -gt 0) {
        [System.Windows.MessageBox]::Show(
            "Commit or stash your $($dirty.Count) uncommitted change(s) before creating a new branch.",
            'Working Tree Dirty',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        return
    }
    $name = [Microsoft.VisualBasic.Interaction]::InputBox(
        'Enter new feature/fix branch name (created off main):',
        'New Mod Branch',
        'feat/'
    ).Trim()
    if ([string]::IsNullOrWhiteSpace($name) -or $name -eq 'feat/') { return }
    Start-BgTask "Create Branch $name" {
        param($cfg, $q, $st)
        $repo = $cfg['RepoRoot']
        $br   = $cfg['NewBranch']
        $q.Enqueue("[git] Creating '$br' from main...")
        $cc = [CpvrProcessRunner]::Run('git', "checkout -b `"$br`" main", $repo, $q, $st)
        if ($cc -ne 0) { throw "git checkout -b failed ($cc)" }
        $q.Enqueue("[OK] Created and switched to '$br'.")
    } @{ NewBranch = $name }
})

$Controls['BtnBuild'].Add_Click({ Start-BgTask 'Build' $DoBuild })
$Controls['BtnDeploy'].Add_Click({ Start-BgTask 'Deploy Active Branch' $DoDeploy })

$Controls['BtnBuildDeploy'].Add_Click({
    Start-BgTask 'Build + Deploy' {
        param($cfg, $q, $st)
        # 1. Build & cache
        $repoRoot   = $cfg['RepoRoot']
        $backupRoot = $cfg['BackupRoot']
        $buildDir   = $cfg['BuildDir']
        $rustDir    = Join-Path $repoRoot 'rust'

        $branch = (& git -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
        $commit = (& git -C $repoRoot rev-parse --short HEAD 2>$null)
        $safeBr = if ([string]::IsNullOrWhiteSpace($branch)) { 'detached' } else { ($branch.Trim() -replace '[^a-zA-Z0-9._-]', '__') }

        $profileLabel = switch ([int]$cfg['BuildModeIdx']) {
            0 { 'fast' }
            1 { 'fast-plugin-only' }
            default { 'release' }
        }
        $buildArgs = switch ([int]$cfg['BuildModeIdx']) {
            0 { 'xtask build --fast' }
            1 { 'xtask build --fast --plugin-only' }
            default { 'xtask build --config Release' }
        }
        $q.Enqueue("[build] branch=$branch @ $commit | cargo $buildArgs")
        $code = [CpvrProcessRunner]::Run('cargo', $buildArgs, $rustDir, $q, $st)
        if ($code -ne 0) { throw "Build failed with exit code $code" }

        $releaseOut = Join-Path $repoRoot "$buildDir\bin\red4ext\plugins\cyberpunkvrport\Release"
        $cacheDir   = Join-Path $backupRoot "builds\$safeBr"
        New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
        foreach ($f in @('cyberpunkvrport.dll', 'XINPUT9_1_0.dll', 'nvngx.dll_dlssnr.dll')) {
            $src = Join-Path $releaseOut $f
            if (Test-Path -LiteralPath $src -PathType Leaf) {
                Copy-Item -LiteralPath $src -Destination (Join-Path $cacheDir $f) -Force
            }
        }
        $dllSha = (Get-FileHash -LiteralPath (Join-Path $cacheDir 'cyberpunkvrport.dll') -Algorithm SHA256).Hash.ToLower()
        @{
            Branch    = $branch
            Commit    = $commit
            Profile   = $profileLabel
            PluginSha = $dllSha
            BuiltAt   = (Get-Date).ToString('o')
        } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $cacheDir 'build.json') -Encoding UTF8
        $q.Enqueue("[OK] Build succeeded & cached. Deploying '$branch'...")

        # 2. Deploy
        $gameRoot     = $cfg['GameRoot']
        $isolate      = [bool]$cfg['KeepSettings']
        $goldenDir    = Join-Path $backupRoot 'known-good'
        $deployedMeta = Join-Path $backupRoot 'deployed.json'
        $gameUserJson = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'

        if (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Close Cyberpunk2077.exe first!' }
        if (!(Test-Path -LiteralPath (Join-Path $goldenDir 'snapshot.json'))) {
            throw 'No known-good snapshot found! Click "Snapshot Known-Good" first.'
        }

        $prevBranch = $null
        if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) {
            try { $prevBranch = (Get-Content -LiteralPath $deployedMeta -Raw | ConvertFrom-Json).Branch } catch { }
        }
        if ($isolate -and $prevBranch -and $prevBranch -ne $branch) {
            $prevSafe   = ($prevBranch.Trim() -replace '[^a-zA-Z0-9._-]', '__')
            $prevProf   = Join-Path $backupRoot "test-settings\branches\$prevSafe"
            $prevCfgDir = Join-Path $prevProf 'config'
            New-Item -ItemType Directory -Path $prevCfgDir -Force | Out-Null
            $cfgSrcDir  = Join-Path $gameRoot 'cyberpunkvrport\config'
            if (Test-Path -LiteralPath $cfgSrcDir) {
                Get-ChildItem -LiteralPath $cfgSrcDir -File | Where-Object { $_.Name -notlike 'UserSettings*.json' -and $_.Name -ne 'archive.yaml' } | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $prevCfgDir $_.Name) -Force
                }
            }
            if (Test-Path -LiteralPath $gameUserJson -PathType Leaf) {
                Copy-Item -LiteralPath $gameUserJson -Destination (Join-Path $prevProf 'UserSettings.json') -Force
            }
            $q.Enqueue("[i] Saved outgoing branch '$prevBranch' settings.")
        }

        foreach ($p in @(
            @{ Src = Join-Path $cacheDir 'cyberpunkvrport.dll';  Dst = Join-Path $gameRoot 'cyberpunkvrport\cyberpunkvrport.dll' },
            @{ Src = Join-Path $cacheDir 'XINPUT9_1_0.dll';      Dst = Join-Path $gameRoot 'bin\x64\XINPUT9_1_0.dll' },
            @{ Src = Join-Path $cacheDir 'nvngx.dll_dlssnr.dll'; Dst = Join-Path $gameRoot 'cyberpunkvrport\nvngx.dll_dlssnr.dll' }
        )) {
            if (Test-Path -LiteralPath $p.Src -PathType Leaf) {
                Copy-Item -LiteralPath $p.Src -Destination $p.Dst -Force
                $s2 = (Get-FileHash -LiteralPath $p.Dst -Algorithm SHA256).Hash.Substring(0,12).ToLower()
                $q.Enqueue("[+] Deployed $(Split-Path -Leaf $p.Dst) (SHA: $s2)")
            }
        }

        @{
            Branch     = $branch
            Commit     = $commit
            PluginSha  = $dllSha
            DeployedAt = (Get-Date).ToString('o')
        } | ConvertTo-Json | Set-Content -LiteralPath $deployedMeta -Encoding UTF8

        if ($isolate) {
            $cfgSrcDir = Join-Path $gameRoot 'cyberpunkvrport\config'
            $brProfDir = Join-Path $backupRoot "test-settings\branches\$safeBr"
            $brCfgDir  = Join-Path $brProfDir 'config'
            $brJson    = Join-Path $brProfDir 'UserSettings.json'
            if (!(Test-Path -LiteralPath $brProfDir)) {
                New-Item -ItemType Directory -Path $brCfgDir -Force | Out-Null
                $goldCfgDir = Join-Path $goldenDir 'cyberpunkvrport\config'
                if (Test-Path -LiteralPath $goldCfgDir) {
                    Get-ChildItem -LiteralPath $goldCfgDir -File | Where-Object { $_.Name -notlike 'UserSettings*.json' -and $_.Name -ne 'archive.yaml' } | ForEach-Object {
                        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $brCfgDir $_.Name) -Force
                    }
                }
                $goldJson = Join-Path $goldenDir 'game-settings\UserSettings.json'
                if (Test-Path -LiteralPath $goldJson -PathType Leaf) {
                    Copy-Item -LiteralPath $goldJson -Destination $brJson -Force
                }
                $q.Enqueue("[i] Seeded isolated settings profile for '$branch' from Known-Good.")
            }
            if ($prevBranch -ne $branch) {
                if (Test-Path -LiteralPath $brCfgDir) {
                    Get-ChildItem -LiteralPath $brCfgDir -File | ForEach-Object {
                        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $cfgSrcDir $_.Name) -Force
                    }
                }
                if (Test-Path -LiteralPath $brJson -PathType Leaf) {
                    Copy-Item -LiteralPath $brJson -Destination $gameUserJson -Force
                }
                $q.Enqueue("[i] Loaded isolated settings profile for '$branch'.")
            }
        }
        $q.Enqueue("[OK] Build + Deploy complete for '$branch' @ $commit!")
    }
})

$Controls['BtnSnapshot'].Add_Click({
    Start-BgTask 'Snapshot Known-Good' {
        param($cfg, $q, $st)
        $gameRoot     = $cfg['GameRoot']
        $backupRoot   = $cfg['BackupRoot']
        $goldenDir    = Join-Path $backupRoot 'known-good'
        $deployedMeta = Join-Path $backupRoot 'deployed.json'
        $gameUserJson = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
        $tracked = @(
            'bin\x64\XINPUT9_1_0.dll',
            'bin\x64\openvr_api.dll',
            'bin\x64\nvngx_dlssnr.dll',
            'bin\x64\vrport.ini',
            'engine\config\platform\pc\vrcam_cpu_tweaks.ini'
        )
        if (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Close Cyberpunk2077.exe first!' }
        if (!(Test-Path -LiteralPath (Join-Path $gameRoot 'bin\x64\Cyberpunk2077.exe'))) {
            throw "Invalid GameRoot: $gameRoot"
        }
        $vrSrc = Join-Path $gameRoot 'cyberpunkvrport'
        if (!(Test-Path -LiteralPath $vrSrc)) { throw "Missing $vrSrc -- install working v0.3.1.5+ mod first." }

        if (Test-Path -LiteralPath $goldenDir) {
            $prev = Join-Path $backupRoot ('known-good-prev-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            Move-Item -LiteralPath $goldenDir -Destination $prev
            $q.Enqueue("[i] Archived previous snapshot to $prev")
        }
        New-Item -ItemType Directory -Path $goldenDir -Force | Out-Null

        $q.Enqueue('[+] Mirroring cyberpunkvrport\ (including your Known-Good VR config)...')
        $vrDst = Join-Path $goldenDir 'cyberpunkvrport'
        $rc = [CpvrProcessRunner]::Run('robocopy', "`"$vrSrc`" `"$vrDst`" /MIR /NFL /NDL /NJH /NJS /NC /NS /NP", $gameRoot, $q, $st)
        if ($rc -ge 8) { throw "robocopy failed with exit code $rc" }

        foreach ($rel in $tracked) {
            $src = Join-Path $gameRoot $rel
            if (Test-Path -LiteralPath $src -PathType Leaf) {
                $dst = Join-Path $goldenDir $rel
                New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
                Copy-Item -LiteralPath $src -Destination $dst -Force
                $q.Enqueue("    saved $rel")
            }
        }
        if (Test-Path -LiteralPath $gameUserJson -PathType Leaf) {
            $dstJson = Join-Path $goldenDir 'game-settings\UserSettings.json'
            New-Item -ItemType Directory -Path (Split-Path -Parent $dstJson) -Force | Out-Null
            Copy-Item -LiteralPath $gameUserJson -Destination $dstJson -Force
            $q.Enqueue('    saved %LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json')
        }

        $meta = @{
            CreatedAt = (Get-Date).ToString('o')
            GameRoot  = $gameRoot
            PluginSha = (Get-FileHash -LiteralPath (Join-Path $gameRoot 'cyberpunkvrport\cyberpunkvrport.dll') -Algorithm SHA256).Hash.ToLower()
            LoaderSha = (Get-FileHash -LiteralPath (Join-Path $gameRoot 'bin\x64\XINPUT9_1_0.dll') -Algorithm SHA256).Hash.ToLower()
        }
        $meta | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $goldenDir 'snapshot.json') -Encoding UTF8
        if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) { Remove-Item -LiteralPath $deployedMeta -Force }
        $q.Enqueue("[OK] Known-good snapshot saved to $goldenDir")
    }
})

$Controls['BtnLaunchTest'].Add_Click({
    Start-BgTask 'Launch VR Test' {
        param($cfg, $q, $st)
        $gameRoot      = $cfg['GameRoot']
        $launchPsvr2   = [bool]$cfg['LaunchPsvr2']
        $launchSteamVr = [bool]$cfg['LaunchSteamVr']
        $gameExe       = Join-Path $gameRoot 'bin\x64\Cyberpunk2077.exe'
        if (!(Test-Path -LiteralPath $gameExe -PathType Leaf)) {
            throw "Cyberpunk2077.exe not found at: $gameExe"
        }
        if (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue) {
            throw 'Cyberpunk2077.exe is already running!'
        }

        function Wait-ForProcess([string]$ProcName, [int]$TimeoutSec) {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
                if (Get-Process -Name $ProcName -ErrorAction SilentlyContinue) { return $true }
                Start-Sleep -Milliseconds 500
            }
            return $false
        }

        if ($launchPsvr2) {
            if (Get-Process -Name 'PlayStationVR2App' -ErrorAction SilentlyContinue) {
                $q.Enqueue('[1] PlayStation VR2 App is already running.')
            } else {
                $q.Enqueue('[1] Launching PlayStation VR2 App (steam://rungameid/2580190)...')
                Start-Process 'steam://rungameid/2580190'
                if (Wait-ForProcess 'PlayStationVR2App' 25) {
                    $q.Enqueue('[1] PlayStation VR2 App started. Settling (2s)...')
                    Start-Sleep -Seconds 2
                } else {
                    $q.Enqueue('[!] Timed out waiting for PlayStationVR2App.exe (continuing anyway)...')
                }
            }
        }

        if ($launchSteamVr) {
            if (Get-Process -Name 'vrserver' -ErrorAction SilentlyContinue) {
                $q.Enqueue('[2] SteamVR runtime (vrserver) is already running.')
            } else {
                $q.Enqueue('[2] Launching SteamVR (steam://rungameid/250820)...')
                Start-Process 'steam://rungameid/250820'
                if (Wait-ForProcess 'vrserver' 30) {
                    $q.Enqueue('[2] SteamVR runtime started. Settling (3s)...')
                    Start-Sleep -Seconds 3
                } else {
                    throw 'Timed out waiting for SteamVR (vrserver.exe) to start. Check headset connection and retry.'
                }
            }
        }

        $q.Enqueue('[3] Launching Cyberpunk 2077 (--launcher-skip)...')
        Start-Process -FilePath $gameExe -ArgumentList '--launcher-skip' -WorkingDirectory (Split-Path -Parent $gameExe)
        if (Wait-ForProcess 'Cyberpunk2077' 15) {
            $q.Enqueue('[OK] Cyberpunk 2077 is running! Put on your headset.')
        } else {
            $q.Enqueue('[!] Launch triggered, waiting on Cyberpunk2077.exe...')
        }
    }
})

$Controls['BtnRevert'].Add_Click({
    Start-BgTask 'Revert to Known-Good' {
        param($cfg, $q, $st)
        $gameRoot     = $cfg['GameRoot']
        $backupRoot   = $cfg['BackupRoot']
        $isolate      = [bool]$cfg['KeepSettings']
        $goldenDir    = Join-Path $backupRoot 'known-good'
        $deployedMeta = Join-Path $backupRoot 'deployed.json'
        $logsDir      = Join-Path $backupRoot 'test-logs'
        $gameUserJson = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
        $tracked = @(
            'bin\x64\XINPUT9_1_0.dll',
            'bin\x64\openvr_api.dll',
            'bin\x64\nvngx_dlssnr.dll',
            'bin\x64\vrport.ini',
            'engine\config\platform\pc\vrcam_cpu_tweaks.ini'
        )

        if (Get-Process Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Close Cyberpunk2077.exe first!' }
        if (!(Test-Path -LiteralPath (Join-Path $goldenDir 'snapshot.json'))) { throw 'No known-good snapshot found!' }

        $deployedBranch = $null
        if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) {
            try { $deployedBranch = (Get-Content -LiteralPath $deployedMeta -Raw | ConvertFrom-Json).Branch } catch { }
        }
        $safeBr = if ([string]::IsNullOrWhiteSpace($deployedBranch)) { 'unknown' } else { ($deployedBranch.Trim() -replace '[^a-zA-Z0-9._-]', '__') }

        $logSrc = Join-Path $gameRoot 'cyberpunkvrport\log\cyberpunkvrport.log'
        if (Test-Path -LiteralPath $logSrc -PathType Leaf) {
            New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
            $logDst = Join-Path $logsDir ("$safeBr-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
            Copy-Item -LiteralPath $logSrc -Destination $logDst -Force
            $q.Enqueue("[i] Archived test log to $logDst")
        }

        if ($isolate -and $deployedBranch) {
            $cfgSrcDir = Join-Path $gameRoot 'cyberpunkvrport\config'
            $brProfDir = Join-Path $backupRoot "test-settings\branches\$safeBr"
            $brCfgDir  = Join-Path $brProfDir 'config'
            New-Item -ItemType Directory -Path $brCfgDir -Force | Out-Null
            if (Test-Path -LiteralPath $cfgSrcDir) {
                Get-ChildItem -LiteralPath $cfgSrcDir -File | Where-Object { $_.Name -notlike 'UserSettings*.json' -and $_.Name -ne 'archive.yaml' } | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $brCfgDir $_.Name) -Force
                }
            }
            if (Test-Path -LiteralPath $gameUserJson -PathType Leaf) {
                Copy-Item -LiteralPath $gameUserJson -Destination (Join-Path $brProfDir 'UserSettings.json') -Force
            }
            $q.Enqueue("[i] Saved '$deployedBranch' settings to $brProfDir (kept separate from Known-Good).")
        }

        $q.Enqueue('[+] Restoring cyberpunkvrport\ and Known-Good settings from golden snapshot...')
        $rc = [CpvrProcessRunner]::Run('robocopy', "`"$(Join-Path $goldenDir 'cyberpunkvrport')`" `"$(Join-Path $gameRoot 'cyberpunkvrport')`" /MIR /NFL /NDL /NJH /NJS /NC /NS /NP", $gameRoot, $q, $st)
        if ($rc -ge 8) { throw "robocopy restore failed with exit code $rc" }

        foreach ($rel in $tracked) {
            $src = Join-Path $goldenDir $rel
            if (Test-Path -LiteralPath $src -PathType Leaf) {
                $dst = Join-Path $gameRoot $rel
                New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
                Copy-Item -LiteralPath $src -Destination $dst -Force
                $q.Enqueue("    restored $rel")
            }
        }
        $goldJson = Join-Path $goldenDir 'game-settings\UserSettings.json'
        if (Test-Path -LiteralPath $goldJson -PathType Leaf) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $gameUserJson) -Force | Out-Null
            Copy-Item -LiteralPath $goldJson -Destination $gameUserJson -Force
            $q.Enqueue('    restored Known-Good UserSettings.json')
        }
        if (Test-Path -LiteralPath $deployedMeta -PathType Leaf) { Remove-Item -LiteralPath $deployedMeta -Force }

        $q.Enqueue('[OK] Reverted cleanly to Known-Good build and Known-Good settings!')
    }
})

$Controls['BtnFetch'].Add_Click({
    Start-BgTask 'Fetch All' {
        param($cfg, $q, $st)
        $repo = $cfg['RepoRoot']
        $code = [CpvrProcessRunner]::Run('git', 'fetch --all --prune', $repo, $q, $st)
        if ($code -ne 0) { throw "git fetch failed ($code)" }
        [CpvrProcessRunner]::Run('git', 'status -sb', $repo, $q, $st) | Out-Null
        $q.Enqueue('[OK] Fetch complete.')
    }
})

$Controls['BtnPull'].Add_Click({
    Start-BgTask 'Pull Branch' {
        param($cfg, $q, $st)
        $repo = $cfg['RepoRoot']
        $dirty = (& git -C $repo status --porcelain 2>$null)
        if ($dirty) {
            throw 'Working tree has uncommitted changes. Commit or stash before pulling.'
        }
        $branch = (& git -C $repo rev-parse --abbrev-ref HEAD 2>$null)
        if ([string]::IsNullOrWhiteSpace($branch) -or $branch -eq 'HEAD') {
            throw 'Not on a named branch (detached HEAD).'
        }
        $branch = $branch.Trim()
        $code = [CpvrProcessRunner]::Run('git', 'fetch --all --prune', $repo, $q, $st)
        if ($code -ne 0) { throw "git fetch failed ($code)" }
        $upstream = (& git -C $repo rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)
        if ([string]::IsNullOrWhiteSpace($upstream)) {
            $remoteRef = (& git -C $repo rev-parse --verify "origin/$branch" 2>$null)
            if ($remoteRef) {
                $q.Enqueue("[i] Setting upstream to origin/$branch...")
                [CpvrProcessRunner]::Run('git', "branch --set-upstream-to=origin/$branch $branch", $repo, $q, $st) | Out-Null
            } else {
                throw "Branch '$branch' has no upstream tracking branch and origin/$branch was not found."
            }
        }
        $code = [CpvrProcessRunner]::Run('git', 'pull --ff-only', $repo, $q, $st)
        if ($code -ne 0) { throw "git pull --ff-only failed ($code) -- branch may have diverged." }
        $commit = (& git -C $repo rev-parse --short HEAD 2>$null)
        $q.Enqueue("[OK] Pulled '$branch' -> $commit.")
    }
})

$Controls['BtnTests'].Add_Click({
    Start-BgTask 'Rust Unit Tests' {
        param($cfg, $q, $st)
        $rustDir = Join-Path $cfg['RepoRoot'] 'rust'
        $code = [CpvrProcessRunner]::Run('cargo', 'test --workspace --exclude xtask --no-fail-fast', $rustDir, $q, $st)
        if ($code -ne 0) { throw "Tests finished with failures ($code)" }
        $q.Enqueue('[OK] All unit tests passed!')
    }
})

$Controls['BtnOpenLog'].Add_Click({
    $p = Join-Path $Controls['TxtGameRoot'].Text.Trim() 'cyberpunkvrport\log\cyberpunkvrport.log'
    if (Test-Path -LiteralPath $p) { Start-Process notepad.exe $p } else { Append-Log "[!] Log not found: $p" }
})
$Controls['BtnOpenGame'].Add_Click({
    $p = $Controls['TxtGameRoot'].Text.Trim()
    if (Test-Path -LiteralPath $p) { Start-Process explorer.exe $p }
})
$Controls['BtnOpenBackups'].Add_Click({
    $p = $Controls['TxtBackupRoot'].Text.Trim()
    if (!(Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
    Start-Process explorer.exe $p
})

$Window.Add_Closing({ Sync-ConfigFromUI })

Update-Status
Append-Log "CPVR Dev Console ready. Pick a branch to switch mods, Build + Deploy, Launch VR Test, and One-Click Revert."
[void]$Window.ShowDialog()
