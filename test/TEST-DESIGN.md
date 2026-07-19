# AionUI + OfficeCLI 联合安装包 -- 完整测试方案

> 版本: 1.0 | 日期: 2026-07-19 | 作者: AI 辅助设计

---

## 目录

1. [测试范围界定](#1-测试范围界定)
2. [测试分层](#2-测试分层)
3. [测试用例](#3-测试用例)
   - [L1: 编译层](#l1-编译层)
   - [L2: 安装层](#l2-安装层)
   - [L3: 功能层](#l3-功能层)
   - [L4: 集成层](#l4-集成层)
   - [L5: 清理层](#l5-清理层)
4. [核心风险点](#4-核心风险点)
5. [测试文件结构](#5-测试文件结构)
6. [运行方式](#6-运行方式)
7. [CI 集成建议](#7-ci-集成建议)

---

## 1. 测试范围界定

### 测什么（我们写的代码）

| 组件 | 归属 | 测试重点 |
|------|------|---------|
| `installer.nsi` | 我们 | NSIS 脚本逻辑：文件释放、路径、快捷方式、卸载流程 |
| 安装流程 | 我们 | `/S /D=` 静默安装整个 bundle 的行为 |
| 卸载流程 | 我们 | `Uninstall-bundle.exe` 清理 OfficeCLI + 快捷方式 + 调 AionUI 卸载器 |
| OfficeCLI 文件释放 | 我们 | 文件到位、可执行、路径正确 |

### 不测什么（别人的代码 / 不划算测的）

| 组件 | 归属 | 原因 |
|------|------|------|
| AionUI 功能（AI 对话、文档生成） | AionUI 团队 | 不属于安装包质量范畴 |
| OfficeCLI 业务逻辑 | OfficeCLI 团队 | 我们只负责释放文件 |
| NSIS GUI 向导（按钮、文本、多语言） | NSIS 框架 | 框架保证，手动测的 ROI 极低 |
| AionUI auto-update | AionUI 团队 | 安装包只做初始种子 |
| NSIS 框架本身的 bug | NSIS 社区 | 不在我们控制范围内 |
| Windows 各版本的兼容性矩阵 | — | 我们只测 Win10+（开发环境同款），不做全矩阵 |

---

## 2. 测试分层

| 层 | 测什么 | 不测什么 | 运行时间 | 失败意味着 |
|----|--------|---------|---------|-----------|
| L1 编译 | NSIS 脚本语法、产物 exe 存在且大小合理 | 安装行为 | ~2min | 脚本写错了，或资产文件缺失/损坏 |
| L2 安装 | 文件到位、路径正确、快捷方式有效、权限正确 | 文件能否运行 | ~5min | 安装逻辑有 bug，用户装完找不到东西 |
| L3 功能 | officecli 能执行、AionUI 能启动/退出 | 业务功能正确性 | ~1min | 释放的文件损坏，或缺失运行时依赖 |
| L4 集成 | AionCore 能否发现 officecli | 实际生成文档 | ~30s | OfficeCLI 路径不匹配 AionCore 的发现约定 |
| L5 清理 | 卸载后无残留（文件、快捷方式、目录） | AionUI 卸载器的质量 | ~2min | 用户卸载不干净，留下垃圾文件 |

**总耗时: ~10-12 分钟**（瓶颈在 L2 安装，AionUI exe 约 290MB 解压）

---

## 3. 测试用例

### L1: 编译层

---

#### TC1.1 -- NSIS 语法编译

| 项 | 内容 |
|----|------|
| **前置条件** | `makensis` 在 PATH 中；`installer.nsi` 存在；`assets/` 下有 AionUI + OfficeCLI exe |
| **操作步骤** | 1. 运行 `makensis /V2 installer.nsi` |
| **预期结果** | 退出码 0；`output/` 下生成 `AionUi-*-bundle-win-x64.exe` |
| **失败意味着** | NSIS 脚本语法错误，或 `File` 指令找不到资产文件 |

```powershell
# 伪代码
$result = Run-Command "makensis" @("/V2", $InstallerNsi)
Assert-Equal 0 $result.ExitCode "makensis exit code"
Assert-PathExists "$OutputDir\*bundle-win-x64.exe"
```

---

#### TC1.2 -- 产物大小合理性

| 项 | 内容 |
|----|------|
| **前置条件** | TC1.1 通过 |
| **操作步骤** | 1. 读取产物 exe 的大小<br>2. 读取 `assets/` 下两个 exe 的大小之和 |
| **预期结果** | 产物大小 >= AionUI exe + OfficeCLI exe 之和（允许 NSIS overhead ~200KB） |
| **失败意味着** | 资产文件未正确嵌入（文件损坏、路径错误导致嵌入了错误文件） |

```powershell
$bundleSize = (Get-Item $BundleExe).Length
$expectedMin = (Get-Item $AionUiExe).Length + (Get-Item $OfficeCliExe).Length
Assert-GreaterOrEqual $bundleSize $expectedMin "bundle size >= assets sum"
```

---

#### TC1.3 -- 资产文件版本一致性

| 项 | 内容 |
|----|------|
| **前置条件** | TC1.1 通过 |
| **操作步骤** | 1. 从 `installer.nsi` 提取 `!define AIONUI_VERSION`<br>2. 从 assets 文件名提取版本号<br>3. 对比两者 |
| **预期结果** | 版本号一致 |
| **失败意味着** | 改了脚本忘记更新资产，或下载脚本拉错了版本 |

```powershell
$scriptVersion = Extract-Define $InstallerNsi "AIONUI_VERSION"
$assetName = Get-ChildItem $AssetsDir "AionUi-*-win-x64.exe" | Select -First 1
$assetVersion = [regex]::Match($assetName.Name, 'AionUi-([\d.]+)-win-x64').Groups[1].Value
Assert-Equal $scriptVersion $assetVersion "version in .nsi matches asset filename"
```

---

### L2: 安装层

> 所有 L2 测试共享同一个安装实例（装一次，跑全部验证），减少重复安装时间。

---

#### TC2.1 -- AionUI.exe 安装到位

| 项 | 内容 |
|----|------|
| **前置条件** | 安装器已构建；测试目录 `$TestDir` 不存在 |
| **操作步骤** | 1. `bundle.exe /S /D=$TestDir`<br>2. 检查 `$TestDir\AionUi.exe` |
| **预期结果** | 文件存在；文件大小 > 1MB（不是空壳） |
| **失败意味着** | AionUI 官方安装器的 `/S /D=` 静默参数不工作，或 AionUI 修改了安装行为 |

```powershell
$path = "$TestDir\AionUi.exe"
Assert-PathExists $path
$size = (Get-Item $path).Length
Assert-Greater $size (1MB) "AionUi.exe > 1MB (got $([math]::Round($size/1MB,1))MB)"
```

---

#### TC2.2 -- OfficeCLI 释放到正确路径

| 项 | 内容 |
|----|------|
| **前置条件** | 安装完成 |
| **操作步骤** | 1. 检查 `%LOCALAPPDATA%\OfficeCli\officecli.exe` |
| **预期结果** | 文件存在；大小 > 1MB |
| **失败意味着** | NSIS `$LOCALAPPDATA` 变量解析错误，或 `File` 指令提取失败 |

```powershell
$expectedPath = "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
Assert-PathExists $expectedPath
$size = (Get-Item $expectedPath).Length
Assert-Greater $size (1MB) "officecli.exe > 1MB"
```

---

#### TC2.3 -- 桌面快捷方式

| 项 | 内容 |
|----|------|
| **前置条件** | 安装完成 |
| **操作步骤** | 1. 检查 `$DESKTOP\AionUi.lnk` 存在<br>2. 解析 .lnk 的 TargetPath<br>3. 验证 TargetPath = `$TestDir\AionUi.exe` |
| **预期结果** | .lnk 存在，且指向正确的 AionUi.exe |
| **失败意味着** | `CreateShortCut` 写入了错误的路径，或 `$DESKTOP` 变量解析异常 |

```powershell
$lnkPath = "$env:USERPROFILE\Desktop\AionUi.lnk"
Assert-PathExists $lnkPath

$shell = New-Object -ComObject WScript.Shell
$target = $shell.CreateShortcut($lnkPath).TargetPath
Assert-Equal $TestDir\AionUi.exe $target "shortcut target matches install path"
```

---

#### TC2.4 -- 开始菜单快捷方式

| 项 | 内容 |
|----|------|
| **前置条件** | 安装完成 |
| **操作步骤** | 1. 检查 `%APPDATA%\Microsoft\Windows\Start Menu\Programs\AionUi\AionUi.lnk` 存在<br>2. 验证 TargetPath 正确<br>3. 检查 Uninstall.lnk 也存在且 TargetPath 正确 |
| **预期结果** | 两个 .lnk 都存在，都指向正确目标 |
| **失败意味着** | 开始菜单路径计算错误，或 `$SMPROGRAMS` 在 `SetShellVarContext current` 下指向了错误位置 |

```powershell
$smDir = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi"
Assert-PathExists "$smDir\AionUi.lnk"
Assert-PathExists "$smDir\Uninstall.lnk"

$target1 = (New-Object -ComObject WScript.Shell).CreateShortcut("$smDir\AionUi.lnk").TargetPath
$target2 = (New-Object -ComObject WScript.Shell).CreateShortcut("$smDir\Uninstall.lnk").TargetPath
Assert-Equal "$TestDir\AionUi.exe" $target1 "start menu shortcut target"
Assert-Equal "$TestDir\Uninstall-bundle.exe" $target2 "uninstall shortcut target"
```

---

#### TC2.5 -- Uninstall-bundle.exe 生成

| 项 | 内容 |
|----|------|
| **前置条件** | 安装完成 |
| **操作步骤** | 1. 检查 `$TestDir\Uninstall-bundle.exe` 存在<br>2. 验证文件大小 > 50KB（NSIS uninstaller 最小大小） |
| **预期结果** | uninstaller exe 存在且大小合理 |
| **失败意味着** | `WriteUninstaller` 指令失败，用户无法卸载 |

```powershell
$uninst = "$TestDir\Uninstall-bundle.exe"
Assert-PathExists $uninst
Assert-Greater (Get-Item $uninst).Length (50KB) "uninstaller size > 50KB"
```

---

#### TC2.6 -- 路径含空格

| 项 | 内容 |
|----|------|
| **前置条件** | 安装器已构建 |
| **操作步骤** | 1. 安装到 `C:\test\AionUI Bundle Test`（含空格）<br>2. 验证所有文件 + 快捷方式正常 |
| **预期结果** | 一切正常，和 TC2.1-TC2.5 相同 |
| **失败意味着** | NSIS 路径引用缺少引号，导致安装到错误位置或快捷方式损坏 |

```powershell
$spacePath = "C:\test\AionUI Bundle Test"
Install-Bundle -Dest $spacePath
# 跑 TC2.1-TC2.5 的全部断言，把 $TestDir 替换为 $spacePath
```

---

#### TC2.7 -- 重复安装保护

| 项 | 内容 |
|----|------|
| **前置条件** | 安装已完成一次（TC2.1 通过） |
| **操作步骤** | 1. 再次运行安装器 `bundle.exe /S /D=$TestDir` |
| **预期结果** | 安装器退出码非 0（被 `${If} ${FileExists}` 拦截）；原有文件未被覆盖 |
| **失败意味着** | 重复安装保护失效，可能覆盖用户数据或导致 AionUI 状态损坏 |

```powershell
# 记录安装前 AionUi.exe 的 LastWriteTime
$before = (Get-Item "$TestDir\AionUi.exe").LastWriteTime
$result = Run-Command $BundleExe @("/S", "/D=$TestDir")
Assert-NotEqual 0 $result.ExitCode "installer refuses re-install"
$after = (Get-Item "$TestDir\AionUi.exe").LastWriteTime
Assert-Equal $before $after "files not overwritten"
```

---

#### TC2.8 -- 非默认盘符安装

| 项 | 内容 |
|----|------|
| **前置条件** | 安装器已构建；存在 D: 盘或可用其他盘符 |
| **操作步骤** | 1. 安装到 `D:\test\AionUi-Bundle`（不同盘符）<br>2. 验证所有文件 + 快捷方式正常 |
| **预期结果** | 一切正常 |
| **失败意味着** | NSIS 变量在跨盘符场景下解析有误（较少见但值得测） |

> 若测试机无 D: 盘，跳过此用例。

---

### L3: 功能层

---

#### TC3.1 -- officecli.exe 可执行

| 项 | 内容 |
|----|------|
| **前置条件** | L2 安装测试通过 |
| **操作步骤** | 1. 运行 `officecli.exe --version`<br>2. 检查退出码 0 + stdout 有输出版本号 |
| **预期结果** | 程序启动正常，输出版本号，退出码 0 |
| **失败意味着** | 释放的二进制损坏（下载中断）、缺少运行时依赖（VC++ Redist）、或杀毒软件拦截 |

```powershell
$result = Run-Command "$env:LOCALAPPDATA\OfficeCli\officecli.exe" @("--version")
Assert-Equal 0 $result.ExitCode "officecli exit code"
Assert-Match $result.StdOut "^v?\d+\.\d+\.\d+" "officecli outputs version"
```

---

#### TC3.2 -- officecli.exe --help 输出合理

| 项 | 内容 |
|----|------|
| **前置条件** | TC3.1 通过 |
| **操作步骤** | 1. 运行 `officecli.exe --help`<br>2. 检查 stdout 包含预期关键词（help、command、usage 之一） |
| **预期结果** | 输出帮助文本 |
| **失败意味着** | 可能不是正确的 officecli 二进制（被替换成了别的东西） |

---

#### TC3.3 -- AionUI.exe 可启动

| 项 | 内容 |
|----|------|
| **前置条件** | L2 安装测试通过 |
| **操作步骤** | 1. `Start-Process $TestDir\AionUi.exe`<br>2. 等 5 秒<br>3. 检查进程 `AionUi` 存在<br>4. `Stop-Process` 杀掉它 |
| **预期结果** | 进程能启动，不立即崩溃 |
| **失败意味着** | AionUI 安装不完整（依赖文件缺失），或和当前 Windows 版本不兼容 |

```powershell
$proc = Start-Process "$TestDir\AionUi.exe" -PassThru
Start-Sleep -Seconds 5
Assert-NotExited $proc "AionUI process alive after 5s"
$proc.Kill()
```

---

#### TC3.4 -- AionUI 可正常退出

| 项 | 内容 |
|----|------|
| **前置条件** | AionUI 进程正在运行 |
| **操作步骤** | 1. 发送关闭信号 `$proc.CloseMainWindow()`<br>2. 等 10 秒<br>3. 检查进程已退出 |
| **预期结果** | AionUI 正常退出，无残留进程 |
| **失败意味着** | AionUI 可能弹出了保存对话框或其他阻塞 UI——这主要是 AionUI 的问题，但如果 100% 复现，说明安装状态异常 |

---

### L4: 集成层

---

#### TC4.1 -- AionCore 发现 officecli 路径

| 项 | 内容 |
|----|------|
| **前置条件** | L2 + L3 通过；了解 AionCore 的发现机制 |
| **操作步骤** | 1. 启动 AionUI<br>2. 观察 AionUI 日志（`$TestDir\logs\` 或 stdout），搜索 `officecli` 相关日志<br>3. 或：查看 AionUI 设置界面中 "OfficeCLI 路径" 是否自动填充为 `%LOCALAPPDATA%\OfficeCli\officecli.exe` |
| **预期结果** | AionUI 能自动发现 officecli.exe，路径正确 |
| **失败意味着** | **高风险** -- AionCore 的 officecli 发现路径与我们释放的路径不一致，用户需要手动配置 |

```powershell
# 方案 A: 抓日志
$logDir = "$TestDir\logs"
$logFiles = Get-ChildItem $logDir -Filter "*.log" | Sort LastWriteTime -Descending
$latest = Get-Content $logFiles[0].FullName -Tail 100
Assert-Contains "officecli" $latest "log mentions officecli discovery"

# 方案 B: 检查 AionUI 配置文件（如果 AionUI 持久化配置到文件）
$configPath = "$env:APPDATA\AionUi\config.json"  # 假设路径
if (Test-Path $configPath) {
    $config = Get-Content $configPath | ConvertFrom-Json
    Assert-Equal "$env:LOCALAPPDATA\OfficeCli\officecli.exe" $config.officecliPath
}
```

> **注**: 此用例的具体实现取决于 AionCore 的实际发现机制。需要在实施前确认 AionCore 如何检测 officecli（环境变量？固定路径？配置文件？）。

---

#### TC4.2 -- OfficeCLI 目录权限

| 项 | 内容 |
|----|------|
| **前置条件** | 安装完成 |
| **操作步骤** | 1. 以普通用户权限检查 `%LOCALAPPDATA%\OfficeCli\officecli.exe`<br>2. 验证当前用户可以读取 + 执行 |
| **预期结果** | 文件对当前用户可读可执行 |
| **失败意味着** | `CreateDirectory` / `File` 指令以错误权限创建了文件，导致 AionCore 无法调起 officecli |

```powershell
$acl = Get-Acl "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
$user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$rights = $acl.Access | Where-Object { $_.IdentityReference -eq $user }
Assert-NotNull $rights "current user has ACL entry on officecli.exe"
```

---

### L5: 清理层

---

#### TC5.1 -- 卸载 AionUI 文件

| 项 | 内容 |
|----|------|
| **前置条件** | L2 安装测试通过 |
| **操作步骤** | 1. 运行 `$TestDir\Uninstall-bundle.exe /S _?=$TestDir`<br>2. 检查 `$TestDir\AionUi.exe` 不存在 |
| **预期结果** | AionUI 被 AionUI 官方卸载器清除 |
| **失败意味着** | AionUI 官方卸载器失败（静默参数不对、卸载器名称变了、AionUI 正在运行） |

```powershell
Run-Command "$TestDir\Uninstall-bundle.exe" @("/S", "_?=$TestDir")
Assert-PathNotExists "$TestDir\AionUi.exe"
```

> **关于 `_?=` 参数**: 加上 `_?=$TestDir` 让 NSIS uninstaller 在原位执行（不自复制到 `$TEMP`），确保 `$INSTDIR` 变量正确。
> 注意：NSIS 脚本中 AionUI 自身的卸载器调用**不用** `_?=`（见 `installer.nsi` 第 120 行注释），那是另一个调用。

---

#### TC5.2 -- 卸载 OfficeCLI

| 项 | 内容 |
|----|------|
| **前置条件** | 卸载已执行 |
| **操作步骤** | 1. 检查 `%LOCALAPPDATA%\OfficeCli\officecli.exe` 不存在<br>2. 检查 `%LOCALAPPDATA%\OfficeCli\` 目录不存在（或为空） |
| **预期结果** | officecli.exe 被删除，OfficeCli 目录已清理 |
| **失败意味着** | Delete/RMDir 失败 —— 文件被占用（officecli 进程未退出）、权限不足 |

```powershell
Assert-PathNotExists "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
# RMDir 在目录非空时会失败（NSIS 行为），检查目录不存在即表示清理成功
Assert-PathNotExists "$env:LOCALAPPDATA\OfficeCli"
```

---

#### TC5.3 -- 卸载快捷方式

| 项 | 内容 |
|----|------|
| **前置条件** | 卸载已执行 |
| **操作步骤** | 1. 检查桌面 `AionUi.lnk` 不存在<br>2. 检查开始菜单 `AionUi\` 目录不存在 |
| **预期结果** | 所有快捷方式已删除 |
| **失败意味着** | 快捷方式删除指令未生效 —— 路径变量解析错误 |

```powershell
Assert-PathNotExists "$env:USERPROFILE\Desktop\AionUi.lnk"
Assert-PathNotExists "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi"
```

---

#### TC5.4 -- 无残留文件

| 项 | 内容 |
|----|------|
| **前置条件** | 卸载已执行 |
| **操作步骤** | 1. 检查 `$TestDir` 为空（或目录本身不存在）<br>2. 检查 `$TEMP` 下没有明显的 NSIS 残留（`ns*.tmp` 目录） |
| **预期结果** | 测试目录已清空或被删除 |
| **失败意味着** | AionUI 卸载器留下了用户数据（配置文件、日志等），或 bundle uninstaller 自身的 `_?=` 模式留下了临时文件 |

```powershell
if (Test-Path $TestDir) {
    $leftovers = Get-ChildItem $TestDir -Recurse -ErrorAction SilentlyContinue
    Assert-Empty $leftovers "install dir empty after uninstall"
}
# 检查 TEMP 下的 NSIS 残留
$nsisTemp = Get-ChildItem $env:TEMP -Filter "ns*" -Directory -ErrorAction SilentlyContinue
# 此处不硬断言，因为可能有其他 NSIS 安装器的残留；记录警告即可
```

---

#### TC5.5 -- 卸载后 OfficeCLI 目录不存在

| 项 | 内容 |
|----|------|
| **前置条件** | 卸载已执行 |
| **操作步骤** | 1. 确认 `%LOCALAPPDATA%\OfficeCli\` 整个目录不存在 |
| **预期结果** | 目录不存在（RMDir 在目录为空时应成功删除） |
| **失败意味着** | 目录中有我们不知道的其他文件（如 officecli 的配置文件、日志），RMDir 拒绝删除非空目录 —— 需要调整卸载逻辑（`RMDir /r`） |

---

#### TC5.6 -- 连续安装卸载 3 次

| 项 | 内容 |
|----|------|
| **前置条件** | 安装器已构建；测试目录可反复清理 |
| **操作步骤** | 1. 装 → 验 → 卸 → 验（第 1 轮）<br>2. 装 → 验 → 卸 → 验（第 2 轮）<br>3. 装 → 验 → 卸 → 验（第 3 轮） |
| **预期结果** | 三轮全部通过 |
| **失败意味着** | 状态残留 — 第一次卸载没清干净，阻碍第二次安装（如重复安装保护误触发、目录权限残留） |

---

## 4. 核心风险点

### 风险矩阵

| # | 风险 | 假设 | 假设不成立的后果 | 严重度 | 检测方式 |
|---|------|------|-----------------|--------|---------|
| R1 | **AionUI 静默安装参数变更** | AionUI 官方 exe 永远支持 `/S /D=` 这两个参数 | 安装静默失败，用户看到进度条后什么都没装上。NSIS 安装器可能报 exit code 0（如果 AionUI 安装器不传退出码）但 `$TestDir\AionUi.exe` 不存在 | 高 | TC2.1 |
| R2 | **AionUI 卸载器名称变更** | `Uninstall AionUi.exe` 这个文件名永远不变 | 卸载时 AionUI 不会被清理，用户磁盘留下 ~300MB 垃圾，手动卸载困难 | 高 | TC5.1 |
| R3 | **OfficeCLI 发现路径约定** | AionCore 硬编码查找 `%LOCALAPPDATA%\OfficeCli\officecli.exe` | AionUI 安装后找不到 OfficeCLI，用户需手动配置路径，体验断裂 | 高 | TC4.1 |
| R4 | **$LOCALAPPDATA 变量** | NSIS `$LOCALAPPDATA` 在所有 Windows 10/11 上都正确解析到用户 AppData\Local | OfficeCLI 装到错误位置，AionCore 找不到 | 中 | TC2.2 |
| R5 | **卸载时 AionUI 仍在运行** | 卸载器不需要处理 AionUI 进程仍在运行的场景 | 卸载器调用 AionUI uninstaller 失败（exe 被占用），用户得到一个"半卸载"状态：OfficeCLI 和快捷方式已删，AionUI 还在 | 中 | 未覆盖 |
| R6 | **符号链接 / 非标准用户目录** | 用户桌面不在 `$DESKTOP` 或开始菜单不在 `$SMPROGRAMS` | 快捷方式创建到错误位置或创建失败 | 低 | TC2.3, TC2.4 |
| R7 | **officecli 运行时依赖** | 所有 Windows 10/11 都有 officecli 需要的 VC++ Redist / .NET 运行时 | officecli.exe 双击无反应或闪退 | 中 | TC3.1 |
| R8 | **AionUI 卸载器在 /S 下仍弹 UI** | AionUI 的 `/S` 参数能完全静默卸载 | 卸载过程弹窗，阻塞自动化/静默卸载场景 | 低 | TC5.1（超时检测） |
| R9 | **杀毒软件误报** | officecli.exe 或 AionUI 的 NSIS 包裹不会触发 Windows Defender | 安装中断、文件被隔离 | 低 | TC2.2, TC3.1（文件存在但大小为 0 或无法执行） |
| R10 | **安装路径过长 (>260 字符)** | 用户不会把 AionUI 装到超长路径 | NSIS 路径 API 截断或失败，安装不完整 | 低 | 未覆盖（可作为边界测试补充） |

### 最危险的三个假设

1. **R1 + R2 组合**: 如果我们依赖的 AionUI 安装/卸载参数在未来版本中变化，整个安装包静默失效。我们无法控制 AionUI 团队的决定。**缓解**: 每次 AionUI 发新版本时至少跑一次 L2+L5。

2. **R3**: OfficeCLI 的发现路径是 AionCore 和我们的"暗合同"——双方没有正式 API 约定，只有一条路径字符串。如果任一方改了，集成静默断裂。**缓解**: 联系 AionCore 团队确认路径约定是否稳定，并在 TC4.1 中写清楚检测逻辑。

3. **R5**: 卸载时 AionUI 正在运行是真实场景——用户大概率就是在用 AionUI 时想起来要卸载。当前脚本没处理这个场景，卸载会半途而废。**缓解**: 在卸载前加进程检测 + 提示关闭。

---

## 5. 测试文件结构

```
test/
├── TEST-DESIGN.md                 # 本文档
│
├── helpers/
│   └── TestHelpers.psm1           # 共享模块: Assert-*, Run-Command, Install-Bundle, Uninstall-Bundle
│
├── layer1-build/
│   └── build.test.ps1             # TC1.1 ~ TC1.3
│
├── layer2-install/
│   ├── install-files.test.ps1     # TC2.1 ~ TC2.2 (AionUI + OfficeCLI 文件到位)
│   ├── install-shortcuts.test.ps1 # TC2.3 ~ TC2.5 (快捷方式 + uninstaller)
│   └── install-edgecases.test.ps1 # TC2.6 ~ TC2.8 (空格路径、重复安装、非 C 盘)
│
├── layer3-functional/
│   ├── officecli.test.ps1         # TC3.1 ~ TC3.2
│   └── aionui-launch.test.ps1    # TC3.3 ~ TC3.4
│
├── layer4-integration/
│   └── discovery.test.ps1         # TC4.1 ~ TC4.2
│
├── layer5-cleanup/
│   └── uninstall.test.ps1         # TC5.1 ~ TC5.6
│
├── run-all.ps1                    # 编排器: 依次跑 5 层，汇总报告
│
├── run-test.ps1                   # [已有] 保留为快速冒烟（兼容）
├── smoke-test.ps1                 # [已有] 保留为完整流程测试（兼容）
└── syntax-check.ps1               # [已有] 保留为编译检查（兼容）
```

### 设计原则

- **一层一个安装实例**: L2 安装一次，跑完该层全部用例后再卸载。不每个用例都重装（省 10 分钟）。
- **Helpers 模块**: 抽取公共逻辑（断言、安装/卸载流程）到 `.psm1`，避免每个脚本复制粘贴。
- **向后兼容**: 保留已有三个脚本不动，新测试在子目录下独立运行。
- **run-all.ps1 顺序**: L1 编译 -> L2 安装 -> L3 功能 -> L4 集成 -> L5 清理。前一层失败则后续跳过。

---

## 6. 运行方式

### 本地全量测试

```powershell
# 1. 确认环境
winget install NSIS.NSIS         # 如果没有 makensis

# 2. 下载资产
powershell -File scripts/download-assets.ps1

# 3. 跑全量测试（约 10-12 分钟）
powershell -File test/run-all.ps1
```

### 单层测试

```powershell
powershell -File test/layer1-build/build.test.ps1
powershell -File test/layer2-install/install-files.test.ps1 -TestDir "C:\test\AionUi-Bundle"
```

### 快速冒烟（已有，保留兼容）

```powershell
powershell -File test/smoke-test.ps1      # 装+验+卸 一条龙，~5min
powershell -File test/syntax-check.ps1    # 只编译，~1min
```

---

## 7. CI 集成建议

### GitHub Actions / 本地 CI

由于安装测试需要 Windows 桌面环境（NSIS + 实际文件系统），不适合在 Linux runner 上跑。建议：

| 触发条件 | 跑什么 | 理由 |
|---------|--------|------|
| 每次 push | L1（编译） | 2 分钟，验证脚本不写错 |
| PR / 发版前 | L1 + L2 + L5（编译 + 安装 + 卸载） | 10 分钟，验证核心流程 |
| AionUI 新版本发布 | 全部 L1-L5 | 验证上游兼容性 |
| 每周定时 | L1-L5 | 发现 bit-rot（环境变化导致的神秘失败） |

### 跳过 CI 的场景

- PR 只改文档（`.md`）—— 不需要跑安装测试
- PR 只改 `download-assets.ps1` —— 跑 L1 即可，不需要跑 L2-L5

---

## 附录: 已知测试缺陷（待修）

| # | 文件 | 问题 | 严重度 |
|---|------|------|--------|
| 1 | `smoke-test.ps1` | 卸载时传 `_?=$TestPath` 但 `run-test.ps1` 只传 `/S`，两个脚本对卸载器调用方式不一致，测的是不同行为 | 中 |
| 2 | `run-test.ps1` | 无结构化断言——全散装 `Check` 调用，无 `exit 1` 逻辑保障（FAIL 计数后仍 exit 0） | 中 |
| 3 | `smoke-test.ps1` | `$StartMenuShortcut` 先猜 `ProgramData` 再 `APPDATA`，逻辑脆弱——NSIS `$SMPROGRAMS` 在 `SetShellVarContext current` 下始终走 `$APPDATA`，`ProgramData` 路径永远不会被用到 | 低 |
