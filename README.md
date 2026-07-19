# AionUI + OfficeCLI 联合安装包

Windows NSIS 安装器 — 一键安装 AionUI + OfficeCLI，免联网下载 OfficeCLI。

## 安装

从 [Releases](https://github.com/yuyubuyiyu1102/aionui-bundle/releases) 下载 `AionUi-*-bundle-win-x64.exe`，双击运行。

### 静默安装

```powershell
AionUi-2.1.37-bundle-win-x64.exe /S /D=C:\MyPath\AionUi
```

> **重要**: `/S` 和 `/D=` 必须在同一个参数字符串，不能用数组分开传。

## 包含内容

| 组件 | 版本 | 来源 |
|------|------|------|
| AionUI | v2.1.37 | [iOfficeAI/AionUi](https://github.com/iOfficeAI/AionUi) |
| OfficeCLI | v1.0.139 | [iOfficeAI/OfficeCLI](https://github.com/iOfficeAI/OfficeCLI) |

OfficeCLI 释放到 `%LOCALAPPDATA%\OfficeCli\officecli.exe` — AionCore 自动发现此路径。

## 开发和构建

```powershell
# 安装 NSIS
winget install NSIS.NSIS

# 下载依赖
powershell -File scripts/download-assets.ps1

# 构建
makensis installer.nsi
# → output\AionUi-2.1.37-bundle-win-x64.exe
```

## 测试

```powershell
# OfficeCLI 功能测试
powershell -File test/test-officecli.ps1

# 安装后文件验证
powershell -File test/test-shortcuts.ps1 -testDir C:\test\AionUi-Bundle

# 全量集成（安装→验证→卸载）
powershell -File test/test-integration.ps1
```

详见 [test/TEST-DESIGN.md](test/TEST-DESIGN.md)

## 许可

AionUI 和 OfficeCLI 均为 [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) 许可。本安装包为社区制作。
