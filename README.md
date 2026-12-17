# 修复开机图标排版 / Desktop Icon Layout Fix

> 主要针对 Windows 10 / 11 笔记本外接屏幕的情况：开机/登录后，或开机后手动开关、拔插、唤醒外接屏幕时，桌面图标网格被改乱（行数变少、列变多、间距变大）自动原地改回；主显示器分辨率被降到 1280×720 以下时也会自动恢复。
>
> Mainly for Windows 10 / 11 laptops with an external monitor: automatically restores the desktop icon grid in place after boot/logon and every time an external monitor is turned back on, reconnected or woken up, and restores a primary resolution that dropped below 1280×720.

> [!WARNING]
> 仅限个人学习、研究和个人使用。使用前请阅读 [免责声明](DISCLAIMER.md)。
> For personal study, research and personal use only. Please read the [Disclaimer](DISCLAIMER.md) first.

## 功能 / Features

- **开机与外接屏常驻守护**：开机后先做高频巡检，之后转为低占用常驻后台守护（空转接近 0% CPU）；监听显示器插拔、`WM_DISPLAYCHANGE`、屏幕电源唤醒、休眠恢复和锁屏解锁，每次外接屏幕重新开启时自动触发检测与修复 / Logon burst check plus lightweight resident watcher: listens for monitor arrival, display changes, monitor power-on, sleep resume and session unlock, checking and repairing automatically whenever an external monitor turns on
- **区分内外屏，不误改内屏**：通过 `QueryDisplayConfig` 识别外接屏与笔记本内屏，外接屏关闭切回高 DPI 内屏时自动跳过，重新打开外接屏后立即检查修复 / External-vs-internal display detection via `QueryDisplayConfig`: skips enforcement while only the internal panel is active, then checks and fixes as soon as an external monitor comes back on
- **原地修复不闪屏且保留原排序方式**：直接调整桌面 ListView 网格间距与图标大小，并校验 AutoArrange 下的实际图标行列步长，无需重启资源管理器（仅在多次原地修复仍不稳时才重启一次 Explorer）；修复后自动按你当前使用的桌面排序方式（名称 / 修改日期 / 大小 / 项目类型）重新应用排序，不打乱原有顺序 / Fixes grid spacing, icon size and stale AutoArrange icon pitch in place without restarting Explorer, and preserves/re-applies your active desktop sort order (Name / Date Modified / Size / Item Type)
- **静默漂移兜底**：即使部分显示器/显卡驱动静默重握手未发送系统广播，轻量兜底检查也能在数秒内捕获并自动修复 / Lightweight fallback check catches silent HDMI/driver spacing drift within seconds even when no broadcast event is emitted
- **低分辨率恢复**：主显示器分辨率低于 1280×720 时自动恢复最佳分辨率（仅当前会话）/ Restores a too-low primary resolution below 1280×720 (session only)
- **自动日志轮转**：日志写在程序目录的 `DisplayGuard.log`，超过 150KB 自动截断 / Log in the program folder, trimmed automatically

## 运行环境 / Requirements

- Windows 10 / 11（主要用于笔记本外接屏幕），系统自带 Windows PowerShell 5.1；不需要管理员权限，无需安装额外运行库 / Windows 10 / 11 (mainly laptops with an external monitor), built-in Windows PowerShell 5.1, no admin rights and no extra runtime required

## 安装 / Installation

1. 下载最新完整压缩包 [fix-boot-icon-layout_v1.1.1.zip](https://github.com/Luc1a4/fix-boot-icon-layout/releases/latest/download/fix-boot-icon-layout_v1.1.1.zip) 并解压（或克隆本仓库）到一个固定文件夹，之后不要移动；移动后重新运行安装。/ Download [fix-boot-icon-layout_v1.1.1.zip](https://github.com/Luc1a4/fix-boot-icon-layout/releases/latest/download/fix-boot-icon-layout_v1.1.1.zip) and extract it (or clone this repo) into a fixed folder; re-run the installer if you move it.
2. 在外接屏幕开启且桌面图标排列**正常**时，双击 `Install First.bat`：弹出对话框确认后，保存当前排列为参考 `good-layout.json`，为当前用户注册登录常驻任务 `DisplayGuard-LogonFix`（无超时限制）并立即启动守护。/ With the external monitor on and the desktop looking right, run `Install First.bat`; confirm the dialog to save the reference layout, register the unlimited-runtime logon task `DisplayGuard-LogonFix`, and start the watcher immediately.

### 静默安装 / 命令行 (Silent install / CLI)

无人值守安装：在桌面排列正常时先保存参考排列，再运行安装（已有 `good-layout.json` 时不弹确认框）。退出码 `0` 表示成功，`1` 表示失败，结果写在 `install-result.txt`。/ Unattended install: save the reference while the desktop looks right, then run the installer (no confirmation dialog when `good-layout.json` exists). Exit code `0` = success, `1` = failure; the result is written to `install-result.txt`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Save-DesktopLayout.ps1
$p = Start-Process -FilePath $env:ComSpec -ArgumentList '/c','"Install First.bat"' -WorkingDirectory (Get-Location) -WindowStyle Hidden -Wait -PassThru
$p.ExitCode
Get-Content -Encoding UTF8 .\install-result.txt
```

设置环境变量 `INSTALL_FIRST_QUIET=1` 时，安装失败也不弹提示框。/ With `INSTALL_FIRST_QUIET=1`, no error popup is shown if the install fails.

## 使用 / Usage

- 安装后自动常驻运行，并在每次登录及每次外接屏幕重新开启时自动检测修复，无需手动操作。/ Runs silently in the background after install, protecting every logon and every external monitor turn-on automatically.
- 立即手动检测修复一次 / Check & fix once now：双击 `修复开机图标排版.bat`（或运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\DisplayGuard.ps1 -Once`）
- 只检测不修复 / Check only：`powershell -NoProfile -ExecutionPolicy Bypass -File .\DisplayGuard.ps1 -Test`
- 重新保存参考排列并重启守护 / Re-save reference and restart watcher：
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\Save-DesktopLayout.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File .\DisplayGuard.ps1 -Restart
  ```
- 停止常驻守护 / Stop resident watcher：`powershell -NoProfile -ExecutionPolicy Bypass -File .\DisplayGuard.ps1 -Stop`
- 卸载 / Uninstall：双击 `Uninstall.bat`（停止常驻守护并删除计划任务）

## 目录结构 / Project structure

```text
.
├── Install First.bat          一键安装（保存排列 + 注册并启动常驻任务）/ installer
├── 修复开机图标排版.bat         立即检测修复一次 / check & fix once now
├── Uninstall.bat              停止守护并删除登录任务 / stop watcher & remove task
├── DisplayGuard.ps1 / .vbs    主程序与静默启动包装 / main watcher & hidden wrapper
├── DG.cs  DesktopLayout.cs    Win32 显示监听与桌面布局互操作 / Win32 interop
├── Save-DesktopLayout.ps1     保存参考排列 / save reference layout
├── scripts/Deploy.ps1         安装脚本 / installer helper
├── README.md  LICENSE  DISCLAIMER.md  THIRD_PARTY.md
```

## 免责声明 / Disclaimer

本项目仅供个人学习、研究和个人使用，不得用于商业用途或任何违法用途。

- 本项目按“原样”提供，不提供任何明示或默示的担保，包括但不限于适销性、特定用途适用性和不侵权的担保。
- 使用者自行承担使用本项目产生的一切后果和风险（包括数据丢失、设备异常、账号或服务受限等），作者和贡献者不承担任何责任。
- 使用者应遵守所在地的法律法规，以及本项目涉及的第三方软件、网站、设备和服务的使用条款。
- 本项目与文中提到的任何公司、产品或服务均无关联，也未获得其认可；相关商标归各自所有者所有。
- 下载、复制、运行或修改本项目，即表示你已阅读并同意本声明。

This project is for personal study, research and personal use only. It must not be used commercially or for any unlawful purpose.

- The project is provided "AS IS", without warranty of any kind, express or implied, including but not limited to merchantability, fitness for a particular purpose and non-infringement.
- You use it entirely at your own risk (including data loss, device problems, or restrictions on accounts or services). The authors and contributors accept no liability.
- You must comply with the laws where you live and with the terms of every third-party software, website, device and service this project touches.
- This project is not affiliated with or endorsed by any company, product or service it mentions; all trademarks belong to their owners.
- By downloading, copying, running or modifying this project you confirm that you have read and accept this disclaimer.

完整内容见 / Full text: [DISCLAIMER.md](DISCLAIMER.md)

## 第三方开源声明与致谢 / Third-party notices & acknowledgements

本项目使用 Windows 自带的 PowerShell、.NET 和 Win32 API，感谢 Microsoft 公开的 Win32 文档。/ Built on Windows PowerShell, .NET and the Win32 API that ship with Windows; thanks to Microsoft for the public Win32 documentation.

详细清单、来源和许可证见 / Details, sources and licenses: [THIRD_PARTY.md](THIRD_PARTY.md)

## 许可证 / License

本项目自有代码以 [MIT License](LICENSE) 发布；第三方组件遵循各自的许可证。
The project's own code is released under the [MIT License](LICENSE); third-party components keep their own licenses.
