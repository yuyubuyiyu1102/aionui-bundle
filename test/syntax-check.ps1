# syntax-check.ps1 - NSIS 语法编译测试
# 编译 installer.nsi，检查 makensis 能否通过

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$InstallerNsi = Join-Path $ScriptDir '..\installer.nsi'

Write-Host "=== NSIS Syntax Check ===" -ForegroundColor Cyan
Write-Host "Installer script: $InstallerNsi"

# 1. 检查 installer.nsi 是否存在
if (-not (Test-Path $InstallerNsi)) {
    Write-Host "FAIL: installer.nsi not found at $InstallerNsi" -ForegroundColor Red
    exit 1
}

# 2. 检查 makensis 是否可用
$makensis = Get-Command makensis -ErrorAction SilentlyContinue
if (-not $makensis) {
    Write-Host "FAIL: makensis not found in PATH" -ForegroundColor Red
    Write-Host "  Install with: winget install NSIS.NSIS" -ForegroundColor Yellow
    Write-Host "  Or download from: https://nsis.sourceforge.io/Download" -ForegroundColor Yellow
    exit 1
}

Write-Host "makensis found: $($makensis.Source)" -ForegroundColor Green

# 3. 编译
$OutputDir = Join-Path $ScriptDir '..\output'
$null = New-Item -ItemType Directory -Force -Path $OutputDir

Write-Host "Compiling..." -ForegroundColor Cyan
$proc = Start-Process -FilePath 'makensis' `
    -ArgumentList "/V2 `"$InstallerNsi`"" `
    -NoNewWindow -Wait -PassThru

if ($proc.ExitCode -eq 0) {
    Write-Host "PASS: Compilation succeeded (exit code 0)" -ForegroundColor Green

    # 4. 清理编译产物 (不需要完整的 322MB exe)
    $exeFiles = Get-ChildItem -Path $OutputDir -Filter '*.exe' -ErrorAction SilentlyContinue
    foreach ($f in $exeFiles) {
        Write-Host "Cleaning up: $($f.Name)" -ForegroundColor Yellow
        Remove-Item $f.FullName -Force
    }
} else {
    Write-Host "FAIL: Compilation failed (exit code $($proc.ExitCode))" -ForegroundColor Red
    exit $proc.ExitCode
}

Write-Host "=== Done ===" -ForegroundColor Cyan
