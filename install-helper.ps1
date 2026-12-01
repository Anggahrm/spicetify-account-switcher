#Requires -Version 5.1
<#
One-line installer for the helper of the Spicetify Account Switcher (Windows).
For users who installed the extension from the Spicetify Marketplace:

  powershell -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main/install-helper.ps1 | iex"

Remove it again:

  $s = irm https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main/install-helper.ps1
  & ([scriptblock]::Create($s)) -Uninstall

It installs only the helper (a small Python script, standard library only) and
starts it at login, so the switcher keeps working. Windows has no socket
activation, so the helper stays resident on 127.0.0.1:48655 instead of being
started on demand; it exits with Windows.
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [switch]$NoAutostart
)

$ErrorActionPreference = 'Stop'

$BaseUrl  = 'https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main'
$MaDir    = Join-Path $env:APPDATA 'spotify-multiaccount'
$BinDir   = Join-Path $MaDir 'bin'
$Script   = Join-Path $BinDir 'spotify_accounts_helper.py'
$RunKey   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunName  = 'SpotifyMultiAccountHelper'
$TaskName = 'SpotifyMultiAccountHelper'
$HealthUrl = 'http://127.0.0.1:48655/health'

function Get-HelperProcesses {
    Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Script*" }
}

function Unregister-HelperTask {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        return $true
    }
    return $false
}

function Register-HelperTask {
    # Logon task plus a 5-minute repetition: if the helper dies, the next tick
    # starts it again (a running helper makes extra starts exit on the busy port).
    $user = '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME
    try {
        $action = New-ScheduledTaskAction -Execute $pythonw -Argument ('"{0}"' -f $Script)
        $atLogOn = New-ScheduledTaskTrigger -AtLogOn -User $user
        $watchdog = New-ScheduledTaskTrigger -Once -At (Get-Date).Date `
            -RepetitionInterval (New-TimeSpan -Minutes 5) `
            -RepetitionDuration (New-TimeSpan -Days 3650)
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
            -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable
        $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($atLogOn, $watchdog) `
            -Settings $settings -Principal $principal -Force -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}
function Stop-Helper {
    foreach ($proc in Get-HelperProcesses) {
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
    }
}

if ($Uninstall) {
    Stop-Helper
    Unregister-HelperTask | Out-Null
    if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $RunKey -Name $RunName
    }
    if (Test-Path -LiteralPath $BinDir) { Remove-Item -LiteralPath $BinDir -Recurse -Force }
    Write-Host 'Helper removed. (Your Spotify profiles were not touched.)'
    exit 0
}

$pythonExe = $null
foreach ($probe in @(@('py', '-3'), @('python', $null))) {
    $extra = @()
    if ($probe[1]) { $extra = @($probe[1]) }
    if (-not (Get-Command $probe[0] -ErrorAction SilentlyContinue)) { continue }
    try {
        $out = & $probe[0] @extra -c "import sys; print(sys.executable)" 2>$null
    } catch {
        continue
    }
    if ($LASTEXITCODE -eq 0 -and $out) {
        $candidate = ($out | Select-Object -First 1).Trim()
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { $pythonExe = $candidate; break }
    }
}
if (-not $pythonExe) {
    throw 'No working Python 3 found. Install Python 3.9 or newer from python.org and run this again.'
}
$pythonw = Join-Path (Split-Path $pythonExe) 'pythonw.exe'
if (-not (Test-Path -LiteralPath $pythonw)) { $pythonw = $pythonExe }

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('msw-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
try {
    Write-Host 'Downloading helper ...'
    $downloaded = Join-Path $tmp 'spotify_accounts_helper.py'
    Invoke-WebRequest -Uri "$BaseUrl/helper/spotify_accounts_helper.py" -OutFile $downloaded -UseBasicParsing
    & $pythonExe -c "import sys; compile(open(sys.argv[1], encoding='utf-8').read(), sys.argv[1], 'exec')" $downloaded
    if ($LASTEXITCODE -ne 0) { throw 'downloaded helper does not compile' }

    Stop-Helper
    New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
    Copy-Item -LiteralPath $downloaded -Destination $Script -Force

    if ($NoAutostart) {
        Unregister-HelperTask | Out-Null
        if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -Path $RunKey -Name $RunName
        }
        Start-Process -FilePath $pythonw -ArgumentList ('"{0}"' -f $Script) -WindowStyle Hidden
    } elseif (Register-HelperTask) {
        if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -Path $RunKey -Name $RunName
        }
        Start-ScheduledTask -TaskName $TaskName
        Start-Sleep -Milliseconds 300
    } else {
        if (-not (Test-Path -LiteralPath $RunKey)) { New-Item -Path $RunKey -Force | Out-Null }
        Set-ItemProperty -Path $RunKey -Name $RunName -Value ('"{0}" "{1}"' -f $pythonw, $Script)
        Start-Process -FilePath $pythonw -ArgumentList ('"{0}"' -f $Script) -WindowStyle Hidden
    }

    for ($i = 0; $i -lt 20; $i++) {
        try {
            if ((Invoke-RestMethod -Uri $HealthUrl -TimeoutSec 3).ok) {
                Write-Host 'Done. The account switcher in Spotify is ready - open its menu again.'
                exit 0
            }
        } catch {
            Start-Sleep -Milliseconds 500
        }
    }
    Write-Warning "Installed, but the helper does not answer yet. See $MaDir\helper.log"
    exit 1
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
