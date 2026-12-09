# Stops dellbrightnessd and removes what install.ps1 added. The Dell keeps its current brightness.

$name = 'DellBrightnessBridge'

$running = Get-Process dellbrightnessd -ErrorAction SilentlyContinue
if ($running) {
    $running | Stop-Process -Force
    $running | Wait-Process
}
Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $name -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:LOCALAPPDATA "Programs\$name") -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'Uninstalled.'
