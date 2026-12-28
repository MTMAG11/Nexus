# Makes the installer with Inno Setup, then installs, starts and removes it here to see that it does all three and that a student's work stays.
$ErrorActionPreference = 'Stop'; $iscc = "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe"; if (-not (Test-Path $iscc)) { choco install innosetup -y --no-progress | Select-Object -Last 2 }
$v = ([xml](Get-Content "$PSScriptRoot/version.props")).Project.PropertyGroup.Version; & $iscc /Qp "/DV=$v" "$PSScriptRoot/installer.iss"; if ($LASTEXITCODE) { exit 1 }
$setup = "$PSScriptRoot/dist/Nexus-Windows-$v-alpha-setup.exe"; $at = "$env:LOCALAPPDATA/Programs/Nexus"; "{0:n1} MB installer" -f ((Get-Item $setup).Length / 1MB)
if (-not $env:CI) { exit 0 }      # on somebody's own computer nothing is installed by a build
Start-Process $setup '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait; if (-not (Test-Path "$at/Nexus.exe")) { 'not installed'; exit 1 }
$p = Start-Process "$at/Nexus.exe" '--quiet' -PassThru; Start-Sleep 6; if ($p.HasExited) { 'the installed program ended'; exit 1 }; $p.Kill(); $p.WaitForExit(); if (-not (Test-Path "$env:LOCALAPPDATA/Nexus/accounts.json") -and -not (Test-Path "$env:LOCALAPPDATA/Nexus")) { 'nothing was kept'; exit 1 }
Start-Process "$at/unins000.exe" '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait; Start-Sleep 3; if (Test-Path "$at/Nexus.exe") { 'not removed'; exit 1 }; if (-not (Test-Path "$env:LOCALAPPDATA/Nexus")) { 'the work was removed'; exit 1 }; if (Test-Path 'HKCU:/Software/Classes/nexus') { 'the registry was not cleaned'; exit 1 }
'installed, started and removed; the work stayed'; Remove-Item "$env:LOCALAPPDATA/Nexus" -Recurse -Force
