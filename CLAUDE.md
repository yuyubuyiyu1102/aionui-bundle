# AionUI + OfficeCLI 联合安装包

NSIS 打包的 Windows 安装器，内含 AionUI + OfficeCLI。
全局行为规则见 `~/.claude/CLAUDE.md`（两阶段模式、中文解释、caveman 风格均适用）。

## 命令

- 装 NSIS: `winget install NSIS.NSIS`
- 下载依赖: `powershell -File scripts/download-assets.ps1`
- 构建: `makensis installer.nsi`
- 产物: `output\AionUi-<version>-bundle-win-x64.exe`
- 静默安装测试: `output\AionUi-<version>-bundle-win-x64.exe /S /D=C:\test\AionUi`
- 卸载: `%LOCALAPPDATA%\AionUi\Uninstall AionUi.exe /S`

## 测试

| 命令 | 范围 | 耗时 |
|------|------|------|
| `powershell -File test/test-officecli.ps1` | OfficeCLI 功能（version/help/subcommand） | ~30s |
| `powershell -File test/test-shortcuts.ps1` | 安装后 .lnk + 文件结构验证 | ~30s |
| `powershell -File test/test-integration.ps1` | L1-L5 全量（编译→安装→验证→卸载） | ~90s |
| `powershell -File test/syntax-check.ps1` | NSIS 编译语法 | ~1min |

测试方案详解：[test/TEST-DESIGN.md](test/TEST-DESIGN.md)

## CI

GitHub Actions: `.github/workflows/test.yml`
- **每次 push/PR**: L1 语法 + L2 officecli 功能 (~40s)
- **push master / 手动**: L3-L5 全量集成 (~3.5min)
- AionUI 安装包用 `actions/cache` 缓存 (290MB)

## 代码风格

- NSIS: `!define` 宏放文件顶部，逻辑分组用注释分隔
- PowerShell: `Set-StrictMode -Version Latest`，命名 `Verb-Noun`，用户字符串英文（CI 兼容）

## 约束

- AionUI 和 OfficeCLI 均为 iOfficeAI 出品，Apache-2.0 许可
- 二进制文件不提交 Git（`assets/` 和 `output/` 在 `.gitignore`）
- AionUI 用官方 exe 的 `/S` 静默安装，不自己重新打包
- OfficeCLI 释放到 `%LOCALAPPDATA%\OfficeCli\officecli.exe`（AionCore 发现路径）
- AionUI 自带 auto-update，安装包版本号只做初始种子
- 版本号在 `installer.nsi` 顶部 `!define` 宏里改

## 卸载机制

安装: bundle → AionUI 官装 `/S /D=$INSTDIR` + OfficeCLI → `$LOCALAPPDATA\OfficeCli`
卸载: 先删 OfficeCLI + 快捷方式 → 再调 AionUI 官卸 `/S`（不用 `_?=`，避免自删崩溃）
官卸从 `%TEMP%` 异步执行，测试轮询等待 120s 确认文件消失。

## 坑

- AionUI `/S` 和 `/D=` 必须在同一个参数字符串（`/S /D=path`，不能分两个参数）
- PowerShell Start-Process `-ArgumentList` 数组会拆开参数 → NSIS 收不到 `/D=`
  **正确**: `-ArgumentList "/S /D=C:\test\path"` (单字符串)
  **错误**: `-ArgumentList "/S", "/D=C:\test\path"` (数组)
- `output/` 和 `assets/` 被 gitignore → CI 需 `mkdir -Force` 后编译
- 测试脚本的中文 Write-Host 在 GitHub Actions PS7 上乱码 → 统一英文
