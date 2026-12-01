#Requires -Version 5.1
<#
Installs the Spotify multi-account switcher (Windows): a small resident helper
(standard library Python, no packages) plus the Spicetify extension.

  .\install.ps1               install/update the helper, copy the extension, register it in Spicetify
  .\install.ps1 -Apply        additionally run `spicetify apply` (restarts Spotify!)
  .\install.ps1 -HelperOnly   only the helper (extension installed via the Spicetify Marketplace)
  .\install.ps1 -NoAutostart  do not start the helper automatically at login

There is no socket activation on Windows, so the helper stays resident (a few
MB of RAM, no polling). It only listens on 127.0.0.1:48655 and only answers
requests from Spotify's UI.
#>
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$HelperOnly,
    [switch]$NoAutostart
)

$ErrorActionPreference = 'Stop'

$ProjectDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$MaDir        = Join-Path $env:APPDATA 'spotify-multiaccount'
$BinDir       = Join-Path $MaDir 'bin'
$Script       = Join-Path $BinDir 'spotify_accounts_helper.py'
$RunKey       = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunName      = 'SpotifyMultiAccountHelper'
$TaskName     = 'SpotifyMultiAccountHelper'
$HealthUrl    = 'http://127.0.0.1:48655/health'
$HelperSource = Join-Path $ProjectDir 'helper\spotify_accounts_helper.py'
$Extension    = Join-Path $ProjectDir 'extension\accountSwitcher.js'

function Get-PythonExe {
    foreach ($probe in @(@('py', '-3'), @('python', $null))) {
        $name = $probe[0]
        $extra = @()
        if ($probe[1]) { $extra = @($probe[1]) }
        if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { continue }
        try {
            $out = & $name @extra -c "import sys; print(sys.executable)" 2>$null
        } catch {
            continue
        }
        if ($LASTEXITCODE -ne 0 -or -not $out) { continue }
        $exe = ($out | Select-Object -First 1).Trim()
        if ($exe -and (Test-Path -LiteralPath $exe)) { return $exe }
    }
    throw "No working Python 3 found. Install Python 3.9 or newer from python.org and run this again."
}

function Get-HelperProcesses {
    Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Script*" }
}

function Stop-Helper {
    $procs = Get-HelperProcesses
    if (-not $procs) { return $false }
    foreach ($proc in $procs) {
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
    }
    for ($i = 0; $i -lt 20; $i++) {
        if (-not (Get-HelperProcesses)) { break }
        Start-Sleep -Milliseconds 250
    }
    return $true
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
    # A logon task plus a 5-minute repetition: if the helper ever dies, the next
    # tick starts it again. While a helper is running, the task instance counts
    # as "running" (IgnoreNew) and any extra start would exit at once on the
    # busy port, so this cannot spawn a second real instance.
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
        Write-Warning ('could not register the logon task: ' + $_.Exception.Message)
        return $false
    }
}

function Start-Helper {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Start-ScheduledTask -TaskName $TaskName
        Start-Sleep -Milliseconds 300
    } else {
        Start-Process -FilePath $pythonw -ArgumentList ('"{0}"' -f $Script) -WindowStyle Hidden
    }
}

function Test-Helper {
    for ($i = 0; $i -lt 20; $i++) {
        try {
            $res = Invoke-RestMethod -Uri $HealthUrl -TimeoutSec 3
            if ($res.ok) { return $true }
        } catch {
            Start-Sleep -Milliseconds 500
        }
    }
    return $false
}

Write-Host '==> Python'
$python = Get-PythonExe
$pythonw = Join-Path (Split-Path $python) 'pythonw.exe'
if (-not (Test-Path -LiteralPath $pythonw)) { $pythonw = $python }
Write-Host "    $python"

Write-Host '==> Helper'
if (Stop-Helper) { Write-Host '    running helper stopped' }
New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
if (-not (Test-Path -LiteralPath $HelperSource)) { throw "helper\spotify_accounts_helper.py not found" }
Copy-Item -LiteralPath $HelperSource -Destination $Script -Force
Write-Host "    installed to $BinDir"

if ($NoAutostart) {
    if (Unregister-HelperTask) { Write-Host '    logon task removed' }
    if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $RunKey -Name $RunName
    }
    Write-Host '    autostart at login disabled (-NoAutostart)'
} elseif (Register-HelperTask) {
    if (Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $RunKey -Name $RunName   # older installs used a Run key
    }
    Write-Host '    starts at login (scheduled task, restarted by Windows if it dies)'
} else {
    if (-not (Test-Path -LiteralPath $RunKey)) { New-Item -Path $RunKey -Force | Out-Null }
    Set-ItemProperty -Path $RunKey -Name $RunName -Value ('"{0}" "{1}"' -f $pythonw, $Script)
    Write-Host '    starts at login (Run key, no supervision)'
}

Start-Helper
if (Test-Helper) {
    Write-Host '    helper answers on 127.0.0.1:48655 (resident, exits with Windows)'
} else {
    Write-Warning "helper not reachable, see $MaDir\helper.log"
}

Write-Host '==> Spicetify extension'
if ($HelperOnly) {
    Write-Host '    skipped (-HelperOnly)'
} elseif (-not (Test-Path -LiteralPath $Extension)) {
    Write-Host '    extension\accountSwitcher.js not found - skipped'
} elseif (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) {
    Write-Host '    spicetify not found - skipped'
} else {
    $configFile = (& spicetify -c | Select-Object -First 1).Trim()
    $extensionDir = Join-Path (Split-Path $configFile) 'Extensions'
    New-Item -ItemType Directory -Path $extensionDir -Force | Out-Null
    Copy-Item -LiteralPath $Extension -Destination (Join-Path $extensionDir 'accountSwitcher.js') -Force
    Write-Host "    copied to $extensionDir"
    $line = Select-String -Path $configFile -Pattern '^\s*extensions\s*=' | Select-Object -First 1
    if ($line -and $line.Line -like '*accountSwitcher.js*') {
        Write-Host '    already listed in Spicetify config'
    } else {
        & spicetify config extensions accountSwitcher.js | Out-Null
        Write-Host '    added to Spicetify config'
    }
    if ($Apply) {
        Write-Host '    running spicetify apply (Spotify restarts)'
        & spicetify apply
    } else {
        Write-Host "    NOTE: run 'spicetify apply' (restarts Spotify) or '.\install.ps1 -Apply' to activate it."
    }
}

Write-Host 'Done.'
