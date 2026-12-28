# Runs the built program on this Windows: its own checks, a picture of every page, a picture of the real window, and what it costs. Leaves nothing behind.
$ErrorActionPreference = 'Stop'; $exe = "$PSScriptRoot/dist/Nexus/Nexus.exe"; $tmp = Join-Path $env:TEMP ("nexus-" + [guid]::NewGuid().ToString('n').Substring(0, 8)); $shots = "$PSScriptRoot/dist/pictures"; New-Item $shots -ItemType Directory -Force | Out-Null; $bad = 0
# With the path cut to Windows itself, so a library that was forgotten is noticed here and not on somebody's laptop.
# Swift says where it stopped if its own helper is there; the helper is only for this test and not packed.
$helper = Get-Command swift-backtrace.exe -ErrorAction Ignore; if ($helper) { $env:SWIFT_BACKTRACE = "enable=yes,interactive=no,color=no,threads=crashed,limit=40,swift-backtrace=$($helper.Source)" }; $dbg = Get-ChildItem "${env:ProgramFiles(x86)}/Windows Kits/10/Debuggers/x64/cdb.exe" -ErrorAction Ignore
$env:PATH = "$env:windir/System32;$env:windir"; $now = '1794939600'
function Start-Nexus([string[]]$a, $out) { $p = @{ FilePath = $exe; ArgumentList = $a; PassThru = $true }; if ($out) { $p.RedirectStandardOutput = $out; $p.RedirectStandardError = "$out.err" }; Start-Process @p }
try {
  New-Item $tmp -ItemType Directory | Out-Null
  $p = Start-Nexus @('--check', '--home', "$tmp/check") "$tmp/check.txt"; $null = $p.Handle; if (-not $p.WaitForExit(60000)) { $p.Kill(); 'the checks did not end'; $bad++ }; Get-Content "$tmp/check.txt", "$tmp/check.txt.err"; if ($p.ExitCode -ne 0) { "checks ended with $($p.ExitCode) (0x$($p.ExitCode.ToString('X8')))"; $bad++; if ($dbg) { & $dbg.FullName -g -G -c 'kn 40; q' $exe --check --home "$tmp/again" 2>&1 | Select-Object -Last 60 } else { 'no debugger here' } }
  $p = Start-Nexus @('--sample', '--now', $now, '--home', "$tmp/pictures", '--pictures', $shots); $null = $p.Handle; if (-not $p.WaitForExit(60000)) { $p.Kill(); 'the pictures did not end'; $bad++ }; "$((Get-ChildItem $shots -Filter *.png).Count) pictures, ended with $($p.ExitCode)"; if ((Get-ChildItem $shots -Filter *.png).Count -lt 14) { $bad++ }
  # The real window on the real screen, twice: the second start is a warm one.
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  foreach ($i in 1..2) {
    $t = [Diagnostics.Stopwatch]::StartNew(); $p = Start-Nexus @('--sample', '--now', $now, '--home', "$tmp/run"); $null = $p.Handle; while (-not $p.HasExited -and $p.MainWindowHandle -eq 0 -and $t.ElapsedMilliseconds -lt 20000) { Start-Sleep -Milliseconds 10; $p.Refresh() }; $ms = $t.ElapsedMilliseconds; Start-Sleep 5; $p.Refresh(); if ($p.HasExited) { "ended by itself: $($p.ExitCode)"; $bad++; break }
    $c = $p.TotalProcessorTime.TotalMilliseconds; Start-Sleep 8; $p.Refresh(); "start $i`: window after $ms ms; private $([math]::Round($p.PrivateMemorySize64 / 1MB, 1)) MB, working set $([math]::Round($p.WorkingSet64 / 1MB, 1)) MB; $([math]::Round(($p.TotalProcessorTime.TotalMilliseconds - $c) / 80, 2)) % of one core while its picture moves"
    if ($i -eq 2) { $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $m = [Drawing.Bitmap]::new($b.Width, $b.Height); [Drawing.Graphics]::FromImage($m).CopyFromScreen(0, 0, 0, 0, $m.Size); $m.Save("$shots/screen.png") }
    $p.Kill(); $p.WaitForExit()
  }
} finally { Get-Process Nexus -ErrorAction Ignore | Where-Object Path -eq (Resolve-Path $exe).Path | Stop-Process -Force; Remove-Item $tmp -Recurse -Force -ErrorAction Ignore }
if ($bad) { "$bad failed"; exit 1 }
