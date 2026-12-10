# Saves the current (healthy) desktop icon layout as the reference used by DisplayGuard.ps1. Run only while the desktop looks right.
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DesktopLayout.cs') -Raw -Encoding UTF8)
$lv=[DL]::Hwnd(); if($lv -eq [IntPtr]::Zero){ throw 'desktop listview not found' }
$sp=[DL]::Spacing($lv)
$sh=New-Object -ComObject Shell.Application; $loc=0x10; $root=$null; $hwnd=0
$disp=$sh.Windows().FindWindowSW([ref]$loc,[ref]$root,8,[ref]$hwnd,1)
$vs=[DV]::Get($disp)
$o=[ordered]@{ saved=(Get-Date).ToString('s'); monitorDpi=[DL]::MonitorDpi($lv); windowDpi=[DL]::WindowDpi($lv); viewMode=$vs[0]; iconSize=$vs[1]; spacingCx=$sp[0]; spacingCy=$sp[1]; count=[DL]::Count($lv); items=@([DL]::Dump($lv)) }
$dest=Join-Path $PSScriptRoot 'good-layout.json'
$o | ConvertTo-Json -Depth 4 | Set-Content $dest -Encoding UTF8
"saved $dest : dpi=$($o.monitorDpi) iconSize=$($o.iconSize) spacing=$($sp[0])x$($sp[1]) count=$($o.count)"