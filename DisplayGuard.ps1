param([switch]$Test,[switch]$ForceFix,[switch]$Once,[switch]$Restart,[switch]$Stop)
# DisplayGuard (logon + resident external-monitor watcher).
# 1) Desktop icon grid watchdog: fixes wrong cell size (e.g. 120x142 instead of 76x101), icon size,
#    or stale AutoArrange grid step straight on the live desktop (no Explorer restart, no flicker;
#    Explorer restart only as last resort with cooldown), while preserving the user's active desktop
#    sort order (Name / Date Modified / Size / Item Type).
# 2) Resident watcher: listens for external monitor arrival/on, WM_DISPLAYCHANGE, monitor power-on,
#    sleep resume, session unlock, and silent drift so turning an external monitor off/on after boot
#    automatically checks and repairs desktop icon layout (and low resolution <1280x720).
# Undo: schtasks /delete /tn DisplayGuard-LogonFix /f

$log = Join-Path $PSScriptRoot 'DisplayGuard.log'
$script:logWrites = 0
function Trim-Log {
  try {
    if ((Test-Path $log) -and (Get-Item $log).Length -gt 150KB) {
      $keep = Get-Content $log -Tail 300 -Encoding UTF8
      Set-Content $log $keep -Encoding UTF8
    }
  } catch {}
}
function L($m) {
  try {
    ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $m) | Add-Content -Path $log -Encoding UTF8
    $script:logWrites++
    if (($script:logWrites % 50) -eq 0) { Trim-Log }
  } catch {}
}
Trim-Log

Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DG.cs') -Raw -Encoding UTF8)
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DesktopLayout.cs') -Raw -Encoding UTF8)
[DG]::EnableDpiAwareness()

$mutexName = 'Local\DisplayGuard_Watcher_Mutex'
$stopEventName = 'Local\DisplayGuard_Stop_Event'

if ($Stop) {
  $signaled = [DW]::SignalStop($stopEventName)
  if ($signaled) { L "---- stop signal sent" }
  exit 0
}

$watchMode = (-not $Test) -and (-not $Once) -and (-not $ForceFix)
$mutex = $null
if ($watchMode) {
  if ($Restart) {
    [void][DW]::SignalStop($stopEventName)
    Start-Sleep -Milliseconds 600
  }
  $createdNew = $false
  $mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
  if (-not $createdNew) {
    $acquired = $false
    if ($Restart) {
      try { $acquired = $mutex.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $acquired = $true }
    }
    if (-not $acquired) {
      $mutex.Dispose()
      exit 0
    }
  }
}

function Get-DisplaySummary {
  $targets = @([DG]::ActiveTargets())
  $ext = @($targets | Where-Object { $_.IsExternal })
  $extKeys = @($ext | ForEach-Object { $_.Key } | Sort-Object)
  $allKeys = @($targets | ForEach-Object { if ($_.IsExternal) { "EXT:$($_.FriendlyName)" } else { "INT:$($_.FriendlyName)" } } | Sort-Object)
  $res = @()
  foreach ($d in [DG]::Devices()) {
    if (($d.StateFlags -band 1) -ne 0) {
      $m = [DG]::Current($d.DeviceName)
      $p = if ($d.StateFlags -band 4) { 'P' } else { '' }
      $res += ("{0}{1}={2}x{3}@{4}" -f $d.DeviceName, $p, $m.dmPelsWidth, $m.dmPelsHeight, $m.dmDisplayFrequency)
    }
  }
  [pscustomobject]@{
    HasExternal = ($ext.Count -gt 0)
    ExtCount    = $ext.Count
    ExtSig      = ($extKeys -join ';')
    AllSig      = ($allKeys -join ';')
    ResSig      = ($res -join '|')
  }
}

function Snapshot($tag) {
  $s = @()
  foreach ($d in [DG]::Devices()) {
    if (($d.StateFlags -band 1) -ne 0) {
      $m = [DG]::Current($d.DeviceName)
      $p = if ($d.StateFlags -band 4) { 'P' } else { '' }
      $s += ("{0}[{1}]{2}={3}x{4}@{5}" -f $d.DeviceName, $d.DeviceString, $p, $m.dmPelsWidth, $m.dmPelsHeight, $m.dmDisplayFrequency)
    }
  }
  $ds = Get-DisplaySummary
  L "$tag $($s -join ' | ') [targets=$($ds.AllSig)]"
}

function Primary {
  foreach ($d in [DG]::Devices()) {
    if (($d.StateFlags -band 4) -ne 0 -and ($d.StateFlags -band 1) -ne 0) { return $d }
  }
  return $null
}

$goodFile = Join-Path $PSScriptRoot 'good-layout.json'
$good = $null
if (Test-Path $goodFile) {
  $good = Get-Content $goodFile -Raw -Encoding UTF8 | ConvertFrom-Json
} else {
  L "layout phase skipped: no good-layout.json"
}

$script:savedOnExternal = $null
if ($good -and $good.PSObject.Properties['savedOnExternal']) {
  $script:savedOnExternal = [bool]$good.savedOnExternal
}

$script:lastKnownSort = ""
if ($good -and $good.PSObject.Properties['sortColumns'] -and $good.sortColumns) {
  $script:lastKnownSort = [string]$good.sortColumns
}

function Sync-HealthySort([string]$sortSpec) {
  if ([string]::IsNullOrEmpty($sortSpec)) { return }
  if ($sortSpec -eq $script:lastKnownSort) { return }
  $script:lastKnownSort = $sortSpec
  L "sort mode tracked: $([DV]::SortLabel($sortSpec))"
  if ($good -and (Test-Path $goodFile) -and (-not $Test)) {
    try {
      if ($good.PSObject.Properties['sortColumns']) {
        $good.sortColumns = $sortSpec
      } else {
        $good | Add-Member -NotePropertyName 'sortColumns' -NotePropertyValue $sortSpec
      }
      $good | ConvertTo-Json -Depth 4 | Set-Content $goodFile -Encoding UTF8
    } catch {}
  }
}

function Get-DesktopViewInfo {
  $sh = $null; $wins = $null; $disp = $null
  try {
    $sh = New-Object -ComObject Shell.Application
    $wins = $sh.Windows()
    $loc = 0x10; $root = $null; $hw = 0
    $disp = $wins.FindWindowSW([ref]$loc, [ref]$root, 8, [ref]$hw, 1)
    if ($disp) {
      $vs = [DV]::Get($disp)
      $fl = [DV]::Flags($disp)
      $ss = ""
      try { $ss = [DV]::GetSort($disp) } catch {}
      return [pscustomobject]@{
        ViewMode    = $vs[0]
        IconSize    = $vs[1]
        AutoArrange = (($fl -band 1) -ne 0)
        SortSpec    = $ss
      }
    }
  } catch {}
  finally {
    foreach ($o in @($disp, $wins, $sh)) {
      if ($null -ne $o) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) } catch {} }
    }
  }
  return $null
}

function Set-DesktopIconSize([int]$mode, [int]$size) {
  $sh = $null; $wins = $null; $disp = $null
  try {
    $sh = New-Object -ComObject Shell.Application
    $wins = $sh.Windows()
    $loc = 0x10; $root = $null; $hw = 0
    $disp = $wins.FindWindowSW([ref]$loc, [ref]$root, 8, [ref]$hw, 1)
    if ($disp) { [DV]::Set($disp, $mode, $size); return $true }
  } catch {
    L "iconSize fix error: $($_.Exception.Message)"
  }
  finally {
    foreach ($o in @($disp, $wins, $sh)) {
      if ($null -ne $o) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) } catch {} }
    }
  }
  return $false
}

function Set-DesktopSort([string]$sortSpec, [bool]$forceResort = $true) {
  if ([string]::IsNullOrEmpty($sortSpec)) { return $false }
  $sh = $null; $wins = $null; $disp = $null
  try {
    $sh = New-Object -ComObject Shell.Application
    $wins = $sh.Windows()
    $loc = 0x10; $root = $null; $hw = 0
    $disp = $wins.FindWindowSW([ref]$loc, [ref]$root, 8, [ref]$hw, 1)
    if ($disp) { return [DV]::SetSort($disp, $sortSpec, $forceResort) }
  } catch {
    L "sort restore error: $($_.Exception.Message)"
  }
  finally {
    foreach ($o in @($disp, $wins, $sh)) {
      if ($null -ne $o) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) } catch {} }
    }
  }
  return $false
}

function Get-LayoutState([switch]$Full) {
  if (-not $good) { return $null }
  $lv = [DL]::Hwnd()
  if ($lv -eq [IntPtr]::Zero) { return $null }
  $sp = [DL]::Spacing($lv)
  $md = [DL]::MonitorDpi($lv)
  if ($md -le 0) { return $null }
  $k = $md / [double]$good.monitorDpi
  $expCx = [int][math]::Round($good.spacingCx * $k)
  $expCy = [int][math]::Round($good.spacingCy * $k)
  $is = $null; $autoArr = $false; $stepDx = 0; $stepDy = 0; $sortSpec = ""
  if ($Full) {
    $vi = Get-DesktopViewInfo
    if ($vi) {
      $is = $vi.IconSize
      $autoArr = $vi.AutoArrange
      $sortSpec = $vi.SortSpec
    }
    if ($autoArr) {
      $st = [DL]::ActualStep($lv)
      $stepDx = $st[0]; $stepDy = $st[1]
    }
  }
  $spacingBad = ([math]::Abs($sp[0] - $expCx) -gt 4 -or [math]::Abs($sp[1] - $expCy) -gt 4)
  $iconBad = ($Full -and $good.iconSize -and $is -and ($is -ne [int]$good.iconSize))
  $stepBad = ($Full -and $autoArr -and (
    ($stepDx -gt 0 -and [math]::Abs($stepDx - $expCx) -gt 6) -or
    ($stepDy -gt 0 -and [math]::Abs($stepDy - $expCy) -gt 6)
  ))
  [pscustomobject]@{
    Lv          = $lv
    Cx          = $sp[0]
    Cy          = $sp[1]
    MonDpi      = $md
    WinDpi      = [DL]::WindowDpi($lv)
    Count       = [DL]::Count($lv)
    IconSize    = $is
    AutoArrange = $autoArr
    SortSpec    = $sortSpec
    StepDx      = $stepDx
    StepDy      = $stepDy
    ExpCx       = $expCx
    ExpCy       = $expCy
    SpacingBad  = $spacingBad
    IconBad     = $iconBad
    StepBad     = $stepBad
    Bad         = ($spacingBad -or $iconBad -or $stepBad)
  }
}

function Should-EnforceLayout($dispSum, $m) {
  if (-not $good) { return $false }
  if ($dispSum.HasExternal) { return $true }
  if ($script:savedOnExternal -eq $true) { return $false }
  if ($m -and $m.MonDpi -ne [int]$good.monitorDpi) { return $false }
  return $true
}

Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public static class SPI{[DllImport("user32.dll")]public static extern bool SystemParametersInfo(int a,int b,ref int c,int d);}' -ErrorAction SilentlyContinue
function Spi {
  $a = 0; $b = 0
  [void][SPI]::SystemParametersInfo(0x000D, 0, [ref]$a, 0)
  [void][SPI]::SystemParametersInfo(0x0018, 0, [ref]$b, 0)
  "$a/$b"
}

function Wait-Interruptible([int]$ms) {
  if ($watchMode) {
    $ev = [DW]::WaitEvent($ms)
    return $ev
  }
  Start-Sleep -Milliseconds $ms
  return ""
}

$script:lastExplorerRestart = $null
$script:suppressedSig = ""

function Invoke-ResolutionCheck([switch]$Quick) {
  $fixed = $false
  $maxIter = if ($Quick) { 2 } else { 6 }
  for ($i = 0; $i -lt $maxIter; $i++) {
    if ($watchMode -and [DW]::StopRequested) { break }
    $p = Primary
    if ($null -eq $p) {
      if ($Quick) { break }
      L "no primary display yet"
      if ((Wait-Interruptible 3000) -eq 'STOP') { break }
      continue
    }
    $cur = [DG]::Current($p.DeviceName)
    if ($cur.dmPelsWidth -ge 1280 -and $cur.dmPelsHeight -ge 720) {
      if ($Quick -or $i -ge 1) { break }
      if ((Wait-Interruptible 2000) -eq 'STOP') { break }
      continue
    }
    Snapshot "lowres#$i"
    L "LOW RES detected on $($p.DeviceName) '$($p.DeviceString)': $($cur.dmPelsWidth)x$($cur.dmPelsHeight)"
    $modes = @([DG]::Modes($p.DeviceName) | Where-Object { $_.dmBitsPerPel -ge 32 })
    $tgt = $modes | Where-Object { $_.dmPelsWidth -eq 1920 -and $_.dmPelsHeight -eq 1080 } | Sort-Object dmDisplayFrequency -Descending | Select-Object -First 1
    if (-not $tgt) {
      $tgt = $modes | Sort-Object @{ e = { [long]$_.dmPelsWidth * $_.dmPelsHeight }; d = $true }, @{ e = { $_.dmDisplayFrequency }; d = $true } | Select-Object -First 1
    }
    if (-not $tgt -or ([long]$tgt.dmPelsWidth * $tgt.dmPelsHeight) -le ([long]$cur.dmPelsWidth * $cur.dmPelsHeight)) {
      L "no better mode available ($($modes.Count) modes)"
      if ((Wait-Interruptible 5000) -eq 'STOP') { break }
      continue
    }
    $tgt.dmFields = 0x20 -bor 0x40000 -bor 0x80000 -bor 0x100000 -bor 0x400000
    L "target $($tgt.dmPelsWidth)x$($tgt.dmPelsHeight)@$($tgt.dmDisplayFrequency)"
    $t = [DG]::ChangeDisplaySettingsEx($p.DeviceName, [ref]$tgt, [IntPtr]::Zero, 2, [IntPtr]::Zero)
    L "CDS_TEST result=$t (0=ok)"
    if ($t -eq 0 -and -not $Test) {
      $r = [DG]::ChangeDisplaySettingsEx($p.DeviceName, [ref]$tgt, [IntPtr]::Zero, 0, [IntPtr]::Zero)
      L "apply result=$r"
      if ($r -eq 0) { $fixed = $true }
    }
    if ((Wait-Interruptible 4000) -eq 'STOP') { break }
  }
  return $fixed
}

function Invoke-BurstWatch([string]$Reason, [int]$DurationSec, [bool]$ForceOnce = $false) {
  if (-not $good) { return }
  $fixes = 0; $restarts = 0; $last = ''; $forced = $ForceOnce
  $t0 = Get-Date
  $deadline = $t0.AddSeconds($DurationSec)
  $maxDeadline = $t0.AddSeconds([math]::Max($DurationSec, 180))
  $resChecked = $false

  while ((Get-Date) -lt $deadline) {
    if ($watchMode -and [DW]::StopRequested) { break }
    $dispSum = Get-DisplaySummary
    $m = Get-LayoutState -Full

    if ($null -eq $m) {
      if ($last -ne 'nodesk') { L "layout ($Reason): desktop not ready"; $last = 'nodesk' }
      if ((Wait-Interruptible 1500) -eq 'STOP') { break }
      continue
    }

    if (-not (Should-EnforceLayout $dispSum $m)) {
      if ($last -ne 'skip_int') {
        L "layout ($Reason): skipped (external off, monDpi=$($m.MonDpi), targets=$($dispSum.AllSig))"
        $last = 'skip_int'
      }
      break
    }

    if (-not $resChecked) {
      $resChecked = $true
      [void](Invoke-ResolutionCheck -Quick)
    }

    $bad = $m.Bad -or $forced
    $sortLabel = [DV]::SortLabel($m.SortSpec)
    $line = "spacing=$($m.Cx)x$($m.Cy) step=$($m.StepDx)x$($m.StepDy) expected=$($m.ExpCx)x$($m.ExpCy) monDpi=$($m.MonDpi) winDpi=$($m.WinDpi) iconSize=$($m.IconSize) sort=$sortLabel items=$($m.Count)"
    if (-not $bad) {
      if ($m.SortSpec) { Sync-HealthySort $m.SortSpec }
      if ($last -ne 'ok') { L "layout OK ($Reason) $line"; $last = 'ok' }
      $script:suppressedSig = ""
      if ($Test -or $Once -or $ForceFix) { break }
      $ev = Wait-Interruptible 1500
      if ($ev -eq 'STOP') { break }
      if ($ev -match 'MONITOR_ARRIVAL|WM_DISPLAYCHANGE|DISPLAY_POWER_ON|POWER_RESUME|SESSION_UNLOCK|WM_DPICHANGED') {
        $extDead = (Get-Date).AddSeconds(20)
        if ($extDead -gt $deadline -and $extDead -le $maxDeadline) { $deadline = $extDead }
      }
      continue
    }

    # Wait 1s for topology / Explorer to settle before applying fix
    if ((Wait-Interruptible 1000) -eq 'STOP') { break }
    $m2 = Get-LayoutState -Full
    if ($null -eq $m2 -or $m2.MonDpi -ne $m.MonDpi -or $m2.Cx -ne $m.Cx -or $m2.Cy -ne $m.Cy) {
      L "layout ($Reason): display still changing, retry"
      continue
    }
    if (-not ($m2.Bad -or $forced)) { continue }

    $targetSort = if ($m2.SortSpec) { $m2.SortSpec } else { $script:lastKnownSort }
    $line2 = "spacing=$($m2.Cx)x$($m2.Cy) step=$($m2.StepDx)x$($m2.StepDy) expected=$($m2.ExpCx)x$($m2.ExpCy) monDpi=$($m2.MonDpi) winDpi=$($m2.WinDpi) iconSize=$($m2.IconSize) sort=$([DV]::SortLabel($targetSort)) items=$($m2.Count)"
    L "layout BAD ($Reason) $line2 spi=$(Spi)"
    $last = 'bad'
    if ($Test) { L "-Test: not fixing"; break }
    $forced = $false

    if ($fixes -lt 8) {
      $fixes++
      $sortApplied = $false
      try {
        if ($m2.IconBad -and $good.iconSize) {
          [void](Set-DesktopIconSize ([int]$good.viewMode) ([int]$good.iconSize))
          Start-Sleep -Milliseconds 400
        }
        if ($m2.StepBad -and (-not $m2.SpacingBad)) {
          # Spacing value already matches expected, but actual icon coordinates are still off -> nudge
          [DL]::SetSpacing($m2.Lv, [int]$m2.ExpCx + 1, [int]$m2.ExpCy)
          Start-Sleep -Milliseconds 150
        }
        # Set spacing in place WITHOUT raw LVM_ARRANGE (never scramble icon order)
        [DL]::SetSpacing($m2.Lv, [int]$m2.ExpCx, [int]$m2.ExpCy)
        Start-Sleep -Milliseconds 150
        # Re-apply the user's active desktop sort order (e.g. Name / Date Modified / Size / Type)
        # when AutoArrange is enabled, so displaced/overflowed icons return to the exact sort order.
        if ($m2.AutoArrange -and $targetSort) {
          $sortApplied = Set-DesktopSort $targetSort $true
          Start-Sleep -Milliseconds 150
          # Guard: ensure SetSort did not drift spacing away from expected
          $spCheck = [DL]::Spacing($m2.Lv)
          if ([math]::Abs($spCheck[0] - $m2.ExpCx) -gt 4 -or [math]::Abs($spCheck[1] - $m2.ExpCy) -gt 4) {
            [DL]::SetSpacing($m2.Lv, [int]$m2.ExpCx, [int]$m2.ExpCy)
          }
        }
      } catch {
        L "fix error: $($_.Exception.Message)"
      }
      if ((Wait-Interruptible 800) -eq 'STOP') { break }
      $m3 = Get-LayoutState -Full
      if ($m3) {
        L ("fix#{0}: now spacing={1}x{2} step={3}x{4} iconSize={5} sort={6}(reapplied={7}) bad={8}" -f $fixes, $m3.Cx, $m3.Cy, $m3.StepDx, $m3.StepDy, $m3.IconSize, [DV]::SortLabel($m3.SortSpec), $sortApplied, $m3.Bad)
        if (-not $m3.Bad) {
          $script:suppressedSig = ""
          if ($m3.SortSpec) { Sync-HealthySort $m3.SortSpec }
        }
      }
      continue
    }

    $canRestart = ($restarts -lt 1) -and ($null -eq $script:lastExplorerRestart -or ((Get-Date) - $script:lastExplorerRestart).TotalMinutes -ge 10)
    if ($canRestart) {
      L "in-place fix did not hold ($Reason) -> restarting Explorer"
      $restarts++; $fixes = 5; $script:lastExplorerRestart = Get-Date
      Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
      if ((Wait-Interruptible 6000) -eq 'STOP') { break }
      for ($w = 0; $w -lt 20; $w++) {
        if ([DL]::Hwnd() -ne [IntPtr]::Zero) { break }
        if ((Wait-Interruptible 1000) -eq 'STOP') { break }
      }
      if ((Wait-Interruptible 3000) -eq 'STOP') { break }
      if ($script:lastKnownSort) {
        [void](Set-DesktopSort $script:lastKnownSort $false)
      }
      continue
    }

    L "layout still bad after fixes + explorer restart - giving up ($Reason)"
    $script:suppressedSig = "$($dispSum.ExtSig)|$($m2.Cx)x$($m2.Cy)|$($m2.StepDx)x$($m2.StepDy)|$($m2.IconSize)"
    break
  }

  $mf = Get-LayoutState -Full
  if ($mf) {
    L ("layout final ($Reason) spacing={0}x{1} step={2}x{3} expected={4}x{5} sort={6} items={7} bad={8} fixes={9} restarts={10}" -f $mf.Cx, $mf.Cy, $mf.StepDx, $mf.StepDy, $mf.ExpCx, $mf.ExpCy, [DV]::SortLabel($mf.SortSpec), $mf.Count, $mf.Bad, $fixes, $restarts)
  }
}

$up = [int]((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalSeconds
$modeStr = if ($Test) { 'test' } elseif ($ForceFix) { 'force' } elseif ($Once) { 'once' } else { 'watch' }
L "---- start (mode=$modeStr Test=$Test) uptime=${up}s"
Snapshot "init"

if (-not $watchMode) {
  Invoke-BurstWatch -Reason $modeStr -DurationSec 15 -ForceOnce ([bool]$ForceFix)
  $resFixed = Invoke-ResolutionCheck -Quick
  Snapshot "final"
  L "---- end (resolution fixed=$resFixed)"
  exit 0
}

try {
  $wOk = [DW]::Start($stopEventName)
  L "watcher started ok=$wOk ($([DW]::InitInfo))"

  $initDur = if ($up -lt 300) { 180 } else { 20 }
  $initReason = if ($up -lt 300) { 'logon' } else { 'startup' }
  Invoke-BurstWatch -Reason $initReason -DurationSec $initDur
  [void](Invoke-ResolutionCheck -Quick)

  $prevDisp = Get-DisplaySummary
  $prevLv = [DL]::Hwnd()
  $idleTicks = 0
  [DG]::TrimMemory()

  while (-not [DW]::StopRequested) {
    $ev = [DW]::WaitEvent(5000)
    if ($ev -eq 'STOP' -or [DW]::StopRequested) { break }
    if ($ev) {
      # Coalesce rapid display/PnP/power message clusters and let GPU driver update QueryDisplayConfig
      $ev2 = Wait-Interruptible 600
      if ($ev2 -eq 'STOP' -or [DW]::StopRequested) { break }
      if ($ev2) {
        $ev = (@(($ev -split ',') + ($ev2 -split ',')) | Where-Object { $_ } | Select-Object -Unique) -join ','
      }
    }

    $disp = Get-DisplaySummary
    $lv = [DL]::Hwnd()
    $explorerRestarted = ($lv -ne [IntPtr]::Zero -and $prevLv -ne [IntPtr]::Zero -and $lv -ne $prevLv)
    $extTurnedOn = (-not $prevDisp.HasExternal) -and $disp.HasExternal
    $extTurnedOff = $prevDisp.HasExternal -and (-not $disp.HasExternal)
    $extChanged = $prevDisp.HasExternal -and $disp.HasExternal -and ($disp.ExtSig -ne $prevDisp.ExtSig)
    $resChanged = ($disp.ResSig -ne $prevDisp.ResSig)

    $triggerReason = $null
    $burstSec = 25

    if ($extTurnedOn) {
      $evNote = if ($ev) { $ev } else { 'poll' }
      L "external monitor ON ($evNote): $($disp.ExtSig) [$($disp.ResSig)]"
      $triggerReason = 'external_on'
      $burstSec = 30
    } elseif ($extChanged) {
      $evNote = if ($ev) { $ev } else { 'poll' }
      L "external monitor changed ($evNote): $($prevDisp.ExtSig) -> $($disp.ExtSig)"
      $triggerReason = 'external_changed'
      $burstSec = 30
    } elseif ($extTurnedOff) {
      $evNote = if ($ev) { $ev } else { 'poll' }
      L "external monitor OFF ($evNote) active=$($disp.AllSig)"
    } elseif ($disp.HasExternal -or ($script:savedOnExternal -eq $false)) {
      if ($explorerRestarted) {
        L "explorer restarted while display active: $($disp.ExtSig)"
        $triggerReason = 'explorer_restart'
      } elseif ($ev -and ($ev -match 'MONITOR_ARRIVAL|WM_DISPLAYCHANGE|DISPLAY_POWER_ON|POWER_RESUME|SESSION_UNLOCK|CONSOLE_CONNECT|REMOTE_CONNECT|WM_DPICHANGED|SPI_LAYOUT_CHANGE')) {
        L "display trigger ($ev): $($disp.ExtSig) [$($disp.ResSig)]"
        $triggerReason = $ev
      } elseif (($ev -match 'DEVNODES_CHANGED') -and $resChanged) {
        L "display topology changed ($ev): $($disp.ResSig)"
        $triggerReason = 'topology_change'
      } elseif ($resChanged) {
        L "resolution/display changed: $($prevDisp.ResSig) -> $($disp.ResSig)"
        $triggerReason = 'res_change'
      } elseif ([DW]::DisplayPowerOn) {
        # Lightweight silent fallback check (zero COM allocations on most ticks, ~0.1ms)
        $mQuick = Get-LayoutState
        if ($mQuick -and (Should-EnforceLayout $disp $mQuick)) {
          if ($mQuick.Bad) {
            if ($script:suppressedSig -notlike "$($disp.ExtSig)|$($mQuick.Cx)x$($mQuick.Cy)|*") {
              L "silent drift detected: spacing=$($mQuick.Cx)x$($mQuick.Cy) expected=$($mQuick.ExpCx)x$($mQuick.ExpCy) monDpi=$($mQuick.MonDpi)"
              $triggerReason = 'poll_bad'
            }
          } else {
            $script:suppressedSig = ""
            # Periodically (~every 30s) track if user changed desktop Sort By (Name / Date Modified / Size / Type)
            $idleTicks++
            if (($idleTicks % 6) -eq 0) {
              $vi = Get-DesktopViewInfo
              if ($vi -and $vi.SortSpec) { Sync-HealthySort $vi.SortSpec }
            }
          }
        }
        $p = Primary
        if ($p) {
          $cur = [DG]::Current($p.DeviceName)
          if ($cur.dmPelsWidth -lt 1280 -or $cur.dmPelsHeight -lt 720) {
            [void](Invoke-ResolutionCheck -Quick)
          }
        }
      }
    }

    if ($triggerReason) {
      $script:suppressedSig = ""
      if ($triggerReason -in @('external_on', 'external_changed') -or $triggerReason -match 'MONITOR_ARRIVAL|DISPLAY_POWER_ON|POWER_RESUME') {
        if ((Wait-Interruptible 800) -eq 'STOP') { break }
      }
      Invoke-BurstWatch -Reason $triggerReason -DurationSec $burstSec
      [void](Invoke-ResolutionCheck -Quick)
      [void][DW]::DrainEvents()
      $disp = Get-DisplaySummary
      $lv = [DL]::Hwnd()
      [DG]::TrimMemory()
    }

    $prevDisp = $disp
    $prevLv = $lv
  }
} finally {
  [DW]::Stop()
  L "---- watcher stopped"
  if ($mutex) {
    try { $mutex.ReleaseMutex() } catch {}
    $mutex.Dispose()
  }
}
