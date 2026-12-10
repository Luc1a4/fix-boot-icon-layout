param([switch]$Test,[switch]$ForceFix)
# DisplayGuard (logon task). 1) restore a too-low primary resolution (<1280x720), session only.
# 2) Desktop icon grid watchdog: the desktop sometimes comes up with a wrong cell size (e.g. 120x142 instead of 76x101 ->
#    fewer rows / more columns). Fix = set the cell size / icon size straight on the live desktop (no Explorer restart, no flicker);
#    Explorer restart only as last resort. Keeps watching ~3 min after logon because the display topology can flip again.
# Undo: schtasks /delete /tn DisplayGuard-LogonFix /f
$log = Join-Path $PSScriptRoot 'DisplayGuard.log'
function L($m){ ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date),$m) | Add-Content -Path $log -Encoding UTF8 }
try{ if((Test-Path $log) -and (Get-Item $log).Length -gt 150KB){ $keep=Get-Content $log -Tail 300 -Encoding UTF8; Set-Content $log $keep -Encoding UTF8 } }catch{}
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DG.cs') -Raw)
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DesktopLayout.cs') -Raw -Encoding UTF8)
[void][DG]::SetProcessDPIAware()
function Snapshot($tag){
  $s=@(); foreach($d in [DG]::Devices()){ if(($d.StateFlags -band 1) -ne 0){ $m=[DG]::Current($d.DeviceName); $p= if($d.StateFlags -band 4){'P'}else{''}
    $s += ("{0}[{1}]{2}={3}x{4}@{5}" -f $d.DeviceName,$d.DeviceString,$p,$m.dmPelsWidth,$m.dmPelsHeight,$m.dmDisplayFrequency) } }
  L "$tag $($s -join ' | ')"
}
function Primary(){ foreach($d in [DG]::Devices()){ if(($d.StateFlags -band 4) -ne 0 -and ($d.StateFlags -band 1) -ne 0){ return $d } } return $null }
$up=[int]((Get-Date)-(Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalSeconds
L "---- start (Test=$Test) uptime=${up}s"

# ---------------- layout phase first (resolution is rarely the problem and this is time critical) ----------------
$goodFile = Join-Path $PSScriptRoot 'good-layout.json'
$good = $null; if(Test-Path $goodFile){ $good = Get-Content $goodFile -Raw | ConvertFrom-Json } else { L "layout phase skipped: no good-layout.json" }
function Get-Disp(){ try{ $sh=New-Object -ComObject Shell.Application; $loc=0x10; $root=$null; $hw=0; return $sh.Windows().FindWindowSW([ref]$loc,[ref]$root,8,[ref]$hw,1) }catch{ return $null } }
function Get-LayoutState(){
  $lv=[DL]::Hwnd(); if($lv -eq [IntPtr]::Zero){ return $null }
  $sp=[DL]::Spacing($lv); $md=[DL]::MonitorDpi($lv)
  if($md -le 0){ return $null }
  $k=$md / [double]$good.monitorDpi
  $is=$null; try{ $disp=Get-Disp; if($disp){ $is=([DV]::Get($disp))[1] } }catch{}
  [pscustomobject]@{ Lv=$lv; Cx=$sp[0]; Cy=$sp[1]; MonDpi=$md; WinDpi=[DL]::WindowDpi($lv); Count=[DL]::Count($lv); IconSize=$is; ExpCx=[math]::Round($good.spacingCx*$k); ExpCy=[math]::Round($good.spacingCy*$k) }
}
function IsBad($m){ return ([math]::Abs($m.Cx-$m.ExpCx) -gt 4 -or [math]::Abs($m.Cy-$m.ExpCy) -gt 4) }
function Spi(){ $a=0;$b=0; Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public static class SPI{[DllImport("user32.dll")]public static extern bool SystemParametersInfo(int a,int b,ref int c,int d);}' -ErrorAction SilentlyContinue; [void][SPI]::SystemParametersInfo(0x000D,0,[ref]$a,0); [void][SPI]::SystemParametersInfo(0x0018,0,[ref]$b,0); "$a/$b" }
if($good){
  $fixes=0; $restarts=0; $last=''; $t0=Get-Date; $forced=[bool]$ForceFix
  while(((Get-Date)-$t0).TotalSeconds -lt 180){
    $m=Get-LayoutState
    if($null -eq $m){ if($last -ne 'nodesk'){ L "layout: desktop not ready"; $last='nodesk' }; Start-Sleep 2; continue }
    $bad = (IsBad $m) -or $forced
    $line = "spacing={0}x{1} expected={2}x{3} monDpi={4} winDpi={5} iconSize={6} items={7}" -f $m.Cx,$m.Cy,$m.ExpCx,$m.ExpCy,$m.MonDpi,$m.WinDpi,$m.IconSize,$m.Count
    if(-not $bad){ if($last -ne 'ok'){ L "layout OK $line"; $last='ok' }; if($Test){ break }; Start-Sleep 3; continue }
    # wait until the same bad reading shows twice (topology settled)
    Start-Sleep 1; $m2=Get-LayoutState
    if($null -eq $m2 -or $m2.MonDpi -ne $m.MonDpi -or $m2.Cx -ne $m.Cx){ L "layout: display still changing, retry"; continue }
    L "layout BAD $line spi=$(Spi)"; $last='bad'
    if($Test){ L "-Test: not fixing"; break }
    $forced=$false
    if($fixes -lt 8){
      $fixes++
      try{
        $disp=Get-Disp
        if($disp -and $good.iconSize -and $m.IconSize -and $m.IconSize -ne [int]$good.iconSize){ [DV]::Set($disp,[int]$good.viewMode,[int]$good.iconSize); Start-Sleep -Milliseconds 400 }
        [DL]::SetSpacing($m.Lv,[int]$m.ExpCx,[int]$m.ExpCy)
      }catch{ L "fix error: $($_.Exception.Message)" }
      Start-Sleep 1; $m3=Get-LayoutState
      if($m3){ L ("fix#{0}: now spacing={1}x{2} bad={3}" -f $fixes,$m3.Cx,$m3.Cy,(IsBad $m3)) }
      continue
    }
    if($restarts -lt 1){
      L "in-place fix did not hold -> restarting Explorer"; $restarts++; $fixes=5
      Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
      Start-Sleep 6; for($w=0;$w -lt 20;$w++){ if([DL]::Hwnd() -ne [IntPtr]::Zero){ break }; Start-Sleep 1 }; Start-Sleep 3
      continue
    }
    L "layout still bad after fixes + explorer restart - giving up"; break
  }
  $m=Get-LayoutState
  if($m){ L ("layout final spacing={0}x{1} expected={2}x{3} items={4} bad={5} fixes={6} restarts={7}" -f $m.Cx,$m.Cy,$m.ExpCx,$m.ExpCy,$m.Count,(IsBad $m),$fixes,$restarts) }
}

# ---------------- resolution phase (rare: display came up below 1280x720) ----------------
$fixed=$false
for($i=0;$i -lt 6;$i++){
  $p=Primary
  if($null -eq $p){ L "no primary display yet"; Start-Sleep 5; continue }
  $cur=[DG]::Current($p.DeviceName)
  if($cur.dmPelsWidth -ge 1280 -and $cur.dmPelsHeight -ge 720){ if($i -ge 1){ break } else { Start-Sleep 3; continue } }
  Snapshot "check#$i"
  L "LOW RES detected on $($p.DeviceName) '$($p.DeviceString)': $($cur.dmPelsWidth)x$($cur.dmPelsHeight)"
  $modes=@([DG]::Modes($p.DeviceName) | ? { $_.dmBitsPerPel -ge 32 })
  $tgt = $modes | ? { $_.dmPelsWidth -eq 1920 -and $_.dmPelsHeight -eq 1080 } | sort dmDisplayFrequency -desc | select -first 1
  if(-not $tgt){ $tgt = $modes | sort @{e={[long]$_.dmPelsWidth*$_.dmPelsHeight};d=$true},@{e={$_.dmDisplayFrequency};d=$true} | select -first 1 }
  if(-not $tgt -or ([long]$tgt.dmPelsWidth*$tgt.dmPelsHeight) -le ([long]$cur.dmPelsWidth*$cur.dmPelsHeight)){ L "no better mode available ($($modes.Count) modes)"; Start-Sleep 10; continue }
  $tgt.dmFields = 0x20 -bor 0x40000 -bor 0x80000 -bor 0x100000 -bor 0x400000
  L "target $($tgt.dmPelsWidth)x$($tgt.dmPelsHeight)@$($tgt.dmDisplayFrequency)"
  $t=[DG]::ChangeDisplaySettingsEx($p.DeviceName,[ref]$tgt,[IntPtr]::Zero,2,[IntPtr]::Zero)
  L "CDS_TEST result=$t (0=ok)"
  if($t -eq 0 -and -not $Test){ $r=[DG]::ChangeDisplaySettingsEx($p.DeviceName,[ref]$tgt,[IntPtr]::Zero,0,[IntPtr]::Zero); L "apply result=$r"; if($r -eq 0){$fixed=$true} }
  Start-Sleep 5
}
Snapshot "final"
L "---- end (resolution fixed=$fixed)"