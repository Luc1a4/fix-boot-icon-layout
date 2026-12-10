# 修复开机图标排版 - Install First: saves the current healthy desktop layout and registers the per-user logon task DisplayGuard-LogonFix.
# Silent, idempotent, no admin (task runs as the current user, limited rights).

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Root = Split-Path -Parent $PSScriptRoot
$Result = Join-Path $Root 'install-result.txt'
function Write-Result([int]$Code, [string]$Text) {
    [IO.File]::WriteAllText($Result, $Text.Trim() + [Environment]::NewLine, (New-Object Text.UTF8Encoding $true))
    if ($Code -ne 0 -and -not $env:INSTALL_FIRST_QUIET) {
        try { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.MessageBox]::Show($Text, 'Install First') } catch {}
    }
    exit $Code
}

try {
    Add-Type -AssemblyName System.Windows.Forms
    $good = Join-Path $Root 'good-layout.json'
    if (-not (Test-Path -LiteralPath $good)) {
        $a = [Windows.Forms.MessageBox]::Show("现在桌面图标排列正常吗？`n点「是」会把当前排列保存为参考（good-layout.json），以后开机被改乱时自动改回。`n`nDoes the desktop icon layout look right now? Click Yes to save it as the reference.", '修复开机图标排版', 'YesNo', 'Question')
        if ($a -ne 'Yes') { Write-Result 1 'FAIL: 请在桌面图标排列正常时重新运行 Install First.bat。 / Run Install First.bat again while the desktop looks right.' }
        & (Join-Path $Root 'Save-DesktopLayout.ps1') | Out-Null
        if (-not (Test-Path -LiteralPath $good)) { Write-Result 1 'FAIL: 保存桌面排列失败。 / Could not save the desktop layout.' }
    }
    $vbs = Join-Path $Root 'DisplayGuard.vbs'
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//B //NoLogo "' + $vbs + '"')
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $trigger.Delay = 'PT3S'
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName 'DisplayGuard-LogonFix' -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null
    Write-Result 0 'OK: 已保存桌面排列并注册登录任务 DisplayGuard-LogonFix。 / Layout saved and logon task registered.'
} catch { Write-Result 1 ('FAIL: ' + $_.Exception.Message) }
