# smoke-test.ps1 - AionUI + OfficeCLI 联合安装包烟雾测试
# 完整安装 + 卸载流程验证

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Resolve-Path (Join-Path $ScriptDir '..')
$OutputDir = Join-Path $ProjectRoot 'output'
$AssetsDir = Join-Path $ProjectRoot 'assets'
$TestPath = 'C:\test\AionUi-Bundle-Test'
$OfficeCliPath = "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
$DesktopShortcut = [Environment]::GetFolderPath('Desktop') + '\AionUi.lnk'

$PassCount = 0
$FailCount = 0
$Tests = @()

# ── Helpers ──────────────────────────────────────────────

function Write-Step {
    param([string]$Title)
    Write-Host "`n── $Title ──" -ForegroundColor Cyan
}

function Write-Pass {
    param([string]$Msg)
    Write-Host "  PASS: $Msg" -ForegroundColor Green
    $script:PassCount++
    $script:Tests += @{ Name = $Msg; Result = 'PASS' }
}

function Write-Fail {
    param([string]$Msg)
    Write-Host "  FAIL: $Msg" -ForegroundColor Red
    $script:FailCount++
    $script:Tests += @{ Name = $Msg; Result = 'FAIL' }
}

function Test-FileExists {
    param([string]$Path, [string]$Description)
    if (Test-Path $Path) {
        Write-Pass $Description
        return $true
    } else {
        Write-Fail "$Description — file not found: $Path"
        return $false
    }
}

function Test-FileNotExists {
    param([string]$Path, [string]$Description)
    if (-not (Test-Path $Path)) {
        Write-Pass $Description
        return $true
    } else {
        Write-Fail "$Description — file still exists: $Path"
        return $false
    }
}

function Test-DirEmptyOrGone {
    param([string]$Path, [string]$Description)
    if (-not (Test-Path $Path)) {
        Write-Pass $Description
        return $true
    }
    $items = Get-ChildItem -Path $Path -ErrorAction SilentlyContinue
    if (-not $items -or $items.Count -eq 0) {
        Write-Pass "$Description (empty dir left)"
        return $true
    }
    Write-Fail "$Description — directory not empty: $(($items | ForEach-Object { $_.Name }) -join ', ')"
    return $false
}

function Invoke-WithTimeout {
    param(
        [string]$FilePath,
        [string]$ArgumentList,
        [int]$TimeoutSeconds
    )
    try {
        $proc = Start-Process -FilePath $FilePath `
            -ArgumentList $ArgumentList `
            -NoNewWindow -PassThru

        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            Write-Host "  WARNING: Process timed out after ${TimeoutSeconds}s, killing..." -ForegroundColor Yellow
            $proc.Kill()
            $proc.WaitForExit(5000)
            return $false
        }
        Write-Host "  Process exited with code: $($proc.ExitCode)"
        return ($proc.ExitCode -eq 0)
    } catch {
        Write-Host "  ERROR running: $FilePath — $_" -ForegroundColor Red
        return $false
    }
}

# ── 1. Check prerequisites ────────────────────────────────

Write-Step "1. Prerequisites"

# 1a. makensis
$makensis = Get-Command makensis -ErrorAction SilentlyContinue
if (-not $makensis) {
    Write-Fail 'makensis not found in PATH'
    Write-Host '       Install: winget install NSIS.NSIS' -ForegroundColor Yellow
    exit 1
}
Write-Pass 'makensis available'

# 1b. assets
$AionUiExe = Get-ChildItem -Path $AssetsDir -Filter 'AionUi-*-win-x64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
$OfficeCliExe = Get-ChildItem -Path $AssetsDir -Filter 'officecli-win-x64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1

if (-not $AionUiExe) {
    Write-Fail 'AionUi-*-win-x64.exe not found in assets/'
    exit 1
}
if (-not $OfficeCliExe) {
    Write-Fail 'officecli-win-x64.exe not found in assets/'
    exit 1
}
Write-Pass "assets found: $($AionUiExe.Name), $($OfficeCliExe.Name)"

# 1c. disk space (2GB minimum)
$drive = (Get-PSDrive -Name (Split-Path $TestPath -Qualifier).TrimEnd(':')).Free
if ($drive -lt 2GB) {
    Write-Fail "Low disk space: $([math]::Round($drive/1GB, 1))GB free (need 2GB)"
    exit 1
}
Write-Pass "Disk space: $([math]::Round($drive/1GB, 1))GB free"

# ── 2. Build installer (if needed) ────────────────────────

Write-Step "2. Build Installer"

$InstallerExe = Get-ChildItem -Path $OutputDir -Filter '*bundle-win-x64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1

if (-not $InstallerExe) {
    Write-Host "  No existing build found, compiling..." -ForegroundColor Yellow
    $InstallerNsi = Join-Path $ProjectRoot 'installer.nsi'
    if (-not (Test-Path $InstallerNsi)) {
        Write-Fail "installer.nsi not found at $InstallerNsi"
        exit 1
    }
    $null = New-Item -ItemType Directory -Force -Path $OutputDir
    $buildOk = Invoke-WithTimeout -FilePath 'makensis' `
        -ArgumentList "/V2 `"$InstallerNsi`"" `
        -TimeoutSeconds 300
    if (-not $buildOk) {
        Write-Fail 'makensis compilation failed'
        exit 1
    }
    $InstallerExe = Get-ChildItem -Path $OutputDir -Filter '*bundle-win-x64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $InstallerExe) {
        Write-Fail 'No bundle exe found after compilation'
        exit 1
    }
}
Write-Pass "Installer built: $($InstallerExe.Name)"

# ── 3. Install test ───────────────────────────────────────

Write-Step "3. Install Test"

# 3a. Cleanup any previous test install
Write-Host "  Cleaning previous test install..." -ForegroundColor Yellow
if (Test-Path $TestPath) {
    # Try uninstaller first
    $uninstaller = Join-Path $TestPath 'Uninstall-bundle.exe'
    if (Test-Path $uninstaller) {
        Start-Process -FilePath $uninstaller -ArgumentList '/S' -NoNewWindow -Wait -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
    Remove-Item -Recurse -Force $TestPath -ErrorAction SilentlyContinue
}
Remove-Item $DesktopShortcut -Force -ErrorAction SilentlyContinue
Remove-Item $OfficeCliPath -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

# 3b. Run installer
Write-Host "  Running installer (may take a few minutes)..." -ForegroundColor Yellow
$installOk = Invoke-WithTimeout -FilePath $InstallerExe.FullName `
    -ArgumentList "/S /D=$TestPath" `
    -TimeoutSeconds 300

if (-not $installOk) {
    Write-Fail 'Installer process failed or timed out'
    exit 1
}

# 3c. Verify AionUi installed
Test-FileExists (Join-Path $TestPath 'AionUi.exe') 'AionUi.exe installed'

# 3d. Verify OfficeCLI installed
Test-FileExists $OfficeCliPath 'OfficeCLI installed to %LOCALAPPDATA%\OfficeCli'

# 3e. Verify desktop shortcut
Test-FileExists $DesktopShortcut 'Desktop shortcut created'

# 3f. Verify start menu shortcut
$StartMenuShortcut = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\AionUi.lnk"
if (-not (Test-Path $StartMenuShortcut)) {
    # Try current user start menu
    $StartMenuShortcut = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi.lnk"
}
Test-FileExists $StartMenuShortcut 'Start menu shortcut created'

# ── 4. Uninstall test ─────────────────────────────────────

Write-Step "4. Uninstall Test"

$uninstaller = Join-Path $TestPath 'Uninstall-bundle.exe'
if (-not (Test-Path $uninstaller)) {
    Write-Fail "Uninstaller not found: $uninstaller"
    exit 1
}

Write-Host "  Running uninstaller..." -ForegroundColor Yellow
$uninstallOk = Invoke-WithTimeout -FilePath $uninstaller `
    -ArgumentList "/S _?=$TestPath" `
    -TimeoutSeconds 120

if (-not $uninstallOk) {
    Write-Fail 'Uninstaller process failed or timed out'
}

# 4a. Verify AionUI directory gone/empty
Test-DirEmptyOrGone $TestPath 'AionUI directory removed'

# 4b. Verify OfficeCLI removed
Test-FileNotExists $OfficeCliPath 'OfficeCLI removed'

# 4c. Verify desktop shortcut removed
Test-FileNotExists $DesktopShortcut 'Desktop shortcut removed'

# ── 5. Summary ────────────────────────────────────────────

Write-Step "5. Cleanup"

# Remove test directory if still exists (it might be empty)
if (Test-Path $TestPath) {
    try {
        Remove-Item -Recurse -Force $TestPath -ErrorAction Stop
        Write-Host "  Removed test directory: $TestPath" -ForegroundColor Yellow
    } catch {
        Write-Host "  Could not remove test directory (may need admin): $TestPath" -ForegroundColor Yellow
    }
}

Write-Step "Results"

$total = $PassCount + $FailCount
Write-Host "  Passed: $PassCount / $total" -ForegroundColor Green
if ($FailCount -gt 0) {
    Write-Host "  Failed: $FailCount / $total" -ForegroundColor Red
}

Write-Host "`n── Details ──" -ForegroundColor Cyan
foreach ($t in $Tests) {
    $color = if ($t.Result -eq 'PASS') { 'Green' } else { 'Red' }
    Write-Host "  [$($t.Result)] $($t.Name)" -ForegroundColor $color
}

if ($FailCount -gt 0) {
    Write-Host "`nSMOKE TEST FAILED ($FailCount failures)" -ForegroundColor Red
    exit 1
} else {
    Write-Host "`nSMOKE TEST PASSED" -ForegroundColor Green
    exit 0
}
