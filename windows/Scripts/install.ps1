# Installs dellbrightnessd for the signed-in user: copies it to
# %LOCALAPPDATA%\Programs\DellBrightnessBridge, starts it at every sign-in through the Run key,
# and starts it now. Between brightness and display events it sleeps.
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 [--curve 'laptop:dell,...']
#
# Running it again replaces the installed copy, for example to change the curve.

$ErrorActionPreference = 'Stop'
$name = 'DellBrightnessBridge'
$source = Join-Path $PSScriptRoot 'dellbrightnessd.exe'
$folder = Join-Path $env:LOCALAPPDATA "Programs\$name"
$binary = Join-Path $folder 'dellbrightnessd.exe'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

# PowerShell turns an unquoted curve such as 0:0,1:80 into a list; this joins it back.
$options = @($args | ForEach-Object { $_ -join ',' })

function Join-Arguments($arguments) {
    ($arguments | ForEach-Object { '"{0}"' -f $_ }) -join ' '
}

# Runs the program, waits for it and prints what it says. PowerShell itself doesn't wait for a
# program without a console window.
function Invoke-Program($path, $arguments) {
    $start = New-Object System.Diagnostics.ProcessStartInfo $path, (Join-Arguments $arguments)
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($start)
    Write-Host ($process.StandardOutput.ReadToEnd() + $process.StandardError.ReadToEnd()).Trim()
    $process.WaitForExit()
    $process.ExitCode
}

Unblock-File $source
if ((Invoke-Program $source ($options + '--check')) -ne 0) { exit 1 }  # stops here if the options are wrong

$running = Get-Process dellbrightnessd -ErrorAction SilentlyContinue
if ($running) {
    $running | Stop-Process -Force -ErrorAction SilentlyContinue
    $running | Wait-Process -ErrorAction SilentlyContinue
}

New-Item -ItemType Directory -Force $folder | Out-Null
Copy-Item $source $binary -Force
if (-not (Test-Path $runKey)) { New-Item $runKey | Out-Null }  # a new user profile may not have it yet
Set-ItemProperty $runKey -Name $name -Value (Join-Arguments (@($binary) + $options))

if ($options) { Start-Process $binary -ArgumentList $options } else { Start-Process $binary }
Write-Host 'Installed. dellbrightnessd is running now and will start at every sign-in.'
