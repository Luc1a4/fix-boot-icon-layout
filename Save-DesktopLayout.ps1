# Saves the current (healthy) desktop icon layout as the reference used by DisplayGuard.ps1. Run only while the desktop looks right.
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DG.cs') -Raw -Encoding UTF8)
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'DesktopLayout.cs') -Raw -Encoding UTF8)
[DG]::EnableDpiAwareness()
$lv=[DL]::Hwnd(); if($lv -eq [IntPtr]::Zero){ throw 'desktop listview not found' }
$sp=[DL]::Spacing($lv)
$sh=New-Object -ComObject Shell.Application; $loc=0x10; $root=$null; $hwnd=0
$disp=$sh.Windows().FindWindowSW([ref]$loc,[ref]$root,8,[ref]$hwnd,1)
$vs=[DV]::Get($disp)
$fl=[DV]::Flags($disp)
$sortSpec=[DV]::GetSort($disp)
$targets=@([DG]::ActiveTargets())
$ext=@($targets | Where-Object { $_.IsExternal } | ForEach-Object { $_.Key })
$o=[ordered]@{
  saved=(Get-Date).ToString('s')
  savedOnExternal=($ext.Count -gt 0)
  externalMonitors=$ext
  monitorDpi=[DL]::MonitorDpi($lv)
  windowDpi=[DL]::WindowDpi($lv)
  viewMode=$vs[0]
  iconSize=$vs[1]
  autoArrange=(($fl -band 1) -ne 0)
  sortColumns=$sortSpec
  spacingCx=$sp[0]
  spacingCy=$sp[1]
  count=[DL]::Count($lv)
  items=@([DL]::Dump($lv))
}
$dest=Join-Path $PSScriptRoot 'good-layout.json'
$o | ConvertTo-Json -Depth 4 | Set-Content $dest -Encoding UTF8
"saved $dest : external=$($o.savedOnExternal) dpi=$($o.monitorDpi) iconSize=$($o.iconSize) spacing=$($sp[0])x$($sp[1]) sort=$([DV]::SortLabel($sortSpec)) count=$($o.count)"
