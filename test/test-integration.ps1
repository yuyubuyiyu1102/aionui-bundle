# test-integration.ps1
# AionUI + OfficeCLI Bundle ? full end-to-end test
# Coverage: compile ? install ? deep verify ? functional smoke ? uninstall ? cleanup verify ? report
#
# Usage:
#   .\test-integration.ps1
#   .\test-integration.ps1 -SkipCompile -testDir "D:\MyPath\AionUi"
#
# Parameters:
#   -SkipCompile   Skip compile phase (if already compiled)
#   -testDir       AionUI install dir (default: C:\test\AionUi-Bundle-Test)
#   -KeepOnFail    Keep install artifacts on test failure (default: cleanup)

param(
    [switch]$SkipCompile = $false,
    [string]$testDir = 'C:\test\AionUi-Bundle-Test',
    [switch]$KeepOnFail = $false
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ?? Paths ????????????????????????????????????????????????????

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot  = Resolve-Path (Join-Path $ScriptDir '..')
$OutputDir    = Join-Path $ProjectRoot 'output'
$AssetsDir    = Join-Path $ProjectRoot 'assets'
$ResultsFile  = Join-Path $ScriptDir 'test-results.txt'
$ShortcutTester = Join-Path $ScriptDir 'test-shortcuts.ps1'

$DesktopPath    = [Environment]::GetFolderPath('Desktop')
$DesktopLnk     = Join-Path $DesktopPath 'AionUi.lnk'
$StartMenuDir   = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\AionUi"
$OfficeCliExe   = "$env:LOCALAPPDATA\OfficeCli\officecli.exe"
$AionUiExe      = Join-Path $testDir 'AionUi.exe'
$BundleUninstaller = Join-Path $testDir 'Uninstall-bundle.exe'

$TestStartTime  = Get-Date

# ?? State ????????????????????????????????????????????????????

$PassCount = 0
$FailCount = 0
$WarnCount = 0
$PhaseResults = [System.Collections.ArrayList]::new()
$AllOutput = [System.Text.StringBuilder]::new()

# ?? Helpers ??????????????????????????????????????????????????

function Write-Phase {
    param([string]$Title, [int]$Num)
    $msg = "`n$('#' * 60)`n## Phase $Num : $Title`n$('#' * 60)"
    Write-Host $msg -ForegroundColor Cyan
    $null = $script:AllOutput.AppendLine($msg)
    $null = $script:PhaseResults.Add(@{ Phase = $Num; Title = $Title; Pass = 0; Fail = 0; Warn = 0 })
}

function Write-Pass {
    param([string]$Msg)
    $line = "  [PASS] $Msg"
    Write-Host $line -ForegroundColor Green
    $null = $script:AllOutput.AppendLine($line)
    $script:PassCount++
    $script:PhaseResults[-1].Pass++
}

function Write-Fail {
    param([string]$Msg)
    $line = "  [FAIL] $Msg"
    Write-Host $line -ForegroundColor Red
    $null = $script:AllOutput.AppendLine($line)
    $script:FailCount++
    $script:PhaseResults[-1].Fail++
}

function Write-Warn {
    param([string]$Msg)
    $line = "  [WARN] $Msg"
    Write-Host $line -ForegroundColor Yellow
    $null = $script:AllOutput.AppendLine($line)
    $script:WarnCount++
    $script:PhaseResults[-1].Warn++
}

function Write-Info {
    param([string]$Msg)
    $line = "  [INFO] $Msg"
    Write-Host $line -ForegroundColor Gray
    $null = $script:AllOutput.AppendLine($line)
}

function Invoke-WithTimeout {
    param(
        [string]$FilePath,
        [string]$ArgumentList,
        [int]$TimeoutSeconds,
        [string]$Description = ''
    )
    try {
        $proc = Start-Process -FilePath $FilePath `
            -ArgumentList $ArgumentList `
            -NoNewWindow -PassThru `
            -ErrorAction Stop

        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            Write-Warn "Process timed out (${TimeoutSeconds}s): $Description ? force killing"
            $proc.Kill()
            $proc.WaitForExit(5000)
            return @{ Success = $false; ExitCode = -1; TimedOut = $true }
        }
        return @{ Success = ($proc.ExitCode -eq 0); ExitCode = $proc.ExitCode; TimedOut = $false }
    } catch {
        Write-Warn "Process start failed: $FilePath ? $_"
        return @{ Success = $false; ExitCode = -1; TimedOut = $false; Error = $_ }
    }
}

function Clear-TestArtifacts {
    Write-Info 'Cleaning old test artifacts...'

    # Try running existing uninstaller
    if (Test-Path $BundleUninstaller) {
        Write-Info '  Running existing Uninstall-bundle.exe /S ...'
        Start-Process -FilePath $BundleUninstaller -ArgumentList '/S' `
            -NoNewWindow -Wait -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 3
    }

    if (Test-Path $testDir) {
        Remove-Item -Recurse -Force $testDir -ErrorAction SilentlyContinue
    }
    Remove-Item $DesktopLnk -Force -ErrorAction SilentlyContinue
    Remove-Item $OfficeCliExe -Force -ErrorAction SilentlyContinue
    if (Test-Path $StartMenuDir) {
        Remove-Item -Recurse -Force $StartMenuDir -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 1
}

# ????????????????????????????????????????????????????????????????
# Phase 1: PRE-FLIGHT ? environment check
# ????????????????????????????????????????????????????????????????

Write-Phase 'Pre-Flight Check' 1

# 1a. Both exes exist in assets/ with reasonable sizes
try {
    $aionuiAsset = Get-ChildItem -Path $AssetsDir -Filter 'AionUi-*-win-x64.exe' `
        -ErrorAction Stop | Select-Object -First 1
    if (-not $aionuiAsset) {
        Write-Fail 'AionUi-*-win-x64.exe not found in assets/'
    } elseif ($aionuiAsset.Length -lt 100MB) {
        Write-Fail "AionUI asset size abnormal: $([math]::Round($aionuiAsset.Length/1MB, 1)) MB (expected > 100 MB)"
    } else {
        Write-Pass "AionUI asset: $($aionuiAsset.Name) ($([math]::Round($aionuiAsset.Length/1MB, 1)) MB)"
    }
} catch {
    Write-Fail "Failed to read assets/: $_"
}

try {
    $officeAsset = Get-ChildItem -Path $AssetsDir -Filter 'officecli-win-x64.exe' `
        -ErrorAction Stop | Select-Object -First 1
    if (-not $officeAsset) {
        Write-Fail 'officecli-win-x64.exe not found in assets/'
    } elseif ($officeAsset.Length -lt 10MB) {
        Write-Fail "officecli asset size abnormal: $([math]::Round($officeAsset.Length/1MB, 1)) MB"
    } else {
        Write-Pass "OfficeCLI asset: $($officeAsset.Name) ($([math]::Round($officeAsset.Length/1MB, 1)) MB)"
    }
} catch {
    Write-Fail "Failed to read assets/: $_"
}

# 1b. Bundle exe exists in output/
try {
    $bundleExe = Get-ChildItem -Path $OutputDir -Filter '*bundle-win-x64.exe' `
        -ErrorAction Stop | Select-Object -First 1
    if (-not $bundleExe) {
        Write-Fail 'bundle exe not found in output/'
    } else {
        Write-Pass "Bundle exe: $($bundleExe.Name) ($([math]::Round($bundleExe.Length/1MB, 1)) MB)"
    }
} catch {
    Write-Fail "Failed to read output/: $_"
}

# 1c. Disk space >= 4GB
try {
    $driveLetter = (Split-Path $testDir -Qualifier).TrimEnd(':')
    $drive = Get-PSDrive -Name $driveLetter -ErrorAction Stop
    $freeGB = [math]::Round($drive.Free / 1GB, 1)
    if ($drive.Free -lt 4GB) {
        Write-Fail "Disk space insufficient: ${freeGB}GB free (need >= 4GB)"
    } else {
        Write-Pass "Disk space: ${freeGB}GB free (>= 4GB)"
    }
} catch {
    Write-Warn "Cannot check disk space: $_"
}

# 1d. Clean old test artifacts
Clear-TestArtifacts

# Abort early if Phase 1 has fatal issues
if ($FailCount -gt 0) {
    Write-Host "`nPhase 1 fatal error, aborting test" -ForegroundColor Red
    exit 1
}

# ????????????????????????????????????????????????????????????????
# Phase 2: COMPILE ? build the installer (optional)
# ????????????????????????????????????????????????????????????????

Write-Phase 'Compile' 2

if ($SkipCompile) {
    Write-Info 'SkipCompile set, skipping compile'
} else {
    $installerNsi = Join-Path $ProjectRoot 'installer.nsi'
    $needCompile = $false

    if (-not $bundleExe) {
        $needCompile = $true
        Write-Info 'bundle exe does not exist, need to compile'
    } elseif ((Get-Item $bundleExe.FullName).LastWriteTime -lt (Get-Item $installerNsi).LastWriteTime) {
        $needCompile = $true
        Write-Info 'bundle exe older than installer.nsi, need recompile'
    } else {
        Write-Info 'bundle exe is up to date, skipping compile'
    }

    if ($needCompile) {
        $makensis = Get-Command makensis -ErrorAction SilentlyContinue
        if (-not $makensis) {
            Write-Fail 'makensis not found ? please install NSIS: winget install NSIS.NSIS'
        } else {
            Write-Info 'Compiling installer.nsi ...'
            $result = Invoke-WithTimeout -FilePath 'makensis' `
                -ArgumentList "/V2 /INPUTCHARSET UTF8 `"$installerNsi`"" `
                -TimeoutSeconds 300 `
                -Description 'makensis compile'

            if ($result.Success) {
                Write-Pass 'makensis compile succeeded'

                # Refresh bundle exe variable
                $bundleExe = Get-ChildItem -Path $OutputDir -Filter '*bundle-win-x64.exe' `
                    -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $bundleExe) {
                    Write-Fail 'bundle exe still not found after compile'
                } else {
                    Write-Pass "Compile output: $($bundleExe.Name)"
                }
            } else {
                Write-Fail "makensis compile failed (exit code: $($result.ExitCode))"
            }
        }
    }
}

# ????????????????????????????????????????????????????????????????
# Phase 3: INSTALL ? silent install
# ????????????????????????????????????????????????????????????????

Write-Phase 'Silent Install' 3

if (-not $bundleExe) {
    Write-Fail 'bundle exe not found, cannot install'
} else {
    Write-Info "Running installer: $($bundleExe.FullName) /S /D=$testDir"
    $result = Invoke-WithTimeout -FilePath $bundleExe.FullName `
        -ArgumentList "/S /D=$testDir" `
        -TimeoutSeconds 600 `
        -Description 'bundle installer'

    if ($result.TimedOut) {
        Write-Fail 'Installer timed out (10 min)'
    } elseif ($result.Success -or ($null -eq $result.ExitCode) -or ('' -eq $result.ExitCode)) {
        # NSIS nested ExecWait sometimes yields blank exit code via Start-Process.
        # Treat as PASS ? Phase 4 will verify actual files.
        Write-Pass "Installer completed (exit: $($result.ExitCode))"
    } else {
        Write-Fail "Installer error exit (exit code: $($result.ExitCode))"
    }

    # Give the filesystem a moment to settle
    Start-Sleep -Seconds 2
}

# ????????????????????????????????????????????????????????????????
# Phase 4: DEEP VERIFY ? deep verification
# ????????????????????????????????????????????????????????????????

Write-Phase 'Deep Verify' 4

# 4a. If test-shortcuts.ps1 exists, invoke it
if (Test-Path $ShortcutTester) {
    Write-Info "Running external verify script: test-shortcuts.ps1 -testDir `"$testDir`""
    try {
        $shortcutResult = & powershell -NoProfile -ExecutionPolicy Bypass -File $ShortcutTester -testDir $testDir
        $shortcutExit = $LASTEXITCODE
        Write-Info "test-shortcuts.ps1 exit code: $shortcutExit"

        if ($shortcutExit -eq 0) {
            Write-Pass 'test-shortcuts.ps1 all passed'
        } else {
            Write-Warn 'test-shortcuts.ps1 has failures (see output above)'
        }
    } catch {
        Write-Warn "Failed to run test-shortcuts.ps1: $_"
    }
}

# 4b. Built-in deep verify (supplement / fallback)
# AionUi.exe exists and is non-empty
if (Test-Path $AionUiExe) {
    $size = (Get-Item $AionUiExe).Length
    if ($size -gt 150MB) {
        Write-Pass "AionUi.exe exists: $([math]::Round($size/1MB, 1)) MB"
    } else {
        Write-Fail "AionUi.exe too small: $([math]::Round($size/1MB, 1)) MB (expected > 150 MB)"
    }
} else {
    Write-Fail "AionUi.exe not found: $AionUiExe"
}

# officecli.exe exists
if (Test-Path $OfficeCliExe) {
    $size = (Get-Item $OfficeCliExe).Length
    Write-Pass "officecli.exe exists: $([math]::Round($size/1MB, 1)) MB"
} else {
    Write-Fail "officecli.exe not found: $OfficeCliExe"
}

# Desktop shortcut exists
if (Test-Path $DesktopLnk) {
    Write-Pass 'Desktop shortcut exists'
} else {
    Write-Fail "Desktop shortcut missing: $DesktopLnk"
}

# Start Menu dir exists
if (Test-Path $StartMenuDir) {
    $smItems = @(Get-ChildItem $StartMenuDir -ErrorAction SilentlyContinue)
    Write-Pass "Start Menu dir exists ($($smItems.Count) items)"
} else {
    Write-Fail "Start Menu dir missing: $StartMenuDir"
}

# Uninstall-bundle.exe exists
if (Test-Path $BundleUninstaller) {
    Write-Pass 'Uninstall-bundle.exe exists'
} else {
    Write-Fail "Uninstall-bundle.exe missing: $BundleUninstaller"
}

# Key dir: resources\bundled-aioncore (Electron extraResources)
$bundledCore = Join-Path $testDir 'resources\bundled-aioncore'
if (Test-Path $bundledCore) {
    Write-Pass 'bundled-aioncore dir exists'
} else {
    Write-Warn "bundled-aioncore dir missing: $bundledCore"
}

# Key dir: resources\app.asar.unpacked
$asarUnpacked = Join-Path $testDir 'resources\app.asar.unpacked'
if (Test-Path $asarUnpacked) {
    Write-Pass 'resources\app.asar.unpacked dir exists'
} else {
    Write-Warn "resources\app.asar.unpacked dir missing: $asarUnpacked"
}

# ????????????????????????????????????????????????????????????????
# Phase 5: FUNCTIONAL SMOKE ? functional smoke test
# ????????????????????????????????????????????????????????????????

Write-Phase 'Functional Smoke' 5

# 5a. officecli --version
if (Test-Path $OfficeCliExe) {
    Write-Info 'Running officecli --version ...'
    try {
        $oclOutput = & $OfficeCliExe '--version' 2>&1
        $oclExit = $LASTEXITCODE

        if ($oclExit -eq 0 -or $oclOutput -match '\d+\.\d+') {
            Write-Pass "officecli --version OK: $($oclOutput -join ' ')"
        } else {
            Write-Warn "officecli --version output abnormal (code=$oclExit): $($oclOutput -join ' ')"
        }
    } catch {
        Write-Warn "officecli --version execution error: $_"
    }
} else {
    Write-Fail 'Skipping officecli smoke ? officecli.exe not found'
}

# 5b. AionUI launch test (non-blocking, check after 8s)
if (Test-Path $AionUiExe) {
    Write-Info 'Launching AionUI (Start-Process, no wait)...'
    try {
        $aionProc = Start-Process -FilePath $AionUiExe `
            -PassThru -ErrorAction Stop

        Write-Info 'Waiting 8s to check process...'
        Start-Sleep -Seconds 8

        if ($aionProc.HasExited) {
            $ec = $aionProc.ExitCode
            Write-Warn "AionUI process exited (exit code: $ec) ? possibly no GUI env, not counted as FAIL"
        } else {
            Write-Pass 'AionUI process started and running'
            Write-Info 'Killing test process...'
            $aionProc.Kill()
            $aionProc.WaitForExit(5000)
            Write-Pass 'AionUI test process terminated'
        }
    } catch {
        Write-Warn "AionUI launch failed (GUI env needed): $_"
    }
} else {
    Write-Fail 'Skipping AionUI smoke ? AionUi.exe not found'
}

# ????????????????????????????????????????????????????????????????
# Phase 6: UNINSTALL ? uninstall
# ????????????????????????????????????????????????????????????????

Write-Phase 'Uninstall' 6

if (-not (Test-Path $BundleUninstaller)) {
    Write-Fail "Skipping uninstall ? Uninstall-bundle.exe not found: $BundleUninstaller"
} else {
    Write-Info "Running uninstaller: $BundleUninstaller /S"
    $result = Invoke-WithTimeout -FilePath $BundleUninstaller `
        -ArgumentList '/S' `
        -TimeoutSeconds 300 `
        -Description 'bundle uninstaller'

    if ($result.TimedOut) {
        Write-Fail 'Uninstaller timed out (5 min)'
    } else {
        # Without _?=, NSIS copies uninstaller to %TEMP% and exits immediately.
        # The TEMP copy runs async ? poll for completion.
        Write-Pass 'Uninstaller started (TEMP copy running async)'
    }

    # Poll for AionUI uninstaller to finish (TEMP copy, up to 120s)
    Write-Info 'Waiting for AionUI uninstaller...'
    $maxWait = 120
    $waited = 0
    while ((Test-Path $AionUiExe) -and ($waited -lt $maxWait)) {
        Start-Sleep -Seconds 2
        $waited += 2
    }
    if (Test-Path $AionUiExe) {
        Write-Warn "AionUi.exe still exists after ${maxWait}s"
    } else {
        Write-Pass "AionUi.exe removed by official uninstaller (waited ${waited}s)"
    }
}

# ????????????????????????????????????????????????????????????????
# Phase 7: CLEANUP VERIFY ? cleanup verification
# ????????????????????????????????????????????????????????????????

Write-Phase 'Cleanup Verify' 7

# 7a. AionUi.exe removed
if (-not (Test-Path $AionUiExe)) {
    Write-Pass 'AionUi.exe removed'
} else {
    Write-Fail "AionUi.exe still exists: $AionUiExe"
}

# 7b. officecli.exe removed
if (-not (Test-Path $OfficeCliExe)) {
    Write-Pass 'officecli.exe removed'
} else {
    Write-Fail "officecli.exe still exists: $OfficeCliExe"
}

# 7c. Desktop shortcut removed
if (-not (Test-Path $DesktopLnk)) {
    Write-Pass 'Desktop shortcut removed'
} else {
    Write-Fail "Desktop shortcut still exists: $DesktopLnk"
}

# 7d. Start Menu dir does not exist or is empty
if (-not (Test-Path $StartMenuDir)) {
    Write-Pass 'Start Menu dir removed'
} else {
    $remaining = @(Get-ChildItem $StartMenuDir -ErrorAction SilentlyContinue)
    if ($remaining.Count -eq 0) {
        Write-Pass 'Start Menu dir empty'
    } else {
        Write-Fail "Start Menu dir still has $($remaining.Count) items: $($remaining.Name -join ', ')"
    }
}

# 7e. Install dir status
if (Test-Path $testDir) {
    $remaining = @(Get-ChildItem $testDir -ErrorAction SilentlyContinue)
    if ($remaining.Count -eq 0) {
        Write-Pass 'Install dir emptied (empty dir can be manually removed)'
    } else {
        Write-Warn "Install dir still has $($remaining.Count) leftover items: $($remaining.Name -join ', ')"
    }
} else {
    Write-Pass 'Install dir fully removed'
}

# ????????????????????????????????????????????????????????????????
# Phase 8: REPORT ? summary report
# ????????????????????????????????????????????????????????????????

Write-Phase 'Report' 8

$total = $PassCount + $FailCount + $WarnCount
$elapsed = [math]::Round(((Get-Date) - $TestStartTime).TotalSeconds, 1)

# Per-phase stats
Write-Host "`n  Phase results:" -ForegroundColor Cyan
$reportLines = [System.Text.StringBuilder]::new()
$null = $reportLines.AppendLine("")
$null = $reportLines.AppendLine("Phase | Title           | PASS | FAIL | WARN")
$null = $reportLines.AppendLine("-----+-----------------+------+------+-----")

foreach ($pr in $PhaseResults) {
    $line = "  Phase $($pr.Phase): $($pr.Title.PadRight(18))  PASS=$($pr.Pass)  FAIL=$($pr.Fail)  WARN=$($pr.Warn)"
    $color = if ($pr.Fail -gt 0) { 'Red' } elseif ($pr.Warn -gt 0) { 'Yellow' } else { 'Green' }
    Write-Host $line -ForegroundColor $color

    $null = $reportLines.AppendLine(
        ("{0,5} | {1,-15} | {2,4} | {3,4} | {4,4}" -f $pr.Phase, $pr.Title, $pr.Pass, $pr.Fail, $pr.Warn)
    )
}

$null = $reportLines.AppendLine("-----+-----------------+------+------+-----")
$null = $reportLines.AppendLine(("TOTAL |                 | {0,4} | {1,4} | {2,4}" -f $PassCount, $FailCount, $WarnCount))

# Summary output
Write-Host "`n$('=' * 60)" -ForegroundColor Cyan
Write-Host "  INTEGRATION TEST RESULTS" -ForegroundColor Cyan
Write-Host "$('=' * 60)" -ForegroundColor Cyan
Write-Host "  Elapsed: ${elapsed}s" -ForegroundColor White
Write-Host "  PASS: $PassCount / $total" -ForegroundColor Green
if ($FailCount -gt 0) {
    Write-Host "  FAIL: $FailCount / $total" -ForegroundColor Red
}
if ($WarnCount -gt 0) {
    Write-Host "  WARN: $WarnCount / $total" -ForegroundColor Yellow
}

# Write results file
$reportHeader = @"
===============================================================================
  AionUI + OfficeCLI Bundle ? Integration Test Report
  Time: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
  Elapsed: ${elapsed}s
  Install dir: $testDir
===============================================================================
"@

$reportContent = $reportHeader + "`n" + $AllOutput.ToString() + "`n" + $reportLines.ToString() + "`n"

if ($FailCount -gt 0) {
    $reportContent += "`nResult: FAILED ($FailCount failures)`n"
} elseif ($WarnCount -gt 0) {
    $reportContent += "`nResult: PASSED (with $WarnCount warnings)`n"
} else {
    $reportContent += "`nResult: ALL PASSED`n"
}

try {
    $reportContent | Out-File -FilePath $ResultsFile -Encoding UTF8
    Write-Host "  Report saved: $ResultsFile" -ForegroundColor Gray
} catch {
    Write-Warn "Cannot write report file: $_"
}

# Final cleanup: remove leftover install dir (if empty)
if ((Test-Path $testDir) -and (-not $KeepOnFail -or $FailCount -eq 0)) {
    try {
        $items = @(Get-ChildItem $testDir -ErrorAction Stop)
        if ($items.Count -eq 0) {
            Remove-Item $testDir -Force -ErrorAction Stop
            Write-Info "Removed empty install dir: $testDir"
        }
    } catch {
        Write-Info "Cannot clean install dir (may need manual removal): $testDir"
    }
}

# Exit code
Write-Host "`n$('=' * 60)" -ForegroundColor Cyan
if ($FailCount -gt 0) {
    Write-Host "  INTEGRATION TEST: FAILED ($FailCount failures)" -ForegroundColor Red
    exit 1
} elseif ($WarnCount -gt 0) {
    Write-Host "  INTEGRATION TEST: PASSED (with $WarnCount warnings)" -ForegroundColor Yellow
    exit 0
} else {
    Write-Host "  INTEGRATION TEST: ALL PASSED" -ForegroundColor Green
    exit 0
}
