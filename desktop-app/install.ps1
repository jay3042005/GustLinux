# Builds Phone Desktop, puts it in %LOCALAPPDATA%\Programs\PhoneDesktop and starts it with Windows.
# install.ps1 -Remove takes everything away again.
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$to = "$env:LOCALAPPDATA\Programs\PhoneDesktop"
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$link = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Phone Desktop.lnk"
if (-not $Remove) { dotnet publish $PSScriptRoot -c Release -o "$PSScriptRoot\bin\publish" -v q; if ($LASTEXITCODE) { exit 1 } }
Get-Process PhoneDesktop -ErrorAction SilentlyContinue | Stop-Process -PassThru | Wait-Process
if ($Remove) {
    Remove-ItemProperty $run PhoneDesktop -ErrorAction SilentlyContinue
    foreach ($p in $to, $link, "$env:LOCALAPPDATA\PhoneDesktop") { if (Test-Path $p) { Remove-Item $p -Recurse -Force } }
    'Removed.'; exit
}
New-Item $to -ItemType Directory -Force | Out-Null
Copy-Item "$PSScriptRoot\bin\publish\*" $to -Recurse -Force -Exclude *.xml
Set-ItemProperty $run PhoneDesktop "`"$to\PhoneDesktop.exe`""
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($link); $s.TargetPath = "$to\PhoneDesktop.exe"; $s.Save()
Start-Process "$to\PhoneDesktop.exe"
"Installed in $to"
