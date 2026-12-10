# 修复开机图标排版 / Desktop Icon Layout Fix

> 主要针对 Windows 10 笔记本外接屏幕的情况：开机或登录后桌面图标间距被改乱（行数变少、列变多、间距变大）时自动改回；主显示器分辨率被降到 1280×720 以下时也会恢复。
>
> Mainly for Windows 10 laptops with an external monitor: automatically restores the desktop icon grid when it comes up with wrong spacing after boot/logon, and restores a primary resolution that dropped below 1280×720.

> [!WARNING]
> 仅限个人学习、研究和个人使用。使用前请阅读 [免责声明](DISCLAIMER.md)。
> For personal study, research and personal use only. Please read the [Disclaimer](DISCLAIMER.md) first.

## 功能 / Features

- 登录后约 3 分钟内监视桌面图标网格，发现间距或图标大小不对时直接在当前桌面改回，不重启资源管理器；只有多次失败才重启 Explorer / watches the icon grid after logon and fixes it in place
- 按显示器 DPI 换算参考排列，换分辨率或缩放后仍可比较 / DPI-aware comparison
- 主显示器分辨率低于 1280×720 时恢复（仅当前会话）/ restores a too-low primary resolution (session only)
- 日志写在程序目录的 `DisplayGuard.log`，自动截断 / log in the program folder, trimmed automatically

## 运行环境 / Requirements

- Windows 10（主要用于笔记本外接屏幕），系统自带 Windows PowerShell 5.1；不需要管理员 / Windows 10 (mainly laptops with an external monitor), built-in Windows PowerShell 5.1, no admin

## 安装 / Installation

1. 下载 Release 里的压缩包并解压（或克隆本仓库）到一个固定文件夹，之后不要移动；移动后重新运行安装。/ Extract the Release zip (or clone this repo) into a fixed folder; re-run the installer if you move it.
2. 在桌面图标排列**正常**时，双击 `Install First.bat`：弹出对话框确认后，保存当前排列为参考 `good-layout.json`，并为当前用户注册登录任务 `DisplayGuard-LogonFix`。/ While the desktop looks right, run `Install First.bat`; confirm the dialog to save the reference layout and register the logon task.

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

- 安装后自动在每次登录时运行，无需操作。/ Runs automatically at every logon.
- 立即手动修复一次 / Fix now：双击 `修复开机图标排版.bat`
- 只检测不修复 / Check only：`powershell -NoProfile -ExecutionPolicy Bypass -File .\DisplayGuard.ps1 -Test`
- 重新保存参考排列 / Re-save the reference：`powershell -NoProfile -ExecutionPolicy Bypass -File .\Save-DesktopLayout.ps1`
- 卸载 / Uninstall：双击 `Uninstall.bat`（删除登录任务）

## 目录结构 / Project structure

```text
.
├── Install First.bat          一键安装（保存排列 + 注册登录任务）/ installer
├── 修复开机图标排版.bat         立即运行一次 / run once now
├── Uninstall.bat              删除登录任务 / remove the logon task
├── DisplayGuard.ps1 / .vbs    主程序 / main script and silent wrapper
├── DG.cs  DesktopLayout.cs    Win32 互操作 / Win32 interop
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
