# Runs the built program on this Windows: its own checks, a picture of every page, a picture of the real window, and what it costs. Leaves nothing behind.
$ErrorActionPreference = 'Stop'; $exe = "$PSScriptRoot/dist/Nexus/Nexus.exe"; $tmp = Join-Path $env:TEMP ("nexus-" + [guid]::NewGuid().ToString('n').Substring(0, 8)); $shots = "$PSScriptRoot/dist/pictures"; New-Item $shots -ItemType Directory -Force | Out-Null; $bad = 0
# With the path cut to Windows itself, so a library that was forgotten is noticed here and not on somebody's laptop.
# Swift says where it stopped if its own helper is there; the helper is only for this test and not packed.
$helper = Get-Command swift-backtrace.exe -ErrorAction Ignore; if ($helper) { $env:SWIFT_BACKTRACE = "enable=yes,interactive=no,color=no,threads=crashed,limit=40,swift-backtrace=$($helper.Source)" }; $dbg = Get-ChildItem "${env:ProgramFiles(x86)}/Windows Kits/10/Debuggers/x64/cdb.exe" -ErrorAction Ignore
$env:PATH = "$env:windir/System32;$env:windir"; $now = '1794939600'
function Start-Nexus([string[]]$a, $out) { $p = @{ FilePath = $exe; ArgumentList = $a; PassThru = $true }; if ($out) { $p.RedirectStandardOutput = $out; $p.RedirectStandardError = "$out.err" }; Start-Process @p }
try {
  New-Item $tmp -ItemType Directory | Out-Null
  # Two invented browser profiles, only on a machine made for tests and only where nobody has used Chrome.
  $state = "$env:LOCALAPPDATA/Google/Chrome/User Data/Local State"; if ($env:CI -and -not (Test-Path $state)) { New-Item (Split-Path $state) -ItemType Directory -Force | Out-Null; '{"profile":{"info_cache":{"Default":{"name":"Home","gaia_id":"1"},"Profile 1":{"name":"School","gaia_id":"2","user_name":"student@school.example"}}}}' | Set-Content $state; $env:NEXUS_TEST_PROFILES = '1' }
  $p = Start-Nexus @('--check', '--home', "$tmp/check") "$tmp/check.txt"; $null = $p.Handle; if (-not $p.WaitForExit(60000)) { $p.Kill(); 'the checks did not end'; $bad++ }; Get-Content "$tmp/check.txt", "$tmp/check.txt.err"; if ($p.ExitCode -ne 0) { "checks ended with $($p.ExitCode) (0x$($p.ExitCode.ToString('X8')))"; $bad++; if ($dbg) { & $dbg.FullName -G -c 'sxd av; sxi ld; g; kn 40; q' $exe --check --home "$tmp/again" 2>&1 | Select-Object -Last 60 } else { 'no debugger here' } }
  $p = Start-Nexus @('--sample', '--now', $now, '--home', "$tmp/pictures", '--pictures', $shots); $null = $p.Handle; if (-not $p.WaitForExit(60000)) { $p.Kill(); 'the pictures did not end'; $bad++ }; "$((Get-ChildItem $shots -Filter *.png).Count) pictures, ended with $($p.ExitCode)"; if ((Get-ChildItem $shots -Filter *.png).Count -lt 14) { $bad++ }
  # The real window on the real screen, twice: the second start is a warm one.
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  # Windows Server has "Animation effects" off, and Nexus keeps still then. On for this test, as on a student's laptop, and put back after.
  Add-Type -Name Spi -Namespace Nx -MemberDefinition '[DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, out int v, uint f); [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] public static extern bool Put(uint a, uint b, System.IntPtr v, uint f);'
  $had = 0; [void][Nx.Spi]::SystemParametersInfo(0x1042, 0, [ref]$had, 0); [void][Nx.Spi]::Put(0x1043, 0, [IntPtr]1, 0)
  function Get-Screen { $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $m = [Drawing.Bitmap]::new($b.Width, $b.Height); $g = [Drawing.Graphics]::FromImage($m); $g.CopyFromScreen(0, 0, 0, 0, $m.Size); $g.Dispose(); $m }
  # First Today, whose moving pictures are all below the edge: nothing may move or work then. After it a course, whose picture is in sight.
  foreach ($i in 1..2) {
    $t = [Diagnostics.Stopwatch]::StartNew(); $more = if ($i -eq 2) { @('nexus:course') } else { @() }; $p = Start-Nexus (@('--sample', '--now', $now, '--home', "$tmp/run") + $more); $null = $p.Handle; while (-not $p.HasExited -and $p.MainWindowHandle -eq 0 -and $t.ElapsedMilliseconds -lt 20000) { Start-Sleep -Milliseconds 10; $p.Refresh() }; $ms = $t.ElapsedMilliseconds; Start-Sleep 5; $p.Refresh(); if ($p.HasExited) { "ended by itself: $($p.ExitCode)"; $bad++; break }
    $c = $p.TotalProcessorTime.TotalMilliseconds; Start-Sleep 8; $p.Refresh(); $busy = [math]::Round(($p.TotalProcessorTime.TotalMilliseconds - $c) / 80, 2); "start $i`: window after $ms ms; private $([math]::Round($p.PrivateMemorySize64 / 1MB, 1)) MB, working set $([math]::Round($p.WorkingSet64 / 1MB, 1)) MB; $busy % of one core$(if ($i -eq 2) { ' while its picture moves' } else { ' with nothing moving in sight' })"
    # The picture lies in the upper half of the window: does it change by itself?
    $x = Get-Screen; Start-Sleep -Milliseconds 700; $y = Get-Screen; $other = 0; foreach ($px in 0..79) { foreach ($py in 0..19) { $u = [int]($x.Width * (0.25 + $px / 120)); $v = [int]($x.Height * (0.14 + $py / 90)); if ($x.GetPixel($u, $v) -ne $y.GetPixel($u, $v)) { $other++ } } }
    "the picture moved in $other of 1600 places"; if ($i -eq 2 -and $other -lt 10) { 'the picture stands still'; $bad++ }; if ($i -eq 1 -and ($other -gt 40 -or $busy -gt 10)) { 'something works where nobody sees it'; $bad++ }; $y.Save("$shots/screen$i.png")
    $p.Kill(); $p.WaitForExit()
  }
} finally { if ($env:NEXUS_TEST_PROFILES) { Remove-Item $state -Force -ErrorAction Ignore }; if (Get-Variable had -ErrorAction Ignore) { [void][Nx.Spi]::Put(0x1043, 0, [IntPtr]$had, 0) }; Get-Process Nexus -ErrorAction Ignore | Where-Object Path -eq (Resolve-Path $exe).Path | Stop-Process -Force; Remove-Item $tmp -Recurse -Force -ErrorAction Ignore }
if ($bad) { "$bad failed"; exit 1 }
