param([string]$Out = "out")
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Tree([int]$id) { $all = Get-CimInstance Win32_Process; $ids = @($id); do { $n = $ids.Count; $ids = @($ids + ($all | Where-Object { $ids -contains $_.ParentProcessId }).ProcessId | Select-Object -Unique) } while ($ids.Count -gt $n); $ids }
$rows = foreach ($n in "wpf", "winui", "avalonia", "webview") {
  $exe = Get-ChildItem "$Out/$n" -Filter "try-$n.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
  if (!$exe) { [pscustomobject]@{ Name = $n; FirstMs = "did not build" }; continue }
  $ms = @(); $mem = @(); $cpu = @(); $procs = 0
  foreach ($i in 1..5) {
    $stamp = "$env:RUNNER_TEMP\stamp.txt"; Remove-Item $stamp -ErrorAction SilentlyContinue
    $t = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(); $p = Start-Process $exe.FullName -ArgumentList $stamp -PassThru
    foreach ($k in 1..200) { if (Test-Path $stamp) { break }; Start-Sleep -Milliseconds 50 }
    if (!(Test-Path $stamp)) { Write-Host "$n did not draw; ended: $($p.HasExited) $($p.ExitCode)"; if ($i -eq 1) { Get-Content "$stamp.error" -ErrorAction SilentlyContinue | Select-Object -First 12 | ForEach-Object { Write-Host $_ }; Get-WinEvent -FilterHashtable @{ LogName = "Application"; Level = 2; StartTime = (Get-Date).AddMinutes(-1) } -MaxEvents 3 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_.Message } }; Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; continue }
    Start-Sleep -Milliseconds 300; $ms += [long](Get-Content $stamp) - $t; if ($i -lt 3) { Start-Sleep 1 } else { Start-Sleep 3 }
    $ids = Tree $p.Id; $procs = $ids.Count; $mem += (Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB
    if ($i -eq 5) {
      $a = (Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object CPU -Sum).Sum; Start-Sleep 10; $cpu += ((Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object CPU -Sum).Sum - $a) * 100
      $s = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $b = New-Object Drawing.Bitmap $s.Width, $s.Height; [Drawing.Graphics]::FromImage($b).CopyFromScreen(0, 0, 0, 0, $b.Size); $b.Save("$Out/$n.png")
    }
    foreach ($q in $ids) { Stop-Process -Id $q -Force -ErrorAction SilentlyContinue }; Start-Sleep -Milliseconds 600
  }
  if ($ms.Count -lt 3) { [pscustomobject]@{ Name = $n; FirstMs = "did not draw" }; continue }
  $warm = $ms | Select-Object -Skip 1 | Sort-Object
  [pscustomobject]@{ Name = $n; FirstMs = $ms[0]; WarmMs = $warm[[int]($warm.Count / 2)]; PrivateMB = [math]::Round(($mem | Measure-Object -Average).Average, 1); Processes = $procs; IdleCpuMs = [math]::Round($cpu[0], 0); DiskMB = [math]::Round((Get-ChildItem "$Out/$n" -Recurse -File | Where-Object Extension -ne ".pdb" | Measure-Object Length -Sum).Sum / 1MB, 1) }
}
$rows | Format-Table -AutoSize | Out-String -Width 200; $rows | ConvertTo-Json | Set-Content "$Out/result.json"
