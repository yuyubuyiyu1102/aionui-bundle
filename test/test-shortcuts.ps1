# test-shortcuts.ps1
# AionUI + OfficeCLI 快捷方式和文件结构专项验证
# 安装完成后运行，验证快捷方式有效性和文件完整性
#
# 用法:
#   .\test-shortcuts.ps1
#   .\test-shortcuts.ps1 -testDir "D:\MyPath\AionUi"
#
# 参数:
#   -testDir     AionUI 安装目录 (默认: C:\test\AionUi-Bundle-Test)

param(
    [string]$testDir = 'C:\test\AionUi-Bundle-Test'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── State ────────────────────────────────────────────────────

$PassCount = 0
$FailCount = 0
$WarnCount = 0
$Tests = [System.Collections.ArrayList]::new()

# ── Helpers ──────────────────────────────────────────────────

function Write-Step {
    param([string]$Title)
    Write-Host "`n$('=' * 60)" -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host "$('=' * 60)" -ForegroundColor Cyan
}

function Write-Pass {
    param([string]$Msg)
    Write-Host "  [PASS] $Msg" -ForegroundColor Green
    $script:PassCount++
    $null = $script:Tests.Add(@{ Name = $Msg; Result = 'PASS' })
}

function Write-Fail {
    param([string]$Msg)
    Write-Host "  [FAIL] $Msg" -ForegroundColor Red
    $script:FailCount++
    $null = $script:Tests.Add(@{ Name = $Msg; Result = 'FAIL' })
}

function Write-Warn {
    param([string]$Msg)
    Write-Host "  [WARN] $Msg" -ForegroundColor Yellow
    $script:WarnCount++
    $null = $script:Tests.Add(@{ Name = $Msg; Result = 'WARN' })
}

# ── COM shortcut parser ──────────────────────────────────────

<#
.SYNOPSIS
用 WScript.Shell COM 对象解析 .lnk 文件，返回 TargetPath / Arguments / WorkingDirectory 等属性。
#>
function Get-ShortcutInfo {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        return $null
    }
    try {
        $wsh = New-Object -ComObject WScript.Shell
        $lnk = $wsh.CreateShortcut($Path)
        $result = @{
            TargetPath       = $lnk.TargetPath
            Arguments        = $lnk.Arguments
            WorkingDirectory = $lnk.WorkingDirectory
            WindowStyle      = $lnk.WindowStyle
            IconLocation     = $lnk.IconLocation
        }
        [System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($lnk) | Out-Null
        [System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($wsh) | Out-Null
        return $result
    } catch {
        Write-Host "  WARNING: COM 解析失败: $Path — $_" -ForegroundColor Yellow
        return $null
    }
}

# ── Path constants ───────────────────────────────────────────

$DesktopPath    = [Environment]::GetFolderPath('Desktop')
$DesktopLnk     = Join-Path $DesktopPath 'AionUi.lnk'
$StartMenuDir   = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi"
$StartMenuLnk   = Join-Path $StartMenuDir 'AionUi.lnk'
$UninstallLnk   = Join-Path $StartMenuDir 'Uninstall.lnk'
$OfficeCliExe   = "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
$AionUiExe      = Join-Path $testDir 'AionUi.exe'
$AionUninstaller = Join-Path $testDir 'Uninstall AionUi.exe'
$BundleUninstaller = Join-Path $testDir 'Uninstall-bundle.exe'

# ════════════════════════════════════════════════════════════════
# 1. 桌面快捷方式检查
# ════════════════════════════════════════════════════════════════

Write-Step '1. 桌面快捷方式 (Desktop Shortcut)'

$desktopInfo = Get-ShortcutInfo $DesktopLnk

if (-not $desktopInfo) {
    Write-Fail "桌面快捷方式不存在或无法解析: $DesktopLnk"
} else {
    # 1a. TargetPath 指向 AionUi.exe
    $targetNormalized = if ($desktopInfo.TargetPath) { [System.IO.Path]::GetFullPath($desktopInfo.TargetPath) } else { '' }
    $expectedNormalized = [System.IO.Path]::GetFullPath($AionUiExe)

    if ($targetNormalized -eq $expectedNormalized) {
        Write-Pass '桌面 .lnk TargetPath 指向正确: AionUi.exe'
    } else {
        Write-Fail "桌面 .lnk TargetPath 不匹配:`n        期望: $expectedNormalized`n        实际: $targetNormalized"
    }

    # 1b. TargetPath 指向的文件实际存在
    if ($desktopInfo.TargetPath -and (Test-Path $desktopInfo.TargetPath)) {
        Write-Pass '桌面 .lnk 指向的文件实际存在'
    } else {
        Write-Fail '桌面 .lnk 指向的文件不存在'
    }

    # 1c. WorkingDirectory 合理 (存在 或 与安装目录一致)
    $wd = $desktopInfo.WorkingDirectory
    if ($wd) {
        $wdNormalized = [System.IO.Path]::GetFullPath($wd)
        if ($wdNormalized -eq $expectedNormalized) {
            Write-Pass '桌面 .lnk WorkingDirectory 指向安装目录'
        } elseif (Test-Path $wdNormalized) {
            Write-Pass '桌面 .lnk WorkingDirectory 指向有效目录'
        } else {
            Write-Warn "桌面 .lnk WorkingDirectory 可能无效: $wd"
        }
    } else {
        Write-Warn '桌面 .lnk WorkingDirectory 为空 (通常无害，Windows 会用 exe 所在目录)'
    }
}

# ════════════════════════════════════════════════════════════════
# 2. 开始菜单快捷方式检查
# ════════════════════════════════════════════════════════════════

Write-Step '2. 开始菜单快捷方式 (Start Menu Shortcuts)'

# 2a. 开始菜单目录存在
if (Test-Path $StartMenuDir) {
    Write-Pass '开始菜单目录存在'
} else {
    Write-Fail "开始菜单目录不存在: $StartMenuDir"
}

# 2b. AionUi.lnk 解析
$startInfo = Get-ShortcutInfo $StartMenuLnk
if (-not $startInfo) {
    Write-Fail "开始菜单 AionUi.lnk 不存在或无法解析: $StartMenuLnk"
} else {
    $startTargetNormalized = if ($startInfo.TargetPath) { [System.IO.Path]::GetFullPath($startInfo.TargetPath) } else { '' }

    if ($startTargetNormalized -eq $expectedNormalized) {
        Write-Pass '开始菜单 .lnk TargetPath 指向正确: AionUi.exe'
    } else {
        Write-Fail "开始菜单 .lnk TargetPath 不匹配:`n        期望: $expectedNormalized`n        实际: $startTargetNormalized"
    }

    if ($startInfo.TargetPath -and (Test-Path $startInfo.TargetPath)) {
        Write-Pass '开始菜单 .lnk 指向的文件实际存在'
    } else {
        Write-Fail '开始菜单 .lnk 指向的文件不存在'
    }
}

# 2c. 卸载快捷方式
$uninstInfo = Get-ShortcutInfo $UninstallLnk
if (-not $uninstInfo) {
    Write-Fail "开始菜单 Uninstall.lnk 不存在或无法解析: $UninstallLnk"
} else {
    # 验证指向 Uninstall-bundle.exe
    $uninstTargetNormalized = if ($uninstInfo.TargetPath) { [System.IO.Path]::GetFullPath($uninstInfo.TargetPath) } else { '' }
    $bundleUninstNormalized = [System.IO.Path]::GetFullPath($BundleUninstaller)

    if ($uninstTargetNormalized -eq $bundleUninstNormalized) {
        Write-Pass 'Uninstall.lnk TargetPath 指向 Uninstall-bundle.exe'
    } else {
        Write-Fail "Uninstall.lnk TargetPath 不匹配:`n        期望: $bundleUninstNormalized`n        实际: $uninstTargetNormalized"
    }

    # 验证 Uninstall-bundle.exe 存在且 > 50KB
    if (Test-Path $BundleUninstaller) {
        $size = (Get-Item $BundleUninstaller).Length
        if ($size -gt 50KB) {
            Write-Pass "Uninstall-bundle.exe 存在，大小: $([math]::Round($size/1KB, 1)) KB"
        } else {
            Write-Fail "Uninstall-bundle.exe 大小异常: $([math]::Round($size/1KB, 1)) KB (期望 > 50 KB)"
        }
    } else {
        Write-Fail "Uninstall-bundle.exe 不存在: $BundleUninstaller"
    }
}

# ════════════════════════════════════════════════════════════════
# 3. OfficeCLI 文件完整性
# ════════════════════════════════════════════════════════════════

Write-Step '3. OfficeCLI 文件完整性'

$ExpectedOfficeCliSize = 33259432  # 官方 officecli-win-x64.exe 的精确大小
$OfficeCliTolerance   = 0.05       # ±5%

if (Test-Path $OfficeCliExe) {
    $actualSize = (Get-Item $OfficeCliExe).Length
    $diff = [math]::Abs($actualSize - $ExpectedOfficeCliSize)
    $pct  = [math]::Round(($diff / $ExpectedOfficeCliSize) * 100, 2)

    if ($pct -le ($OfficeCliTolerance * 100)) {
        Write-Pass "officecli.exe 存在，大小: $([math]::Round($actualSize/1MB, 1)) MB (偏差 $pct%)"
    } else {
        Write-Fail "officecli.exe 大小偏差过大: 期望 ~$([math]::Round($ExpectedOfficeCliSize/1MB, 1)) MB, 实际 $([math]::Round($actualSize/1MB, 1)) MB (偏差 $pct%)"
    }
} else {
    Write-Fail "officecli.exe 不存在: $OfficeCliExe"
}

# ════════════════════════════════════════════════════════════════
# 4. AionUI 安装目录结构
# ════════════════════════════════════════════════════════════════

Write-Step '4. AionUI 安装目录结构'

# 4a. AionUi.exe 存在且 > 150MB
if (Test-Path $AionUiExe) {
    $size = (Get-Item $AionUiExe).Length
    if ($size -gt 150MB) {
        Write-Pass "AionUi.exe 存在，大小: $([math]::Round($size/1MB, 1)) MB (> 150 MB)"
    } else {
        Write-Fail "AionUi.exe 大小异常: $([math]::Round($size/1MB, 1)) MB (期望 > 150 MB)"
    }
} else {
    Write-Fail "AionUi.exe 不存在: $AionUiExe"
}

# 4b. 官方卸载器 "Uninstall AionUi.exe"
if (Test-Path $AionUninstaller) {
    $size = (Get-Item $AionUninstaller).Length
    Write-Pass "Uninstall AionUi.exe 存在，大小: $([math]::Round($size/1KB, 1)) KB"
} else {
    Write-Warn "Uninstall AionUi.exe 不存在: $AionUninstaller"
}

# 4c. 关键 Electron 文件
$ElectronFiles = @(
    @{Path = 'resources\app.asar';            Desc = 'app.asar (in resources/)' },
    @{Path = 'ffmpeg.dll';                    Desc = 'ffmpeg.dll' },
    @{Path = 'chrome_100_percent.pak';        Desc = 'chrome_100_percent.pak' }
)

foreach ($ef in $ElectronFiles) {
    $full = Join-Path $testDir $ef.Path
    if (Test-Path $full) {
        Write-Pass "关键文件存在: $($ef.Desc)"
    } else {
        Write-Fail "关键文件缺失: $($ef.Desc) (期望: $full)"
    }
}

# 4d. resources\app.asar.unpacked 目录
$asarUnpacked = Join-Path $testDir 'resources\app.asar.unpacked'
if (Test-Path $asarUnpacked) {
    $subCount = @(Get-ChildItem $asarUnpacked -ErrorAction SilentlyContinue).Count
    Write-Pass "resources\app.asar.unpacked 目录存在 ($subCount 个子项)"
} else {
    Write-Fail "resources\app.asar.unpacked 目录不存在: $asarUnpacked"
}

# 4e. resources\bundled-aioncore 目录 (Electron extraResources)
$bundledCore = Join-Path $testDir 'resources\bundled-aioncore'
if (Test-Path $bundledCore) {
    $subCount = @(Get-ChildItem $bundledCore -ErrorAction SilentlyContinue).Count
    Write-Pass "bundled-aioncore 目录存在 ($subCount 个子项)"
} else {
    Write-Fail "bundled-aioncore 目录不存在: $bundledCore"
}

# ════════════════════════════════════════════════════════════════
# 5. AionUI 可执行性测试
# ════════════════════════════════════════════════════════════════

Write-Step '5. AionUI 可执行性测试'

if (-not (Test-Path $AionUiExe)) {
    Write-Fail "跳过可执行性测试 — AionUi.exe 不存在"
} else {
    try {
        # 尝试启动 AionUI (非阻塞)
        $proc = Start-Process -FilePath $AionUiExe `
            -ArgumentList '--version' `
            -NoNewWindow `
            -PassThru `
            -ErrorAction Stop

        # 等待最多 15 秒，检查进程是否存活
        $timeout = 15
        $alive = $false
        for ($i = 0; $i -lt $timeout; $i++) {
            Start-Sleep -Seconds 1
            if ($proc.HasExited) {
                $exitCode = $proc.ExitCode
                Write-Host "  AionUI --version 退出，exit code: $exitCode" -ForegroundColor Gray
                if ($exitCode -eq 0) {
                    Write-Pass 'AionUI --version 正常退出 (exit code 0)'
                } else {
                    Write-Warn "AionUI --version 退出码非零: $exitCode (可能是正常的 GUI 应用行为)"
                }
                $alive = $false
                break
            }
        }

        if (-not $proc.HasExited) {
            # 进程在运行中 → 测试通过，然后杀掉
            Write-Pass 'AionUI 进程成功启动并在运行中'
            Write-Host '  杀掉测试进程...' -ForegroundColor Gray
            $proc.Kill()
            $proc.WaitForExit(5000)
            Write-Pass 'AionUI 测试进程已终止'
        }
    } catch {
        # 捕获 DLL 缺失、路径错误等启动失败
        $errMsg = $_.Exception.Message
        Write-Fail "AionUI 启动失败: $errMsg"
    }
}

# ════════════════════════════════════════════════════════════════
# 汇总
# ════════════════════════════════════════════════════════════════

Write-Step '测试汇总 (Shortcuts & Integrity)'

$total = $PassCount + $FailCount + $WarnCount

Write-Host "  PASS: $PassCount / $total" -ForegroundColor Green
if ($FailCount -gt 0) {
    Write-Host "  FAIL: $FailCount / $total" -ForegroundColor Red
}
if ($WarnCount -gt 0) {
    Write-Host "  WARN: $WarnCount / $total" -ForegroundColor Yellow
}

Write-Host "`n  详细结果:" -ForegroundColor Cyan
foreach ($t in $Tests) {
    $color = switch ($t.Result) {
        'PASS' { 'Green' }
        'FAIL' { 'Red' }
        'WARN' { 'Yellow' }
    }
    Write-Host "  [$($t.Result)] $($t.Name)" -ForegroundColor $color
}

# 退出码: FAIL > 0 则非零
if ($FailCount -gt 0) {
    Write-Host "`nSHORTCUT TEST: FAILED ($FailCount failures)" -ForegroundColor Red
    exit 1
} else {
    Write-Host "`nSHORTCUT TEST: PASSED" -ForegroundColor Green
    exit 0
}
