# test-shortcuts.ps1
# AionUI + OfficeCLI shortcut and file structure verification
# Run after install to verify shortcut validity and file integrity
#
# Usage:
#   .\test-shortcuts.ps1
#   .\test-shortcuts.ps1 -testDir "D:\MyPath\AionUi"
#
# Parameters:
#   -testDir     AionUI install dir (default: C:\test\AionUi-Bundle-Test)

param(
    [string]$testDir = 'C:\test\AionUi-Bundle-Test'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ?? State ????????????????????????????????????????????????????

$PassCount = 0
$FailCount = 0
$WarnCount = 0
$Tests = [System.Collections.ArrayList]::new()

# ?? Helpers ??????????????????????????????????????????????????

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

# ?? COM shortcut parser ??????????????????????????????????????

<#
.SYNOPSIS
Use WScript.Shell COM object to parse .lnk files, returning TargetPath / Arguments / WorkingDirectory etc.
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
        Write-Host "  WARNING: COM parse failed: $Path ? $_" -ForegroundColor Yellow
        return $null
    }
}

# ?? Path constants ???????????????????????????????????????????

$DesktopPath    = [Environment]::GetFolderPath('Desktop')
$DesktopLnk     = Join-Path $DesktopPath 'AionUi.lnk'
$StartMenuDir   = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi"
$StartMenuLnk   = Join-Path $StartMenuDir 'AionUi.lnk'
$UninstallLnk   = Join-Path $StartMenuDir 'Uninstall.lnk'
$OfficeCliExe   = "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
$AionUiExe      = Join-Path $testDir 'AionUi.exe'
$AionUninstaller = Join-Path $testDir 'Uninstall AionUi.exe'
$BundleUninstaller = Join-Path $testDir 'Uninstall-bundle.exe'

# ????????????????????????????????????????????????????????????????
# 1. Desktop shortcut check
# ????????????????????????????????????????????????????????????????

Write-Step '1. Desktop Shortcut'

$desktopInfo = Get-ShortcutInfo $DesktopLnk

if (-not $desktopInfo) {
    Write-Fail "Desktop shortcut missing or cannot parse: $DesktopLnk"
} else {
    # 1a. TargetPath points to AionUi.exe
    $targetNormalized = if ($desktopInfo.TargetPath) { [System.IO.Path]::GetFullPath($desktopInfo.TargetPath) } else { '' }
    $expectedNormalized = [System.IO.Path]::GetFullPath($AionUiExe)

    if ($targetNormalized -eq $expectedNormalized) {
        Write-Pass 'Desktop .lnk TargetPath correct: AionUi.exe'
    } else {
        Write-Fail "Desktop .lnk TargetPath mismatch:`n        expected: $expectedNormalized`n        actual: $targetNormalized"
    }

    # 1b. TargetPath file actually exists
    if ($desktopInfo.TargetPath -and (Test-Path $desktopInfo.TargetPath)) {
        Write-Pass 'Desktop .lnk target file exists'
    } else {
        Write-Fail 'Desktop .lnk target file does not exist'
    }

    # 1c. WorkingDirectory is reasonable (exists or matches install dir)
    $wd = $desktopInfo.WorkingDirectory
    if ($wd) {
        $wdNormalized = [System.IO.Path]::GetFullPath($wd)
        if ($wdNormalized -eq $expectedNormalized) {
            Write-Pass 'Desktop .lnk WorkingDirectory points to install dir'
        } elseif (Test-Path $wdNormalized) {
            Write-Pass 'Desktop .lnk WorkingDirectory points to valid dir'
        } else {
            Write-Warn "Desktop .lnk WorkingDirectory may be invalid: $wd"
        }
    } else {
        Write-Warn 'Desktop .lnk WorkingDirectory empty (usually harmless, Windows uses exe dir)'
    }
}

# ????????????????????????????????????????????????????????????????
# 2. Start Menu shortcut check
# ????????????????????????????????????????????????????????????????

Write-Step '2. Start Menu Shortcuts'

# 2a. Start Menu dir exists
if (Test-Path $StartMenuDir) {
    Write-Pass 'Start Menu dir exists'
} else {
    Write-Fail "Start Menu dir not found: $StartMenuDir"
}

# 2b. AionUi.lnk parse
$startInfo = Get-ShortcutInfo $StartMenuLnk
if (-not $startInfo) {
    Write-Fail "Start Menu AionUi.lnk missing or cannot parse: $StartMenuLnk"
} else {
    $startTargetNormalized = if ($startInfo.TargetPath) { [System.IO.Path]::GetFullPath($startInfo.TargetPath) } else { '' }

    if ($startTargetNormalized -eq $expectedNormalized) {
        Write-Pass 'Start Menu .lnk TargetPath correct: AionUi.exe'
    } else {
        Write-Fail "Start Menu .lnk TargetPath mismatch:`n        expected: $expectedNormalized`n        actual: $startTargetNormalized"
    }

    if ($startInfo.TargetPath -and (Test-Path $startInfo.TargetPath)) {
        Write-Pass 'Start Menu .lnk target file exists'
    } else {
        Write-Fail 'Start Menu .lnk target file does not exist'
    }
}

# 2c. Uninstall shortcut
$uninstInfo = Get-ShortcutInfo $UninstallLnk
if (-not $uninstInfo) {
    Write-Fail "Start Menu Uninstall.lnk missing or cannot parse: $UninstallLnk"
} else {
    # Verify points to Uninstall-bundle.exe
    $uninstTargetNormalized = if ($uninstInfo.TargetPath) { [System.IO.Path]::GetFullPath($uninstInfo.TargetPath) } else { '' }
    $bundleUninstNormalized = [System.IO.Path]::GetFullPath($BundleUninstaller)

    if ($uninstTargetNormalized -eq $bundleUninstNormalized) {
        Write-Pass 'Uninstall.lnk TargetPath points to Uninstall-bundle.exe'
    } else {
        Write-Fail "Uninstall.lnk TargetPath mismatch:`n        expected: $bundleUninstNormalized`n        actual: $uninstTargetNormalized"
    }

    # Verify Uninstall-bundle.exe exists and > 50KB
    if (Test-Path $BundleUninstaller) {
        $size = (Get-Item $BundleUninstaller).Length
        if ($size -gt 50KB) {
            Write-Pass "Uninstall-bundle.exe exists, size: $([math]::Round($size/1KB, 1)) KB"
        } else {
            Write-Fail "Uninstall-bundle.exe size abnormal: $([math]::Round($size/1KB, 1)) KB (expected > 50 KB)"
        }
    } else {
        Write-Fail "Uninstall-bundle.exe not found: $BundleUninstaller"
    }
}

# ????????????????????????????????????????????????????????????????
# 3. OfficeCLI file integrity
# ????????????????????????????????????????????????????????????????

Write-Step '3. OfficeCLI File Integrity'

$ExpectedOfficeCliSize = 33259432  # Exact size of official officecli-win-x64.exe
$OfficeCliTolerance   = 0.05       # +/-5%

if (Test-Path $OfficeCliExe) {
    $actualSize = (Get-Item $OfficeCliExe).Length
    $diff = [math]::Abs($actualSize - $ExpectedOfficeCliSize)
    $pct  = [math]::Round(($diff / $ExpectedOfficeCliSize) * 100, 2)

    if ($pct -le ($OfficeCliTolerance * 100)) {
        Write-Pass "officecli.exe exists, size: $([math]::Round($actualSize/1MB, 1)) MB (deviation $pct%)"
    } else {
        Write-Fail "officecli.exe size deviation too large: expected ~$([math]::Round($ExpectedOfficeCliSize/1MB, 1)) MB, actual $([math]::Round($actualSize/1MB, 1)) MB (deviation $pct%)"
    }
} else {
    Write-Fail "officecli.exe not found: $OfficeCliExe"
}

# ????????????????????????????????????????????????????????????????
# 4. AionUI install dir structure
# ????????????????????????????????????????????????????????????????

Write-Step '4. AionUI Install Dir Structure'

# 4a. AionUi.exe exists and > 150MB
if (Test-Path $AionUiExe) {
    $size = (Get-Item $AionUiExe).Length
    if ($size -gt 150MB) {
        Write-Pass "AionUi.exe exists, size: $([math]::Round($size/1MB, 1)) MB (> 150 MB)"
    } else {
        Write-Fail "AionUi.exe size abnormal: $([math]::Round($size/1MB, 1)) MB (expected > 150 MB)"
    }
} else {
    Write-Fail "AionUi.exe not found: $AionUiExe"
}

# 4b. Official uninstaller "Uninstall AionUi.exe"
if (Test-Path $AionUninstaller) {
    $size = (Get-Item $AionUninstaller).Length
    Write-Pass "Uninstall AionUi.exe exists, size: $([math]::Round($size/1KB, 1)) KB"
} else {
    Write-Warn "Uninstall AionUi.exe not found: $AionUninstaller"
}

# 4c. Key Electron files
$ElectronFiles = @(
    @{Path = 'resources\app.asar';            Desc = 'app.asar (in resources/)' },
    @{Path = 'ffmpeg.dll';                    Desc = 'ffmpeg.dll' },
    @{Path = 'chrome_100_percent.pak';        Desc = 'chrome_100_percent.pak' }
)

foreach ($ef in $ElectronFiles) {
    $full = Join-Path $testDir $ef.Path
    if (Test-Path $full) {
        Write-Pass "Key file exists: $($ef.Desc)"
    } else {
        Write-Fail "Key file missing: $($ef.Desc) (expected: $full)"
    }
}

# 4d. resources\app.asar.unpacked dir
$asarUnpacked = Join-Path $testDir 'resources\app.asar.unpacked'
if (Test-Path $asarUnpacked) {
    $subCount = @(Get-ChildItem $asarUnpacked -ErrorAction SilentlyContinue).Count
    Write-Pass "resources\app.asar.unpacked dir exists ($subCount items)"
} else {
    Write-Fail "resources\app.asar.unpacked dir not found: $asarUnpacked"
}

# 4e. resources\bundled-aioncore dir (Electron extraResources)
$bundledCore = Join-Path $testDir 'resources\bundled-aioncore'
if (Test-Path $bundledCore) {
    $subCount = @(Get-ChildItem $bundledCore -ErrorAction SilentlyContinue).Count
    Write-Pass "bundled-aioncore dir exists ($subCount items)"
} else {
    Write-Fail "bundled-aioncore dir not found: $bundledCore"
}

# ????????????????????????????????????????????????????????????????
# 5. AionUI executability test
# ????????????????????????????????????????????????????????????????

Write-Step '5. AionUI Executability Test'

if (-not (Test-Path $AionUiExe)) {
    Write-Fail "Skipping executability test ? AionUi.exe not found"
} else {
    try {
        # Attempt to launch AionUI (non-blocking)
        $proc = Start-Process -FilePath $AionUiExe `
            -ArgumentList '--version' `
            -NoNewWindow `
            -PassThru `
            -ErrorAction Stop

        # Wait up to 15s, check if process is alive
        $timeout = 15
        $alive = $false
        for ($i = 0; $i -lt $timeout; $i++) {
            Start-Sleep -Seconds 1
            if ($proc.HasExited) {
                $exitCode = $proc.ExitCode
                Write-Host "  AionUI --version exited, exit code: $exitCode" -ForegroundColor Gray
                if ($exitCode -eq 0) {
                    Write-Pass 'AionUI --version exited normally (exit code 0)'
                } else {
                    Write-Warn "AionUI --version non-zero exit: $exitCode (may be normal GUI app behavior)"
                }
                $alive = $false
                break
            }
        }

        if (-not $proc.HasExited) {
            # Process running ? test passed, kill it
            Write-Pass 'AionUI process started successfully and running'
            Write-Host '  Killing test process...' -ForegroundColor Gray
            $proc.Kill()
            $proc.WaitForExit(5000)
            Write-Pass 'AionUI test process terminated'
        }
    } catch {
        # Catch DLL missing, path error, etc.
        $errMsg = $_.Exception.Message
        Write-Fail "AionUI launch failed: $errMsg"
    }
}

# ????????????????????????????????????????????????????????????????
# Summary
# ????????????????????????????????????????????????????????????????

Write-Step 'Test Summary (Shortcuts & Integrity)'

$total = $PassCount + $FailCount + $WarnCount

Write-Host "  PASS: $PassCount / $total" -ForegroundColor Green
if ($FailCount -gt 0) {
    Write-Host "  FAIL: $FailCount / $total" -ForegroundColor Red
}
if ($WarnCount -gt 0) {
    Write-Host "  WARN: $WarnCount / $total" -ForegroundColor Yellow
}

Write-Host "`n  Detailed results:" -ForegroundColor Cyan
foreach ($t in $Tests) {
    $color = switch ($t.Result) {
        'PASS' { 'Green' }
        'FAIL' { 'Red' }
        'WARN' { 'Yellow' }
    }
    Write-Host "  [$($t.Result)] $($t.Name)" -ForegroundColor $color
}

# Exit code: non-zero if any FAIL
if ($FailCount -gt 0) {
    Write-Host "`nSHORTCUT TEST: FAILED ($FailCount failures)" -ForegroundColor Red
    exit 1
} else {
    Write-Host "`nSHORTCUT TEST: PASSED" -ForegroundColor Green
    exit 0
}
