# OfficeCLI 功能验证测试脚本
# 不依赖安装器，直接验证 assets/ 下的 officecli 二进制

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Binary = Join-Path $ScriptDir "..\assets\officecli-win-x64.exe" | Resolve-Path
$Binary = $Binary.Path

$PassCount = 0
$FailCount = 0
$TotalCount = 0

function Write-Result {
    param([string]$Status, [string]$Name, [string]$Detail = "")
    switch ($Status) {
        "PASS" {
            Write-Host "  [PASS] $Name" -ForegroundColor Green
            $script:PassCount++
        }
        "FAIL" {
            Write-Host "  [FAIL] $Name" -ForegroundColor Red
            if ($Detail) {
                Write-Host "         详情: $Detail" -ForegroundColor Red
            }
            $script:FailCount++
        }
        "SKIP" {
            Write-Host "  [SKIP] $Name" -ForegroundColor Yellow
        }
    }
    $script:TotalCount++
}

Write-Host "`n========== OfficeCLI 功能验证测试 ==========" -ForegroundColor Cyan
Write-Host "二进制路径: $Binary`n" -ForegroundColor Cyan

# ============================================================
# Test 1: 检查二进制存在
# ============================================================
Write-Host "--- Test: BinaryExists ---" -ForegroundColor White

try {
    if (Test-Path $Binary) {
        $SizeMB = [math]::Round((Get-Item $Binary).Length / 1MB, 1)
        Write-Host "  文件大小: $SizeMB MB"

        if ($SizeMB -gt 30) {
            Write-Result "PASS" "BinaryExists" "size=${SizeMB}MB > 30MB"
        } else {
            Write-Result "FAIL" "BinaryExists" "size=${SizeMB}MB, 预期 > 30MB"
        }
    } else {
        Write-Result "FAIL" "BinaryExists" "文件不存在"
    }
} catch {
    Write-Result "FAIL" "BinaryExists" $_.Exception.Message
}

# ============================================================
# Test 2: --version 测试
# ============================================================
Write-Host "--- Test: Version ---" -ForegroundColor White

try {
    $proc = Start-Process -FilePath $Binary -ArgumentList "--version" `
        -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput "$env:TEMP\officecli-stdout.txt" `
        -RedirectStandardError "$env:TEMP\officecli-stderr.txt"

    $stdout = Get-Content "$env:TEMP\officecli-stdout.txt" -Raw -ErrorAction SilentlyContinue
    $stderr = Get-Content "$env:TEMP\officecli-stderr.txt" -Raw -ErrorAction SilentlyContinue
    $exitCode = $proc.ExitCode

    Write-Host "  退出码: $exitCode"
    Write-Host "  stdout: $($stdout -replace '\s+', ' ')"

    $hasDigit = ($stdout + $stderr) -match '\d'
    $notEmpty = ($stdout.Length -gt 0) -or ($stderr.Length -gt 0)

    if ($exitCode -eq 0 -and $notEmpty -and $hasDigit) {
        Write-Result "PASS" "Version" "exit=$exitCode, output OK"
    } else {
        $reason = @()
        if ($exitCode -ne 0) { $reason += "exitCode=$exitCode (expected 0)" }
        if (-not $notEmpty) { $reason += "output empty" }
        if (-not $hasDigit) { $reason += "no version number in output" }
        Write-Result "FAIL" "Version" ($reason -join "; ")
    }
} catch {
    Write-Result "FAIL" "Version" $_.Exception.Message
}

# ============================================================
# Test 3: --help 测试
# ============================================================
Write-Host "--- Test: Help ---" -ForegroundColor White

try {
    $proc = Start-Process -FilePath $Binary -ArgumentList "--help" `
        -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput "$env:TEMP\officecli-stdout.txt" `
        -RedirectStandardError "$env:TEMP\officecli-stderr.txt"

    $stdout = Get-Content "$env:TEMP\officecli-stdout.txt" -Raw -ErrorAction SilentlyContinue
    $stderr = Get-Content "$env:TEMP\officecli-stderr.txt" -Raw -ErrorAction SilentlyContinue
    $exitCode = $proc.ExitCode

    Write-Host "  退出码: $exitCode"
    Write-Host "  stdout 长度: $($stdout.Length)"

    $combined = $stdout + $stderr
    $hasHelp = $combined -match "(?i)(usage|officecli|command|help)"

    if ($exitCode -eq 0 -and $hasHelp) {
        Write-Result "PASS" "Help" "exit=$exitCode, help text detected"
    } else {
        $reason = @()
        if ($exitCode -ne 0) { $reason += "exitCode=$exitCode (expected 0)" }
        if (-not $hasHelp) { $reason += "no help keywords found" }
        Write-Result "FAIL" "Help" ($reason -join "; ")
    }
} catch {
    Write-Result "FAIL" "Help" $_.Exception.Message
}

# ============================================================
# Test 4: 子命令存在测试 (watch --help)
# ============================================================
Write-Host "--- Test: SubcommandWatch ---" -ForegroundColor White

try {
    $proc = Start-Process -FilePath $Binary -ArgumentList "watch --help" `
        -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput "$env:TEMP\officecli-stdout.txt" `
        -RedirectStandardError "$env:TEMP\officecli-stderr.txt"

    $stdout = Get-Content "$env:TEMP\officecli-stdout.txt" -Raw -ErrorAction SilentlyContinue
    $stderr = Get-Content "$env:TEMP\officecli-stderr.txt" -Raw -ErrorAction SilentlyContinue
    $exitCode = $proc.ExitCode

    Write-Host "  退出码: $exitCode"
    Write-Host "  stdout: $($stdout -replace '\s+', ' ')"

    # 0xC0000135 = DLL 缺失 (STATUS_DLL_NOT_FOUND)
    $dllMissing = ($exitCode -eq -1073741515) -or ($exitCode -eq 0xC0000135)

    if ($dllMissing) {
        Write-Result "FAIL" "SubcommandWatch" "DLL missing (exitCode=$exitCode, 0xC0000135)"
    } else {
        # 正常退出（0）或参数错误（非零但非 DLL 缺失）= 子命令能运行
        Write-Result "PASS" "SubcommandWatch" "exit=$exitCode, subcommand runs (no DLL missing)"
    }
} catch {
    Write-Result "FAIL" "SubcommandWatch" $_.Exception.Message
}

# ============================================================
# Test 5: 复制后功能测试（模拟安装后场景）
# ============================================================
Write-Host "--- Test: CopyAndRun ---" -ForegroundColor White

$TempDir = "$env:TEMP\officecli-test"
$CopiedExe = "$TempDir\officecli.exe"

try {
    # 清理旧的临时目录
    if (Test-Path $TempDir) {
        Remove-Item -Recurse -Force $TempDir -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $TempDir -Force | Out-Null
    Write-Host "  临时目录: $TempDir"

    Copy-Item $Binary $CopiedExe -Force
    Write-Host "  已复制到: $CopiedExe"

    $proc = Start-Process -FilePath $CopiedExe -ArgumentList "--version" `
        -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput "$env:TEMP\officecli-stdout.txt" `
        -RedirectStandardError "$env:TEMP\officecli-stderr.txt"

    $stdout = Get-Content "$env:TEMP\officecli-stdout.txt" -Raw -ErrorAction SilentlyContinue
    $stderr = Get-Content "$env:TEMP\officecli-stderr.txt" -Raw -ErrorAction SilentlyContinue
    $exitCode = $proc.ExitCode

    Write-Host "  退出码: $exitCode"
    Write-Host "  stdout: $($stdout -replace '\s+', ' ')"

    $hasDigit = ($stdout + $stderr) -match '\d'

    if ($exitCode -eq 0 -and $hasDigit) {
        Write-Result "PASS" "CopyAndRun" "copied binary works, exit=$exitCode"
    } else {
        Write-Result "FAIL" "CopyAndRun" "exit=$exitCode, hasDigit=$hasDigit"
    }
} catch {
    Write-Result "FAIL" "CopyAndRun" $_.Exception.Message
} finally {
    # 清理
    if (Test-Path $TempDir) {
        Remove-Item -Recurse -Force $TempDir -ErrorAction SilentlyContinue
        Write-Host "  已清理临时目录"
    }
}

# ============================================================
# 结果汇总
# ============================================================
Write-Host "`n========== 测试结果汇总 ==========" -ForegroundColor Cyan
Write-Host "  总计: $TotalCount  通过: $PassCount  失败: $FailCount" -ForegroundColor White

if ($FailCount -eq 0) {
    Write-Host "  全部通过!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "  存在 $FailCount 个失败!" -ForegroundColor Red
    exit 1
}
