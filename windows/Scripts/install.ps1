# Installs dellbrightnessd for the signed-in user: copies it to
# %LOCALAPPDATA%\Programs\DellBrightnessBridge, starts it at every sign-in through the Run key,
# and starts it now. Between brightness and display events it sleeps.
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 [--curve 'laptop:dell,...']
#
# Running it again replaces the installed copy, for example to change the curve.

$name = 'DellBrightnessBridge'
$source = Join-Path $PSScriptRoot 'dellbrightnessd.exe'
$folder = Join-Path $env:LOCALAPPDATA "Programs\$name"
$binary = Join-Path $folder 'dellbrightnessd.exe'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

# PowerShell turns an unquoted curve such as 0:0,1:80 into a list; this joins it back.
$options = @($args | ForEach-Object { $_ -join ',' })

Unblock-File $source
$check = & $source @options --check 2>&1
if ($LASTEXITCODE -ne 0) {  # stops here if the options are wrong
    $check | ForEach-Object { Write-Host $_ }
    exit 1
}

$running = Get-Process dellbrightnessd -ErrorAction SilentlyContinue
if ($running) {
    $running | Stop-Process -Force
    $running | Wait-Process
}

New-Item -ItemType Directory -Force $folder | Out-Null
Copy-Item $source $binary -Force
$command = (@($binary) + $options | ForEach-Object { '"{0}"' -f $_ }) -join ' '
Set-ItemProperty $runKey -Name $name -Value $command

if ($options) { Start-Process $binary -ArgumentList $options } else { Start-Process $binary }
Write-Host 'Installed. dellbrightnessd is running now and will start at every sign-in.'
