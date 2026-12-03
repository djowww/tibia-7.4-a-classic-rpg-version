# Builds Antigas_window.exe (needs only the .NET Framework 4 compiler that ships with Windows).
param([Parameter(Mandatory = $true)][string]$OutputExe)
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$icon = Join-Path $PSScriptRoot '..\AntigasLauncher\tibia74.ico'
& $csc /nologo /optimize+ /target:winexe "/win32icon:$icon" "/out:$OutputExe" (Join-Path $PSScriptRoot 'AntigasWindow.cs')
if ($LASTEXITCODE -ne 0) { throw 'Antigas_window.exe build failed.' }
