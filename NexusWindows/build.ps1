# Builds Nexus for Windows into NexusWindows/dist/Nexus. Needs Swift 6.4, .NET 11 and Visual Studio's C++ tools.
$ErrorActionPreference = 'Stop'; $PSNativeCommandUseErrorActionPreference = $false; $root = Split-Path $PSScriptRoot; $dist = "$PSScriptRoot/dist"; Remove-Item $dist -Recurse -Force -ErrorAction Ignore; New-Item "$dist/Nexus" -ItemType Directory | Out-Null
if ($env:NEXUS_ENGINE_READY -eq 'true' -and (Test-Path "$PSScriptRoot/engine/NexusHost.dll")) { 'The engine of the same sources is used again.' } else {
  $flags = '-Xcxx', '-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH', '-Xcc', '-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH'
  Push-Location "$root/Shared"; swift build -c release --product NexusHost @flags *> engine.log; $code = $LASTEXITCODE; $bin = (swift build -c release --product NexusHost @flags --show-bin-path | Select-Object -Last 1); Pop-Location
  if ($code) { Select-String 'error' "$root/Shared/engine.log" | Select-Object -First 30 | ForEach-Object Line; exit 1 }
  New-Item "$PSScriptRoot/engine" -ItemType Directory -Force | Out-Null; Copy-Item "$bin/NexusHost.dll" "$PSScriptRoot/engine" -Force
}
Push-Location "$PSScriptRoot/Nexus"; dotnet publish -c Release -o "$dist/Nexus" *> "$dist/app.log"; $code = $LASTEXITCODE; Pop-Location; if ($code) { Select-String 'error' "$dist/app.log" | Select-Object -Unique -First 30 | ForEach-Object Line; exit 1 }
Remove-Item "$dist/Nexus/*.pdb"; Copy-Item "$PSScriptRoot/engine/NexusHost.dll" "$dist/Nexus"
# Swift's own libraries, only those the engine asks for, and what those ask for.
$swift = Split-Path (Get-Command swiftCore.dll).Source; $dump = Get-ChildItem (Split-Path (Get-Command swift).Source) -Filter llvm-readobj.exe | Select-Object -First 1; $need = [Collections.Generic.Queue[string]]::new(); $need.Enqueue("$dist/Nexus/NexusHost.dll"); $seen = @{}
if (-not $dump) { throw 'llvm-readobj is not beside swift' }
while ($need.Count) { $f = $need.Dequeue(); foreach ($m in (& $dump.FullName --coff-imports $f | Select-String '^\s+Name: (.+\.dll)$')) { $n = $m.Matches[0].Groups[1].Value; if ($seen[$n]) { continue }; $seen[$n] = 1; if (Test-Path "$swift/$n") { Copy-Item "$swift/$n" "$dist/Nexus"; $need.Enqueue("$swift/$n") } elseif ($n -match '^(vcruntime|msvcp|concrt)' -and (Test-Path "$env:windir/System32/$n")) { Copy-Item "$env:windir/System32/$n" "$dist/Nexus" } } }
Get-ChildItem "$dist/Nexus" -File | Sort-Object Length -Descending | Select-Object -First 14 Name, @{ n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } } | Format-Table | Out-String
$v = ([xml](Get-Content "$PSScriptRoot/version.props")).Project.PropertyGroup.Version; Compress-Archive "$dist/Nexus" "$dist/Nexus-Windows-$v-alpha.zip"; "{0:n1} MB unpacked, {1:n1} MB packed" -f ((Get-ChildItem "$dist/Nexus" -Recurse | Measure-Object Length -Sum).Sum / 1MB), ((Get-Item "$dist/Nexus-Windows-$v-alpha.zip").Length / 1MB)
