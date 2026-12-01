#Requires -Version 5.1
<#
Removes the Spotify multi-account switcher (Windows).

  .\uninstall.ps1           remove helper + extension, KEEP data (profiles.json, logs)
  .\uninstall.ps1 -Purge    also delete %APPDATA%\spotify-multiaccount
  .\uninstall.ps1 -Apply    additionally run `spicetify apply` (restarts Spotify!)

The Spotify profiles themselves (%APPDATA%\Spotify-<id>,
%LOCALAPPDATA%\Spotify-<id>) are never touched; they belong to Spotify. Remove
unwanted ones in the switcher menu before uninstalling.
#>
[CmdletBinding()]
param(
    [switch]$Purge,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'

$MaDir   = Join-Path $env:APPDATA 'spotify-multiaccount'
$BinDir  = Join-Path $MaDir 'bin'
$Script  = Join-Path $BinDir 'spotify_accounts_helper.py'
$RunKey  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunName = 'SpotifyMultiAccountHelper'
$TaskName = 'SpotifyMultiAccountHelper'

Write-Host '==> Helper'
if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host '    logon task removed'
}
$procs = Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Script*" }
foreach ($proc in $procs) {
    Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
}
if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
    Remove-ItemProperty -Path $RunKey -Name $RunName
}
if (Test-Path -LiteralPath $BinDir) { Remove-Item -LiteralPath $BinDir -Recurse -Force }
Write-Host '    autostart entry and helper removed'

Write-Host '==> Spicetify extension'
if (Get-Command spicetify -ErrorAction SilentlyContinue) {
    $configFile = (& spicetify -c | Select-Object -First 1).Trim()
    $extensionDir = Join-Path (Split-Path $configFile) 'Extensions'
    $line = Select-String -Path $configFile -Pattern '^\s*extensions\s*=' | Select-Object -First 1
    if ($line -and $line.Line -like '*accountSwitcher.js*') {
        & spicetify config extensions accountSwitcher.js- | Out-Null
        Write-Host '    removed from Spicetify config'
    } else {
        Write-Host '    not listed in Spicetify config'
    }
    Remove-Item -LiteralPath (Join-Path $extensionDir 'accountSwitcher.js') -Force -ErrorAction SilentlyContinue
    if ($Apply) {
        Write-Host '    running spicetify apply (Spotify restarts)'
        & spicetify apply
    } else {
        Write-Host "    NOTE: run 'spicetify apply' (restarts Spotify) to unload the extension from Spotify."
    }
} else {
    Write-Host '    spicetify not found - skipped'
}

if ($Purge) {
    if (Test-Path -LiteralPath $MaDir) { Remove-Item -LiteralPath $MaDir -Recurse -Force }
    Write-Host "==> Deleted $MaDir"
} else {
    Write-Host "==> Data kept in $MaDir (use -Purge to delete)"
}
Write-Host 'Spotify profiles (Spotify-<id>) were not touched.'
Write-Host 'Done.'
