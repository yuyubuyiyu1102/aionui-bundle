# AionUI + OfficeCLI 联合安装包

NSIS 打包的 Windows 安装器，内含 AionUI + OfficeCLI。
全局行为规则见 `~/.claude/CLAUDE.md`（两阶段模式、中文解释、caveman 风格均适用）。

## 命令

- 装 NSIS: `winget install NSIS.NSIS`
- 下载依赖（AionUI exe + OfficeCLI exe）: `powershell -File scripts/download-assets.ps1`
- 构建: `makensis installer.nsi`
- 产物: `output\AionUi-<version>-bundle-win-x64.exe`
- 静默安装测试: `output\AionUi-<version>-bundle-win-x64.exe /S /D=C:\test\AionUi`
- 卸载: `%LOCALAPPDATA%\AionUi\Uninstall AionUi.exe /S`

## 测试

| 命令 | 范围 | 耗时 |
| ---- | ---- | ---- |
| `powershell -File test/syntax-check.ps1` | L1 编译 + 语法检查 | ~1min |
| `powershell -File test/smoke-test.ps1` | 装→验→卸 快速冒烟 | ~5min |
| `powershell -File test/run-test.ps1` | 完整安装流程 | ~5min |
| `powershell -File test/run-all.ps1` | L1-L5 全量（编译→安装→功能→集成→清理） | ~10-12min |

测试方案详解：[test/TEST-DESIGN.md](test/TEST-DESIGN.md)

## 代码风格

- NSIS 脚本: `!define` 宏放文件顶部，逻辑分组用注释分隔
- PowerShell: `Set-StrictMode -Version Latest`，命名用 `Verb-Noun`

## 约束

- AionUI 和 OfficeCLI 均为 iOfficeAI 出品，Apache-2.0 许可
- 二进制文件不提交 Git（`assets/` 和 `output/` 在 `.gitignore`）
- AionUI 用官方 exe 的 `/S` 静默安装，不自己重新打包
- OfficeCLI 释放到 `%LOCALAPPDATA%\OfficeCli\officecli.exe`（AionCore 发现路径）
- AionUI 自带 auto-update，安装包版本号只做初始种子，不追每次上游发版
- 版本号在 `installer.nsi` 顶部 `!define` 宏里改（`AIONUI_VERSION` / `OFFICECLI_VERSION`）

## 坑

- AionUI 官方 exe ~290MB，OfficeCLI ~32MB，网速敏感
- AionUI `/D` 参数必须是最后一个参数
- makensis 必须用管理员权限跑（注册表操作）
